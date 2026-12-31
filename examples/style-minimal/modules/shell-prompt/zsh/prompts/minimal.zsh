_muda_prompt_render() {
    local mark="%F{yellow}"
    (( _MUDA_LAST_STATUS == 0 )) || mark="%F{red}"

    psvar=("$_MUDA_GIT_BRANCH")
    PROMPT="%~%F{8}${_MUDA_GIT_BRANCH:+ %1v}%f ${mark}>%f "
    RPROMPT=""
}
