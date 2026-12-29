# SPDX-License-Identifier: GPL-3.0-or-later
# muda native zsh prompt: windows (oh-my-posh "atomic"-style segments + PowerShell display;
# real paths stay untouched for copy/paste and tab completion).

_muda_prompt_render() {
    local win_user="${_MUDA_OPT_WIN_USER:-${USER:-user}}"
    local win_path=""
    if [[ "$PWD" == "$HOME" ]]; then
        win_path="C:\\Users\\${win_user}"
    elif [[ "$PWD" == "$HOME/"* ]]; then
        local rel="${PWD#"$HOME"/}"
        win_path="C:\\Users\\${win_user}\\${rel//\//\\}"
    elif [[ "$PWD" == "/" ]]; then
        win_path="C:\\"
    else
        win_path="Z:${PWD//\//\\}"
    fi

    local sep=">" lcap=""
    if _muda_is_utf8; then
        sep=$'\xee\x82\xb0'
        lcap=$'\xee\x82\xb6'
    fi

    # Untrusted path and branch go through psvar (%1v/%2v) so PROMPT_SUBST or % never execute/expand them
    psvar=()
    psvar[1]="$win_path"

    # Atomic-style powerline segments: shell badge -> path -> optional git -> optional duration/status
    local seg=""
    seg+="%F{33}${lcap}%f%K{33}%F{15} PS %f"
    seg+="%K{99}%F{33}${sep}%f%F{15} %1v %f"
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

    PROMPT="${seg}"$'\n'"PS %1v> "
    RPROMPT=""
}
