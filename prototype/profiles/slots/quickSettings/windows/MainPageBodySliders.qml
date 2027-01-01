// Adapted from end-4/dots-hyprland (waffle/actionCenter/mainPage/MainPageBodySliders.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

ColumnLayout {
    id: root

    required property string screenName

    readonly property var audio: Looks.services?.audio ?? null
    readonly property var brightness: Looks.services?.brightness ?? null
    readonly property bool canDim: root.brightness?.canSet(root.screenName) ?? true

    signal openVolumeControl()

    spacing: 12

    // Greyed out when nothing can change the light of this screen, as Windows does on a PC
    RowLayout {
        Layout.fillWidth: true
        spacing: 4
        enabled: root.canDim
        opacity: root.canDim ? 1 : 0.4

        WPanelIconButton {
            genuine: true
            iconName: "weather-sunny"
            iconSize: 16
            hoverEnabled: false
            focusPolicy: Qt.NoFocus
        }

        WSlider {
            id: brightnessSlider

            Layout.fillWidth: true
            level: root.brightness?.levelFor(root.screenName) ?? 1
            scrollable: true
            onMoved: root.brightness.setLevel(root.screenName, brightnessSlider.wanted)
        }

        WPanelIconButton {
            id: together

            readonly property bool there: Boolean(root.brightness?.canTogether)

            opacity: together.there ? 1 : 0
            enabled: together.there
            Accessible.ignored: !together.there
            Accessible.name: Looks.tr("Change all screens together")
            genuine: true
            iconName: "project"
            iconSize: 16
            checked: Boolean(root.brightness?.together)
            onClicked: root.brightness.setTogether(!root.brightness.together)

            WToolTip {
                extraVisibleCondition: together.shouldShowTooltip
                text: Looks.tr("Change all screens together")
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 4

        WPanelIconButton {
            genuine: true
            iconName: WIcons.volumeIcon
            iconSize: 16
            onClicked: root.audio.toggleMute()
        }

        WSlider {
            id: volumeSlider

            Layout.fillWidth: true
            to: root.audio?.loudest ?? 1
            level: root.audio?.volume ?? 0
            scrollable: true
            onMoved: root.audio.setVolume(volumeSlider.wanted)
        }

        WPanelIconButton {
            onClicked: root.openVolumeControl()

            contentItem: Item {
                anchors.centerIn: parent

                Row {
                    anchors.centerIn: parent
                    spacing: 2

                    FluentIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        genuine: true
                        implicitSize: 16
                        icon: "options"
                    }

                    FluentIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        genuine: true
                        implicitSize: 12
                        icon: "chevron-right"
                    }
                }
            }
        }
    }
}
