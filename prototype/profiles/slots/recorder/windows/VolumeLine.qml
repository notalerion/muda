// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

RowLayout {
    id: root

    property string text: ""
    property string icon: ""
    property real value: 0

    signal muted
    signal changed(v: real)

    spacing: 8

    WToolbarIconButton {
        Layout.alignment: Qt.AlignBottom
        icon.name: root.icon
        onClicked: root.muted()
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2

        WText {
            Layout.fillWidth: true
            text: root.text
            elide: Text.ElideRight
        }
        WSlider {
            id: slider

            Layout.fillWidth: true
            value: root.value
            onMoved: {
                root.changed(slider.value);
                slider.value = Qt.binding(() => root.value);
            }
        }
    }
}
