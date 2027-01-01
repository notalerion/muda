// Adapted from end-4/dots-hyprland (waffle/actionCenter/volumeControl/VolumeEntry.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

RowLayout {
    id: root

    property string label: ""
    property string iconName: "speaker"
    property bool monochrome: true
    property real volume: 0
    property bool muted: false

    signal muteToggled()
    signal volumeMoved(value: real)

    WPanelIconButton {
        id: iconButton

        iconName: root.iconName
        monochrome: root.monochrome
        genuine: root.monochrome
        onClicked: root.muteToggled()

        FluentIcon {
            visible: root.muted
            anchors {
                bottom: parent.bottom
                right: parent.right
                margins: -1
            }
            genuine: true
            implicitSize: 12
            icon: "speaker-mute"
        }

        WToolTip {
            extraVisibleCondition: iconButton.shouldShowTooltip && root.label !== ""
            text: root.label
        }
    }

    WSlider {
        id: slider

        Layout.fillWidth: true
        Layout.rightMargin: 10
        to: Looks.services?.audio?.loudest ?? 1
        level: root.volume
        scrollable: true
        onMoved: root.volumeMoved(slider.wanted)
    }
}
