// Adapted from end-4/dots-hyprland (waffle/actionCenter/volumeControl/VolumeEntry.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

RowLayout {
    id: root

    required property var source
    readonly property bool isProgram: root.source?.plays !== undefined
    property string label: root.source?.name ?? ""
    property string iconName: root.isProgram ? WIcons.audioAppIcon(root.source) : WIcons.audioDeviceIcon(root.source)

    Layout.fillWidth: true

    WPanelIconButton {
        id: iconButton

        iconName: root.iconName
        monochrome: !root.isProgram
        genuine: !root.isProgram
        onClicked: root.source?.toggleMute()

        FluentIcon {
            visible: root.source?.muted ?? false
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
        to: Looks.services?.audio.loudest ?? 1
        level: root.source?.volume ?? 0
        scrollable: true
        onMoved: root.source?.setVolume(slider.wanted)
    }
}
