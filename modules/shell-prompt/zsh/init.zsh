# SPDX-License-Identifier: GPL-3.0-or-later
# muda shell-prompt module — fast, modular interactive zsh setup.
# Include from ~/.zshrc with one line:
#   source /path/to/muda/modules/shell-prompt/zsh/init.zsh
# Never replaces ~/.zshrc; user overrides load last from ~/.config/muda/zsh/user.zsh.

[[ -o interactive ]] || return 0

zmodload zsh/datetime 2>/dev/null || true
zmodload zsh/stat 2>/dev/null || true

typeset -g _MUDA_ZSH_DIR="${${(%):-%x}:A:h}"
typeset -g _MUDA_CFG_DIR="${MUDA_USER_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/muda}"
typeset -g _MUDA_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/muda"
typeset -g _MUDA_STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/zsh"

[[ -d "$_MUDA_CACHE_DIR" ]] || mkdir -p "$_MUDA_CACHE_DIR"
[[ -d "$_MUDA_STATE_DIR" ]] || mkdir -p "$_MUDA_STATE_DIR"

# Managed module settings (written by modules/shell-prompt/apply.sh; optional)
if [[ -r "$_MUDA_CFG_DIR/zsh/settings.zsh" ]]; then
    source "$_MUDA_CFG_DIR/zsh/settings.zsh"
fi

# ---------------------------------------------------------------------------
# History (shared, deduplicated, ignores leading space)
# ---------------------------------------------------------------------------
HISTSIZE=${_MUDA_OPT_HISTSIZE:-50000}
SAVEHIST=${_MUDA_OPT_HISTSIZE:-50000}
HISTFILE="$_MUDA_STATE_DIR/history"

setopt SHARE_HISTORY
setopt INC_APPEND_HISTORY
setopt EXTENDED_HISTORY
setopt HIST_IGNORE_ALL_DUPS
setopt HIST_FIND_NO_DUPS
setopt HIST_SAVE_NO_DUPS
setopt HIST_IGNORE_SPACE
setopt HIST_REDUCE_BLANKS
setopt AUTO_CD
setopt INTERACTIVE_COMMENTS

# ---------------------------------------------------------------------------
# Menu completion (case-insensitive, cached zcompdump for fast startup)
# ---------------------------------------------------------------------------
autoload -Uz compinit
typeset -g _muda_zcompdump="$_MUDA_CACHE_DIR/zcompdump"
typeset -i _muda_dump_fresh=0
if [[ -f "$_muda_zcompdump" ]] && (( $+builtins[zstat] )); then
    typeset -i _muda_mtime=0
    zstat -A _muda_mtime +mtime "$_muda_zcompdump" 2>/dev/null || _muda_mtime=0
    (( EPOCHSECONDS - _muda_mtime < 86400 )) && _muda_dump_fresh=1
fi
if (( _muda_dump_fresh )); then
    compinit -C -d "$_muda_zcompdump"
else
    compinit -d "$_muda_zcompdump"
    [[ -r "$_muda_zcompdump" ]] && zcompile "$_muda_zcompdump" 2>/dev/null || true
fi
unset _muda_dump_fresh _muda_mtime

zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*'
zstyle ':completion:*' group-name ''
zstyle ':completion:*' special-dirs true

# ---------------------------------------------------------------------------
# Keybindings & ZLE plugins (only when ZLE is active, i.e. on a real TTY)
# ---------------------------------------------------------------------------
_muda_source_first() {
    local f
    for f in "$@"; do
        if [[ -r "$f" ]]; then
            source "$f"
            return 0
        fi
    done
    return 1
}

