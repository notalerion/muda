# SPDX-License-Identifier: GPL-3.0-or-later
# muda native zsh prompt: nothing (Glyph minimalist monochrome + red accent)

_muda_prompt_render() {
    local dot_ch="*" arrow_ch=">"
    if _muda_is_utf8; then
        dot_ch=$'\xe2\x97\x8f'
        arrow_ch=$'\xe2\x80\xba'
    fi

    psvar=()
    local dot="%F{white}${dot_ch}%f"
    local git_seg="" dur_seg="" err_seg=""
    if (( _MUDA_LAST_STATUS != 0 )); then
        dot="%F{red}${dot_ch}%f"
        err_seg=" %F{red}${_MUDA_LAST_STATUS}%f"
    fi
    if [[ -n "$_MUDA_GIT_BRANCH" ]]; then
        psvar[1]="$_MUDA_GIT_BRANCH"
        git_seg=" %F{244}/%1v%f"
    fi
    [[ -n "$_MUDA_LAST_DURATION" ]] && dur_seg=" %F{244}${_MUDA_LAST_DURATION}%f"
    PROMPT="${dot} %F{white}%~%f${git_seg}${dur_seg}${err_seg} %F{244}${arrow_ch}%f "
    RPROMPT=""
}
