// SPDX-License-Identifier: GPL-3.0-or-later
// From: VolumeControl.qml beside this, where it stood three times
import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

WText {
    Layout.fillWidth: true
    Layout.leftMargin: 12
    Layout.rightMargin: 12
    visible: text !== ""
    wrapMode: Text.WordWrap
}