if [[ -t 0 && -o zle ]]; then
    bindkey -e

    # Word motion
    bindkey '^[[1;5D' backward-word
    bindkey '^[[1;5C' forward-word
    bindkey '^[Od'    backward-word
    bindkey '^[Oc'    forward-word

    # Home / End / Delete
    bindkey '^[[H'    beginning-of-line
    bindkey '^[OH'    beginning-of-line
    bindkey '^[[1~'   beginning-of-line
    bindkey '^[[F'    end-of-line
    bindkey '^[OF'    end-of-line
    bindkey '^[[4~'   end-of-line
    bindkey '^[[3~'   delete-char

    # Ctrl+Backspace (traditional ^H and kitty keyboard protocol CSI u)
    bindkey '^H'         backward-kill-word
    bindkey '^[[127;5u'  backward-kill-word

    # Autosuggestions
    ZSH_AUTOSUGGEST_MANUAL_REBIND=1
    ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE=20
    _muda_source_first \
        /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh \
        /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh

    # History search with arrows (plugin if installed, built-in prefix search otherwise)
    if _muda_source_first \
        /usr/share/zsh/plugins/zsh-history-substring-search/zsh-history-substring-search.zsh \
        /usr/share/zsh-history-substring-search/zsh-history-substring-search.zsh; then
        bindkey '^[[A' history-substring-search-up
        bindkey '^[[B' history-substring-search-down
        bindkey '^[OA' history-substring-search-up
        bindkey '^[OB' history-substring-search-down
    else
        bindkey '^[[A' history-beginning-search-backward
        bindkey '^[[B' history-beginning-search-forward
        bindkey '^[OA' history-beginning-search-backward
        bindkey '^[OB' history-beginning-search-forward
    fi

    # fzf (static system scripts avoid spawning a subshell on startup)
    if (( $+commands[fzf] )); then
        _muda_source_first /usr/share/fzf/key-bindings.zsh /usr/share/doc/fzf/examples/key-bindings.zsh
        _muda_source_first /usr/share/fzf/completion.zsh /usr/share/doc/fzf/examples/completion.zsh
        # Ctrl+T shows the file, Alt+C the folder. Whoever has their own options keeps them
        (( $+commands[bat] )) && : ${FZF_CTRL_T_OPTS:="--preview 'bat --color=always --style=numbers --line-range=:200 {}'"} && export FZF_CTRL_T_OPTS
        (( $+commands[eza] )) && : ${FZF_ALT_C_OPTS:="--preview 'eza --tree --icons --level=2 --color=always {}'"} && export FZF_ALT_C_OPTS
    fi
fi

# zoxide (cached + byte-compiled init script avoids forking zoxide on every startup)
if (( $+commands[zoxide] )); then
    typeset -g _muda_zoxide_cache="$_MUDA_CACHE_DIR/zoxide.zsh"
    if [[ ! -r "$_muda_zoxide_cache" || "$commands[zoxide]" -nt "$_muda_zoxide_cache" ]]; then
        zoxide init zsh >|"$_muda_zoxide_cache" 2>/dev/null || rm -f "$_muda_zoxide_cache"
        [[ -r "$_muda_zoxide_cache" ]] && zcompile "$_muda_zoxide_cache" 2>/dev/null || true
    fi
    [[ -r "$_muda_zoxide_cache" ]] && source "$_muda_zoxide_cache"
fi

# ---------------------------------------------------------------------------
# Few safe interactive aliases (never alter standard command semantics)
# ---------------------------------------------------------------------------
if (( $+commands[eza] )); then
    () {
        local list='eza --icons=auto --group-directories-first --color=auto'
        alias ls="$list" l="$list -1" tree="$list --tree"
        alias ll="$list -l --git --time-style=relative --no-user"
        alias la="$list -la --git --time-style=relative"
        alias lt="$list --tree --level=2 --git-ignore"
    }
else
    alias ll='ls -la --color=auto'
    alias la='ls -A --color=auto'
fi

if (( $+commands[bat] )); then
    alias batp='bat --paging=auto'
fi

# Profile-aware fastfetch wrapper (original remains available as `command fastfetch`).
# When the generated fetch config is already cached and fresh, invoke `fastfetch` directly (1 fork instead of 7).
typeset -g _MUDA_FETCH_RUN=""
if [[ -r "$_MUDA_CFG_DIR/fetch/run.sh" ]]; then
    _MUDA_FETCH_RUN="$_MUDA_CFG_DIR/fetch/run.sh"
elif [[ -r "${_MUDA_ZSH_DIR:h:h}/fetch/run.sh" ]]; then
    _MUDA_FETCH_RUN="${_MUDA_ZSH_DIR:h:h}/fetch/run.sh"
