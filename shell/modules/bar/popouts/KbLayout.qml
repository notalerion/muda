pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

ColumnLayout {
    id: root

    readonly property var board: SettingsKit.services?.layouts ?? null
    readonly property var list: root.board?.list ?? []
    readonly property string active: root.nameOf(root.board?.active)

    function nameOf(layout: var): string {
        // TRANSLATORS: %1 = layout code, %2 = layout name
        return layout ? Tr.trCtx("%1 - %2", "keyboard layout code and name").arg(layout.layout.toUpperCase()).arg(layout.name) : "";
    }

    spacing: Tokens.spacing.small
    width: Tokens.sizes.bar.kbLayoutWidth

    Component.onCompleted: {
        root.board?.load();
        if (root.list.length > 4 && GlobalConfig.utilities.toasts.kbLimit)
            Toaster.toast(Tr.tr("Keyboard layout limit"), Tr.tr("XKB supports only 4 layouts at a time"), "warning");
    }

    StyledText {
        Layout.topMargin: Tokens.padding.medium
        Layout.rightMargin: Tokens.padding.extraSmall
        text: Tr.tr("Keyboard layouts")
        font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
    }

    ListView {
        model: ScriptModel {
            values: root.list.map((l, i) => i).filter(i => i !== root.board.current)
        }

        Layout.fillWidth: true
        Layout.rightMargin: Tokens.padding.extraSmall
        Layout.topMargin: Tokens.spacing.small

        clip: true
        interactive: true
        implicitHeight: Math.min(contentHeight, 320)
        visible: count > 0
        spacing: Tokens.spacing.small

        add: Transition {
            NumberAnimation {
                properties: "opacity"
                from: 0
                to: 1
                duration: 140 * Tokens.anim.durations.scale
            }
            NumberAnimation {
                properties: "y"
                duration: 180 * Tokens.anim.durations.scale
                easing.type: Easing.OutCubic
            }
        }
        remove: Transition {
            NumberAnimation {
                properties: "opacity"
                to: 0
                duration: 100 * Tokens.anim.durations.scale
            }
        }
        move: Transition {
            NumberAnimation {
                properties: "y"
                duration: 180 * Tokens.anim.durations.scale
                easing.type: Easing.OutCubic
            }
        }
        displaced: Transition {
            NumberAnimation {
                properties: "y"
                duration: 180 * Tokens.anim.durations.scale
                easing.type: Easing.OutCubic
            }
        }

        delegate: Item {
            id: kbDelegate

            required property int modelData
            readonly property bool isDisabled: modelData > 3

            width: ListView.view.width
            height: Math.max(36, rowText.implicitHeight + Tokens.padding.small)
            ToolTip.visible: isDisabled && layer.containsMouse
            ToolTip.text: Tr.tr("XKB limitation: maximum 4 layouts allowed")

            StateLayer {
                id: layer

                onClicked: {
                    if (!kbDelegate.isDisabled)
                        root.board.use(kbDelegate.modelData);
                }

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: parent.height - 4
                radius: Tokens.rounding.full
                enabled: !kbDelegate.isDisabled
            }

            StyledText {
                id: rowText

                anchors.verticalCenter: layer.verticalCenter
                anchors.left: layer.left
                anchors.right: layer.right
                anchors.leftMargin: Tokens.padding.extraSmall
                anchors.rightMargin: Tokens.padding.extraSmall
                text: root.nameOf(root.list[kbDelegate.modelData])
                elide: Text.ElideRight
                opacity: kbDelegate.isDisabled ? 0.4 : 1.0
            }
        }
    }

    Rectangle {
        visible: root.active !== ""
        Layout.fillWidth: true
        Layout.rightMargin: Tokens.padding.extraSmall
        Layout.topMargin: Tokens.spacing.small

        implicitHeight: 1
        color: Colours.palette.onSurfaceVariant
        opacity: 0.35
    }

    RowLayout {
        id: activeRow

        visible: root.active !== ""
        Layout.fillWidth: true
        Layout.rightMargin: Tokens.padding.extraSmall
        Layout.topMargin: Tokens.spacing.small
        spacing: Tokens.spacing.small

        opacity: 1
        scale: 1

        MaterialIcon {
            text: "keyboard"
            color: Colours.palette.primary
        }

        StyledText {
            Layout.fillWidth: true
            text: root.active
            elide: Text.ElideRight
            font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
            color: Colours.palette.primary
        }

        Connections {
            function onActiveChanged() {
                if (!activeRow.visible)
                    return;
                popIn.restart();
            }

            target: root
        }

        SequentialAnimation {
            id: popIn

            running: false

            ParallelAnimation {
                NumberAnimation {
                    target: activeRow
                    property: "opacity"
                    to: 0.0
                    duration: 70 * Tokens.anim.durations.scale
                }
                NumberAnimation {
                    target: activeRow
                    property: "scale"
                    to: 0.92
                    duration: 70 * Tokens.anim.durations.scale
                }
            }

            ParallelAnimation {
                NumberAnimation {
                    target: activeRow
                    property: "opacity"
                    to: 1.0
                    duration: 160 * Tokens.anim.durations.scale
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: activeRow
                    property: "scale"
                    to: 1.0
                    duration: 220 * Tokens.anim.durations.scale
                    easing.type: Easing.OutBack
                }
            }
        }
    }
}
