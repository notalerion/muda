// SPDX-License-Identifier: GPL-3.0-or-later
// A file found by its name, or by the words in it
import QtQuick
import Quickshell.Widgets
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

LauncherRow {
    id: root

    required property var modelData
    required property ScreenState screenState
    readonly property var finder: SettingsKit.services?.search ?? null

    onStarted: {
        root.modelData.run();
        root.screenState.launcher = false;
    }
    name.text: root.modelData?.name ?? ""
    name.elide: Text.ElideMiddle
    desc: root.modelData?.note ?? ""

    IconImage {
        asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
        source: SettingsKit.services?.apps?.iconForAny(root.finder?.icons(root.modelData?.file) ?? []) ?? ""
        implicitSize: parent.height * 0.8
        anchors.verticalCenter: parent.verticalCenter
    }

    end: Item {
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: implicitHeight
        implicitHeight: folderIcon.implicitHeight + Tokens.padding.small * 2

        StateLayer {
            radius: Tokens.rounding.full
            onClicked: {
                root.finder?.show(root.modelData?.file);
                root.screenState.launcher = false;
            }
        }

        MaterialIcon {
            id: folderIcon

            anchors.centerIn: parent
            text: root.modelData?.file.line ? "find_in_page" : "folder_open"
            color: Colours.palette.onSurfaceVariant
        }
    }
}