fi
if [[ -n "$_MUDA_FETCH_RUN" ]]; then
    fastfetch() {
        if [[ -r "$_MUDA_FETCH_RUN" ]]; then
            local fdir="${_MUDA_FETCH_RUN:h}" prof="${MUDA_PROFILE:-}"
            if [[ -z "$prof" && -r "$_MUDA_CFG_DIR/active-profile" ]]; then
                IFS= read -r prof < "$_MUDA_CFG_DIR/active-profile" 2>/dev/null || prof=""
            fi
            [[ -n "$prof" && -z "${prof//[a-z0-9_-]/}" && -f "$fdir/configs/$prof.json" ]] || prof="default"
            local base="$fdir/configs/$prof.json" sfile="$_MUDA_CFG_DIR/fetch/settings.json"
            local ccfg="$_MUDA_CACHE_DIR/fetch/$prof.json" smark="$_MUDA_CACHE_DIR/fetch/.$prof.has-settings"
            if [[ -r "$ccfg" && ! "$base" -nt "$ccfg" && ! "$_MUDA_FETCH_RUN" -nt "$ccfg" ]]; then
                if [[ -f "$sfile" ]]; then
                    if [[ -e "$smark" && ! "$sfile" -nt "$ccfg" ]]; then
                        command fastfetch --config "$ccfg" "$@"
                        return
                    fi
                elif [[ ! -e "$smark" ]]; then
                    command fastfetch --config "$ccfg" "$@"
                    return
                fi
            fi
            bash "$_MUDA_FETCH_RUN" "$@"
        else
            command fastfetch "$@"
        fi
    }
fi

# Run fastfetch once when a fresh terminal window opens (interactive TTY, first shell only;
# never in splits, tmux, screen, ssh, scripts, or when disabled in fetch/settings.json).
_muda_maybe_auto_fetch() {
    [[ -t 0 && -t 1 ]] || return 0
    (( SHLVL <= 1 )) || return 0
    [[ -z "${MUDA_FETCH_SHOWN:-}" && -z "${MUDA_NO_AUTO_FETCH:-}" ]] || return 0
    [[ -z "${MUDA_KITTY_SPLIT:-}" ]] || return 0
    [[ -z "${TMUX:-}" && -z "${STY:-}" ]] || return 0
    [[ -z "${SSH_CONNECTION:-}" && -z "${SSH_TTY:-}" ]] || return 0
    [[ -r "$_MUDA_FETCH_RUN" ]] || return 0
    (( $+commands[fastfetch] )) || return 0

    local sfile="$_MUDA_CFG_DIR/fetch/settings.json"
    if [[ -r "$sfile" ]]; then
        local raw="$(<"$sfile")"
        local compact="${raw//[[:space:]]/}"
        [[ "$compact" == *'"runOnOpen":false'[,\}]* ]] && return 0
    fi

    export MUDA_FETCH_SHOWN=1
    fastfetch
}

# ---------------------------------------------------------------------------
# Native per-style prompt (no external prompt framework)
# PROMPT_SUBST stays off; prompts also pass branch/path via psvar (%1v/%2v)
# so untrusted repo/folder names can never execute even if user.zsh turns it on.
# ---------------------------------------------------------------------------
_muda_is_utf8() {
    (( ${_MUDA_OPT_ASCII:-0} )) && return 1
    [[ -z "${MUDA_PROMPT_ASCII:-}" ]] || return 1
    local loc="${LC_ALL:-${LC_CTYPE:-${LANG:-}}}"
    [[ "${loc:l}" == *utf-8* || "${loc:l}" == *utf8* ]]
}

typeset -g _MUDA_CMD_START=""
typeset -g _MUDA_LAST_DURATION=""
typeset -g _MUDA_LAST_STATUS=0
typeset -g _MUDA_GIT_BRANCH=""
typeset -g _MUDA_LOADED_PROMPT=""

