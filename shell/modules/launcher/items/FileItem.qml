// SPDX-License-Identifier: GPL-3.0-or-later
// A file found by its name, or by the words in it
import QtQuick
import Quickshell.Widgets
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

Item {
    id: root

    required property var hit
    required property ScreenState screenState
    readonly property var finder: SettingsKit.services?.search ?? null

    function launch(): void {
        root.finder?.open(root.hit);
        root.screenState.launcher = false;
    }

    implicitHeight: Tokens.sizes.launcher.itemHeight

    StateLayer {
        radius: Tokens.rounding.large
        onClicked: root.launch()
    }

    Item {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.medium
        anchors.rightMargin: Tokens.padding.medium
        anchors.margins: Tokens.padding.small

        IconImage {
            id: icon

            asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
            source: SettingsKit.services?.apps?.iconForAny(root.finder?.icons(root.hit) ?? []) ?? ""
            implicitSize: parent.height * 0.8
            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            anchors.left: icon.right
            anchors.leftMargin: Tokens.spacing.medium
            anchors.right: folder.left
            anchors.rightMargin: Tokens.spacing.medium
            anchors.verticalCenter: icon.verticalCenter

            StyledText {
                width: parent.width
                text: root.hit?.name ?? ""
                font: Tokens.font.body.medium
                elide: Text.ElideMiddle
            }

            StyledText {
                width: parent.width
                text: root.hit?.line || (root.finder?.place(root.hit) ?? "")
                font: Tokens.font.body.small
                color: Colours.palette.onSurfaceVariant
                elide: Text.ElideRight
            }
        }

        Item {
            id: folder

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: implicitHeight
            implicitHeight: folderIcon.implicitHeight + Tokens.padding.small * 2

            StateLayer {
                radius: Tokens.rounding.full
                onClicked: {
                    root.finder?.show(root.hit);
                    root.screenState.launcher = false;
                }
            }

            MaterialIcon {
                id: folderIcon

                anchors.centerIn: parent
                text: root.hit?.line ? "find_in_page" : "folder_open"
                color: Colours.palette.onSurfaceVariant
            }
        }
    }
}
