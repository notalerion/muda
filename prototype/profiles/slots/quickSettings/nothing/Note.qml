// SPDX-License-Identifier: GPL-3.0-or-later
// From: SoundBox.qml, VpnBox.qml and Picker.qml beside this, where it stood eight times
import QtQuick
import "../../../styles/nothing/glyph"

Lb {
    x: 4
    width: (parent?.width ?? 0) - 8
    visible: text !== ""
    wrapMode: Text.Wrap
}