# Pure-zsh git branch reader (zero forks; reads .git/HEAD directly)
_muda_read_git_branch() {
    _MUDA_GIT_BRANCH=""
    local dir="$PWD" head_file gitdir line
    while [[ -n "$dir" ]]; do
        if [[ -f "$dir/.git/HEAD" ]]; then
            head_file="$dir/.git/HEAD"
            break
        elif [[ -f "$dir/.git" ]]; then
            IFS= read -r line < "$dir/.git" 2>/dev/null || break
            if [[ "$line" == "gitdir: "* ]]; then
                gitdir="${line#gitdir: }"
                [[ "$gitdir" == /* ]] || gitdir="$dir/$gitdir"
                [[ -f "$gitdir/HEAD" ]] && head_file="$gitdir/HEAD"
            fi
            break
        fi
        [[ "$dir" == "/" ]] && break
        dir="${dir:h}"
    done
    [[ -n "$head_file" ]] || return 0
    IFS= read -r line < "$head_file" 2>/dev/null || return 0
    if [[ "$line" == "ref: refs/heads/"* ]]; then
        _MUDA_GIT_BRANCH="${line#ref: refs/heads/}"
    elif [[ -n "$line" ]]; then
        _MUDA_GIT_BRANCH="${line[1,7]}"
    fi
}

# Powerlevel10k for a style: `_muda_p10k CONFIG [LOOK]`. CONFIG is a file, or the name of one that comes with it (rainbow,
# lean); LOOK is a function that sets what the style changes. Fails when it is off or not there: then the style's own prompt.
# From: https://github.com/romkatv/powerlevel10k
_muda_p10k() {
    (( ${_MUDA_OPT_P10K:-1} )) || return 1
    local dir config="$1" hook
    [[ "$config" == /* ]] || _muda_is_utf8 || return 1
    for dir in ${POWERLEVEL9K_INSTALLATION_DIR:-} ~/.local/share/powerlevel10k ~/Herramientas/powerlevel10k ~/powerlevel10k \
        ${ZSH_CUSTOM:-~/.oh-my-zsh/custom}/themes/powerlevel10k /usr/share/zsh-theme-powerlevel10k; do
        [[ -r $dir/powerlevel10k.zsh-theme ]] && break
        dir=""
    done
    [[ -n $dir ]] || return 1
    [[ "$config" == /* ]] || config="$dir/config/p10k-$config.zsh"
    [[ -r $config ]] || return 1
    if (( $+functions[prompt_powerlevel9k_setup] )); then
        source $config
    else
        source $dir/powerlevel10k.zsh-theme
        source $config
    fi
    typeset -g POWERLEVEL9K_CONFIG_FILE=~/.p10k.zsh # where `p10k configure` writes, never the file of the package
    typeset -g POWERLEVEL9K_INSTANT_PROMPT=off # it would fight the picture at the top
    typeset -g POWERLEVEL9K_OS_ICON_CONTENT_EXPANSION='●' # not the name of the system
    [[ -z ${2:-} ]] || $2
    # Another style takes over: give everything back
    _muda_prompt_leave() {
        prompt_powerlevel9k_teardown
        PROMPT="" RPROMPT=""
        unfunction _muda_prompt_leave
    }
    _muda_prompt_render() { : }
    # When we are in the middle of the hooks, its own would run only at the next prompt
    if [[ -n "$_MUDA_LOADED_PROMPT" ]]; then
        prompt_powerlevel9k_setup
        for hook in ${(M)precmd_functions:#_p9k_*}; do $hook; done
    fi
    return 0
}

typeset -g _MUDA_CACHED_PROFILE=""
typeset -gi _MUDA_PROFILE_MTIME=-2

_muda_detect_profile() {
    local p="${MUDA_PROFILE:-}"
    if [[ -z "$p" ]]; then
        local ap="$_MUDA_CFG_DIR/active-profile"
        if (( $+builtins[zstat] )); then
            local -i mt=-1
            [[ -r "$ap" ]] && { zstat -A mt +mtime "$ap" 2>/dev/null || mt=-1; }
            if (( mt == _MUDA_PROFILE_MTIME )) && [[ -n "$_MUDA_CACHED_PROFILE" ]]; then
                REPLY="$_MUDA_CACHED_PROFILE"
                return
            fi
            _MUDA_PROFILE_MTIME=$mt
        fi
        [[ -r "$ap" ]] && { IFS= read -r p < "$ap" 2>/dev/null || p=""; }
        if [[ -n "$p" && -z "${p//[a-z0-9_-]/}" && -r "$_MUDA_ZSH_DIR/prompts/$p.zsh" ]]; then
            REPLY="$p"
        else
            REPLY="default"
        fi
        _MUDA_CACHED_PROFILE="$REPLY"
        return
    fi
    # A style is known by its file in prompts/
    if [[ -n "$p" && -z "${p//[a-z0-9_-]/}" && -r "$_MUDA_ZSH_DIR/prompts/$p.zsh" ]]; then REPLY="$p"; else REPLY="default"; fi
}

_muda_preexec() {
    _MUDA_CMD_START="${EPOCHREALTIME:-}"
}

_muda_precmd() {
    _MUDA_LAST_STATUS=$?
    _MUDA_LAST_DURATION=""
    local -i _muda_min_dur=${_MUDA_OPT_DURATION_MIN:-2}
    if (( _muda_min_dur > 0 )) && [[ -n "$_MUDA_CMD_START" && -n "${EPOCHREALTIME:-}" ]]; then
        local -F elapsed=$(( EPOCHREALTIME - _MUDA_CMD_START ))
        if (( elapsed >= _muda_min_dur )); then
            local -i secs
            secs=$(( elapsed ))
            if (( secs >= 60 )); then
                _MUDA_LAST_DURATION="$(( secs / 60 ))m$(( secs % 60 ))s"
            else
                _MUDA_LAST_DURATION="${secs}s"
            fi
        fi
    fi
    _MUDA_CMD_START=""

    if (( ${_MUDA_OPT_SHOW_GIT:-1} )); then
        _muda_read_git_branch
    else
        _MUDA_GIT_BRANCH=""
    fi

    local REPLY
    _muda_detect_profile
    if [[ "$REPLY" != "$_MUDA_LOADED_PROMPT" ]]; then
        local pfile="$_MUDA_ZSH_DIR/prompts/${REPLY}.zsh"
        [[ -r "$pfile" ]] || pfile="$_MUDA_ZSH_DIR/prompts/default.zsh"
        (( $+functions[_muda_prompt_leave] )) && _muda_prompt_leave
        source "$pfile"
        _MUDA_LOADED_PROMPT="$REPLY"
    fi
    (( $+functions[_muda_prompt_render] )) && _muda_prompt_render
}

autoload -Uz add-zsh-hook
add-zsh-hook preexec _muda_preexec
add-zsh-hook precmd _muda_precmd
# Once now, so that a prompt with hooks of its own is there for the first line
_muda_precmd

# Syntax highlighting MUST be sourced last among zsh plugins (requires ZLE)
if [[ -t 0 && -o zle ]]; then
    _muda_source_first \
        /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh \
        /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
fi

unset -f _muda_source_first

# User overrides load last (never overwritten by updates)
if [[ -r "$_MUDA_CFG_DIR/zsh/user.zsh" ]]; then
    source "$_MUDA_CFG_DIR/zsh/user.zsh"
fi

_muda_maybe_auto_fetch
unset -f _muda_maybe_auto_fetch

# A terminal nobody has typed a command in follows the style: another style, another picture. It is on a
# list until its first command; modules/terminal/hook.py tells those on the list (SIGUSR1), no others.
if [[ -n "${MUDA_FETCH_SHOWN:-}" && -o zle && -d "${XDG_RUNTIME_DIR:-}" ]] && (( SHLVL <= 1 && ! $+functions[TRAPUSR1] )); then
    typeset -g _MUDA_UNUSED="$XDG_RUNTIME_DIR/muda-unused-shells/$$"
    _muda_restyle() {
        local REPLY
        _muda_detect_profile
        [[ -e "$_MUDA_UNUSED" && "$REPLY" != "$_MUDA_LOADED_PROMPT" ]] || return 0
        # The window may change its size meanwhile, and zsh draws the prompt again: not one that is half taken down
        (( $+functions[_muda_prompt_leave] )) && _muda_prompt_leave
        PROMPT="" RPROMPT=""
        zle -I
        print -n '\e[H\e[2J\e[3J'
        fastfetch
        _muda_precmd
        zle reset-prompt
    }
    zle -N _muda_restyle
    TRAPUSR1() { zle && zle _muda_restyle; return 0 }
    _muda_used() {
        rm -f -- "$_MUDA_UNUSED"
        add-zsh-hook -d preexec _muda_used
        add-zsh-hook -d zshexit _muda_used
    }
    add-zsh-hook preexec _muda_used
    add-zsh-hook zshexit _muda_used
    mkdir -p -m 700 -- "${_MUDA_UNUSED:h}" && : >| "$_MUDA_UNUSED"
fi

return 0
