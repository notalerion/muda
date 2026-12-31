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

# The user's own `p10k configure` goes before the look that comes with it
if [[ -r ~/.p10k.zsh ]] && _muda_p10k ~/.p10k.zsh || _muda_p10k rainbow; then
    :
else
    _muda_prompt_render() { _muda_own_prompt }
fi
