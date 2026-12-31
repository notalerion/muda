# SPDX-License-Identifier: GPL-3.0-or-later
# muda native zsh prompt: windows (oh-my-posh "atomic"-style segments with a Windows path, one line;
# real paths stay untouched for copy/paste and tab completion).

# REPLY: the folder as Windows writes it
_muda_win_path() {
    local win_user="${_MUDA_OPT_WIN_USER:-${USER:-user}}"
    if [[ "$PWD" == "$HOME" ]]; then
        REPLY="C:\\Users\\${win_user}"
    elif [[ "$PWD" == "$HOME/"* ]]; then
        local rel="${PWD#"$HOME"/}"
        REPLY="C:\\Users\\${win_user}\\${rel//\//\\}"
    elif [[ "$PWD" == "/" ]]; then
        REPLY="C:\\"
    else
        REPLY="Z:${PWD//\//\\}"
    fi
}

_muda_own_prompt() {
    local REPLY
    _muda_win_path
    local win_path="$REPLY"

    local sep=">" lcap=""
    if _muda_is_utf8; then
        sep=$'\xee\x82\xb0'
        lcap=$'\xee\x82\xb6'
    fi

    # Untrusted path and branch go through psvar (%1v/%2v) so PROMPT_SUBST or % never execute/expand them
    psvar=()
    psvar[1]="$win_path"

    # Atomic-style powerline segments: path -> optional git -> optional duration/status
    local seg=""
    seg+="%F{99}${lcap}%f%K{99}%F{15}%1v %f"
    local last_bg="99"

    if [[ -n "$_MUDA_GIT_BRANCH" ]]; then
        psvar[2]="$_MUDA_GIT_BRANCH"
        seg+="%K{35}%F{${last_bg}}${sep}%f%F{16} %2v %f"
        last_bg="35"
    fi

    if [[ -n "$_MUDA_LAST_DURATION" ]]; then
        seg+="%K{214}%F{${last_bg}}${sep}%f%F{16} ${_MUDA_LAST_DURATION} %f"
        last_bg="214"
    fi

    if (( _MUDA_LAST_STATUS != 0 )); then
        seg+="%K{196}%F{${last_bg}}${sep}%f%F{15} ${_MUDA_LAST_STATUS} %f"
        last_bg="196"
    fi

    seg+="%k%F{${last_bg}}${sep}%f"

    PROMPT="${seg} "
    RPROMPT=""
}

# A segment of Powerlevel10k. The text goes through prompt expansion only, so % is all that has to be made harmless
prompt_muda_path() {
    local REPLY
    _muda_win_path
    p10k segment -b 99 -f 15 -t "${REPLY//\%/%%}"
}

_muda_windows_look() {
    typeset -g POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(muda_path vcs)
    typeset -g POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS=(status command_execution_time background_jobs virtualenv time)
    typeset -g POWERLEVEL9K_PROMPT_ADD_NEWLINE=false
    typeset -g POWERLEVEL9K_LEFT_PROMPT_FIRST_SEGMENT_START_SYMBOL='\uE0B6'
    typeset -g POWERLEVEL9K_RIGHT_PROMPT_LAST_SEGMENT_END_SYMBOL='\uE0B4'
    typeset -g POWERLEVEL9K_VCS_{CLEAN,UNTRACKED}_BACKGROUND=35
    typeset -g POWERLEVEL9K_VCS_{MODIFIED,CONFLICTED}_BACKGROUND=214
    typeset -g POWERLEVEL9K_STATUS_OK=false
    typeset -g POWERLEVEL9K_STATUS_ERROR_{FOREGROUND,SIGNAL_FOREGROUND,PIPE_FOREGROUND}=15
    typeset -g POWERLEVEL9K_STATUS_ERROR_{BACKGROUND,SIGNAL_BACKGROUND,PIPE_BACKGROUND}=196
    typeset -g POWERLEVEL9K_COMMAND_EXECUTION_TIME_FOREGROUND=16
    typeset -g POWERLEVEL9K_COMMAND_EXECUTION_TIME_BACKGROUND=214
    typeset -g POWERLEVEL9K_COMMAND_EXECUTION_TIME_THRESHOLD=${_MUDA_OPT_DURATION_MIN:-2}
    typeset -g POWERLEVEL9K_TIME_FOREGROUND=15 POWERLEVEL9K_TIME_BACKGROUND=62
    typeset -g POWERLEVEL9K_TIME_FORMAT='%D{%H:%M}'
    (( ${_MUDA_OPT_SHOW_GIT:-1} )) || POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(muda_path)
    (( ${_MUDA_OPT_DURATION_MIN:-2} )) || POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS=(${POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS:#command_execution_time})
}

_muda_p10k rainbow _muda_windows_look || _muda_prompt_render() { _muda_own_prompt }
