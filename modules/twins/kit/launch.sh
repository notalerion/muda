# SPDX-License-Identifier: GPL-3.0-or-later
# From: the `open` of services, store, task-manager, twins and disk-management. Each sources this file
kit=${BASH_SOURCE[0]%/*}

show_window() {
    local class=$1
    [[ $(hyprctl repl "require('hyprland.minimize').show('class:^($class)\$')" 2>/dev/null) == *true* ]]
}

launch() {
    local font
    for font in "${MUDA_ICON_FONT:-}" "${XDG_DATA_HOME:-$HOME/.local/share}"/muda/private/{,*/,*/*/}SegoeIcons.ttf; do
        [[ -f $font ]] || continue
        export MUDA_ICON_FONT=$font
        break
    done
    export QT_QUICK_CONTROLS_STYLE=Basic
    export QML_IMPORT_PATH=$kit/../../../build/prefix/lib/qt6/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}
    exec setsid -f qs --no-detailed-logs "$@" >/dev/null 2>&1
}

one_window() {
    local class=$1 folder=$2 target=$3 function=$4 what=${5:-}
    show_window "$class" || launch --no-duplicate -p "$folder"
    [[ ! $what ]] || qs -p "$folder" ipc call "$target" "$function" "$what" >/dev/null
}
