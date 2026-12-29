pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Colours")
    isSubPage: true

    readonly property var accent: SettingsKit.services?.accent ?? null
    // One of each hue: the generator makes light and dark shades by itself
    readonly property var choices: ["#b3261e", "#c4501b", "#a87900", "#5c8a1f", "#1e8a5a", "#00838f", "#1a73c8", "#4a5fc1", "#7b52ab", "#b0437f", "#6f6f78"]

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        ToggleRow {
            first: true
            last: true
            text: Tr.tr("Automatic colours")
            subtext: Tr.tr("From your scheme or the wallpaper. Turn off to keep one colour")
            checked: root.accent?.automatic ?? true
            onToggled: {
                if (checked)
                    root.accent.reset();
                else
                    root.accent.pick(String(Colours.palette.primary));
            }
        }

        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.large
            Layout.rightMargin: Tokens.padding.large
            spacing: Tokens.spacing.medium

            Repeater {
                model: [...new Set([...root.choices, ...(root.accent?.recent ?? [])])]

                StyledRect {
                    id: swatch

                    required property string modelData
                    readonly property bool chosen: !root.accent?.automatic && root.accent?.value === swatch.modelData

                    implicitWidth: 52
                    implicitHeight: 52
                    radius: swatch.chosen ? Tokens.rounding.medium : width / 2
                    color: swatch.modelData

                    Behavior on radius {
                        Anim {}
                    }

                    MaterialIcon {
                        anchors.centerIn: parent
                        visible: swatch.chosen
                        text: "check"
                        color: "#ffffff"
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.accent.pick(swatch.modelData)
                    }
                }
            }
        }
    }
}
