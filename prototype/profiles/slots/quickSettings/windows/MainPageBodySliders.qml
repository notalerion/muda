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
            level: root.brightnessLevel
            scrollable: true
            onMoved: root.services.brightness.setLevel(root.screenName, brightnessSlider.wanted)
        }

        WPanelIconButton {
            id: together

            readonly property bool there: Boolean(root.services?.brightness?.canTogether)

            opacity: together.there ? 1 : 0
            enabled: together.there
            Accessible.ignored: !together.there
            Accessible.name: Looks.tr("Change all screens together")
            genuine: true
            iconName: "project"
            iconSize: 16
            checked: Boolean(root.services?.brightness?.together)
            onClicked: root.services.brightness.setTogether(!root.services.brightness.together)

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
            onClicked: root.services.audio.toggleMute()
        }

        WSlider {
            id: volumeSlider

            Layout.fillWidth: true
            to: root.services?.audio?.loudest ?? 1
            level: Number(root.services?.audio?.volume ?? 0)
            scrollable: true
            onMoved: root.services.audio.setVolume(volumeSlider.wanted)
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
