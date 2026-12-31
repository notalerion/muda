// SPDX-License-Identifier: GPL-3.0-or-later
//
// Which sign-in is shown: after the start of the computer the plain one, after signing out that of the style that was on.
// The session leaves its look as the name of a folder in /run/muda-login (shell/profiles/LockHost.qml): UID.LOOK, the
// newest counts. Only names are read, nothing of a user is opened. Whatever is not in the list is the plain one.
// New: looked at the themes of SDDM, none of them chooses.
import QtQuick
import Qt.labs.folderlistmodel

Rectangle {
    id: root

    readonly property var looks: ["windows", "nothing", "default"]
    readonly property url plain: Qt.resolvedUrl("Plain.qml")

    width: 1920
    height: 1080
    color: "#0b0b0c"

    function decide(): void {
        if (page.source.toString() !== "")
            return;
        const newest = left.status === FolderListModel.Ready && left.count > 0 ? String(left.get(0, "fileName")) : "";
        const look = newest.match(/^[0-9]+\.([a-z]+)$/)?.[1] ?? "";
        page.source = root.looks.includes(look) ? Qt.resolvedUrl(`${look}/Main.qml`) : root.plain;
    }

    FolderListModel {
        id: left

        folder: "file:///run/muda-login"
        showFiles: false
        sortField: FolderListModel.Time
        onStatusChanged: {
            if (status === FolderListModel.Ready)
                Qt.callLater(root.decide);
        }
    }
    Timer {
        interval: 700 // no other end: a folder that is not there never becomes Ready
        running: true
        onTriggered: root.decide()
    }

    Loader {
        id: page

        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape && event.modifiers === (Qt.ControlModifier | Qt.ShiftModifier))
                page.source = root.plain;
        }
        onStatusChanged: {
            if (status === Loader.Error && source !== root.plain)
                Qt.callLater(() => page.source = root.plain);
        }
    }
}
