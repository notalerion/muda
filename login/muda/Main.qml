// SPDX-License-Identifier: GPL-3.0-or-later
//
// Which sign-in is shown: after the start of the computer the plain one, after signing out that of the style that was on.
// The session leaves its look as the name of a folder in /run/muda-login (shell/profiles/SignInLook.qml): UID.LOOK, the
// newest counts, and its clock as UID.clock12 or UID.clock24. Only names are read there. Its wallpaper comes from /run/muda-sign-in, where login/common/pictures.py puts
// what it has checked. Whatever is not in the list is the plain one.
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
        const names = words.status === FolderListModel.Ready ? Array.from({ length: words.count }, (_, i) => String(words.get(i, "fileName"))) : [];
        const newest = names.find(name => /^[0-9]+\.(windows|nothing|default)$/.test(name)) ?? "";
        const [, account, look] = newest.match(/^([0-9]+)\.([a-z]+)$/) ?? [];
        const hours = ["12", "24"].find(h => names.includes(`${account}.clock${h}`)) ?? "";
        const accentEntry = account ? (names.find(name => name.startsWith(`${account}.accent_`) && /^[0-9]+\.accent_[0-9a-f]{6}$/.test(name)) ?? "") : "";
        const accent = accentEntry !== "" ? `#${accentEntry.slice(-6)}` : "";
        if (root.looks.includes(look))
            page.setSource(Qt.resolvedUrl(`${look}/Main.qml`), { sessionPicture: `file:///run/muda-sign-in/${account}.jpg`, sessionHours: hours, sessionAccent: accent });
        else
            page.source = root.plain;
    }

    FolderListModel {
        id: words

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
