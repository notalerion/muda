// Adapted from end-4/dots-hyprland (waffle/actionCenter/mainPage/MainPageBodySliders.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

ColumnLayout {
    id: root

    required property var services
    required property string screenName

    signal openVolumeControl()

    property real brightnessLevel: root.services?.brightness ? Number(root.services.brightness.levelFor(root.screenName)) : 1.0

    readonly property bool canDim: root.services?.brightness?.canSet?.(root.screenName) ?? true

    spacing: 12

    Connections {
        target: root.services?.brightness ?? null

        function onLevelChanged(changedScreen: string): void {
            if (changedScreen === "" || changedScreen === root.screenName)
                root.brightnessLevel = Number(root.services.brightness.levelFor(root.screenName));
        }
    }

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
            value: root.brightnessLevel
            scrollable: true
            onMoved: {
                if (root.services?.brightness?.setLevel)
                    root.services.brightness.setLevel(root.screenName, brightnessSlider.value);
            }
        }

        WPanelIconButton {
            opacity: 0
            enabled: false
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 4

        WPanelIconButton {
            genuine: true
            iconName: WIcons.volumeIcon
            iconSize: 16
            onClicked: {
                if (root.services?.audio?.toggleMute)
                    root.services.audio.toggleMute();
            }
        }

        WSlider {
            id: volumeSlider

            Layout.fillWidth: true
            value: Number(root.services?.audio?.volume ?? 0)
            scrollable: true
            onMoved: {
                if (root.services?.audio?.setVolume)
                    root.services.audio.setVolume(volumeSlider.value);
            }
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
                        icon: "speaker-settings"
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
