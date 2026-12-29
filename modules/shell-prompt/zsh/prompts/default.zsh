# SPDX-License-Identifier: GPL-3.0-or-later
# muda native zsh prompt: default (atomic-style segments, Caelestia/Muda palette)

_muda_own_prompt() {
    local sep=">" lcap=""
    if _muda_is_utf8; then
        sep=$'\xee\x82\xb0'
        lcap=$'\xee\x82\xb6'
    fi

    psvar=()
    local seg=""
    seg+="%F{75}${lcap}%f%K{75}%F{16} %~ %f"
    local last_bg="75"

    if [[ -n "$_MUDA_GIT_BRANCH" ]]; then
        psvar[1]="$_MUDA_GIT_BRANCH"
        seg+="%K{141}%F{${last_bg}}${sep}%f%F{16} %1v %f"
        last_bg="141"
    fi

    if [[ -n "$_MUDA_LAST_DURATION" ]]; then
        seg+="%K{221}%F{${last_bg}}${sep}%f%F{16} ${_MUDA_LAST_DURATION} %f"
        last_bg="221"
    fi

    if (( _MUDA_LAST_STATUS != 0 )); then
        seg+="%K{203}%F{${last_bg}}${sep}%f%F{16} ${_MUDA_LAST_STATUS} %f"
        last_bg="203"
    fi

    seg+="%k%F{${last_bg}}${sep}%f"

    PROMPT="${seg} "
    RPROMPT=""
}

# Powerlevel10k, when it is on this computer and set up (`p10k configure`): the user's own prompt goes before ours.
_muda_p10k() {
    (( ${_MUDA_OPT_P10K:-1} )) && [[ -r ~/.p10k.zsh ]] || return 1
    if (( ! $+functions[prompt_powerlevel9k_setup] )); then
        local dir
        for dir in ${POWERLEVEL9K_INSTALLATION_DIR:-} ~/.local/share/powerlevel10k ~/Herramientas/powerlevel10k ~/powerlevel10k \
            ${ZSH_CUSTOM:-~/.oh-my-zsh/custom}/themes/powerlevel10k /usr/share/zsh-theme-powerlevel10k; do
            [[ -r $dir/powerlevel10k.zsh-theme ]] && break
            dir=""
        done
        [[ -n $dir ]] || return 1
        source $dir/powerlevel10k.zsh-theme
        source ~/.p10k.zsh
        typeset -g POWERLEVEL9K_INSTANT_PROMPT=off # it would fight the picture at the top
        typeset -g POWERLEVEL9K_OS_ICON_CONTENT_EXPANSION='●' # not the name of the system
    else
        prompt_powerlevel9k_setup
    fi
    # When we are in the middle of the hooks, its own would run only at the next prompt
    if [[ -n ${1:-} ]]; then
        local hook
        for hook in ${(M)precmd_functions:#_p9k_*}; do $hook; done
    fi
    return 0
}

if _muda_p10k "$_MUDA_LOADED_PROMPT"; then
    _muda_prompt_render() { : }
    # Another style takes over: give everything back
    _muda_prompt_leave() {
        prompt_powerlevel9k_teardown
        PROMPT="" RPROMPT=""
        unfunction _muda_prompt_leave
    }
else
    _muda_prompt_render() { _muda_own_prompt }
fi
