// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

// Mouse, keyboard, copied text and files across computers. What it shows and does: sys.desk
Page {
    id: root

    readonly property var desk: root.sys?.desk ?? null
    readonly property bool on: Boolean(root.desk?.deskEnabled)
    readonly property bool twin: Boolean(root.desk?.twin)
    readonly property var peers: root.desk?.peers ?? []
    readonly property var computers: root.desk?.computers ?? []
    readonly property var gone: root.twin && root.on ? root.peers.filter(p => !p.connected) : []
    property var leaving: null
    property var holding: null

    function hold(): void {
        if (root.holding === root.desk)
            return;
        root.holding?.hold(false);
        root.holding = root.desk;
        root.holding?.hold(true);
    }

    onDeskChanged: hold()
    Component.onCompleted: hold()
    Component.onDestruction: root.holding?.hold(false)

    SwitchRow {
        page: root
        icon: "shared_desk"
        title: root.tr("Shared desk")
        sub: root.tr("Use one mouse and keyboard on all your computers on this network")
        enabled: !root.desk?.busy && !root.desk?.building
        on: root.on
        onMoved: on => {
            if (on && root.twin && !root.desk.built)
                build.open();
            else
                root.desk.setDeskEnabled(on);
        }
    }
    LinkRow {
        page: root
        arrow: false
        visible: root.twin && (root.desk?.built === false || Boolean(root.desk?.old) || Boolean(root.desk?.building))
        icon: "build"
        title: root.desk?.building ? root.tr("Building TwinDesk") : root.desk?.old ? root.tr("TwinDesk has to be built again once") : root.tr("TwinDesk is not built yet")
        sub: root.desk?.building ? root.desk.buildStep : root.desk?.old ? root.tr("Until then your computers cannot be arranged here") : root.tr("The program behind this. It is downloaded and compiled once, about 118 MB")

        Rectangle {
            visible: Boolean(root.desk?.building)
            x: 58
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            width: parent.width - 200
            height: 3
            radius: 1.5
            color: root.kit.dividerColor

            Rectangle {
                width: parent.width * (root.desk?.buildPart ?? 0)
                height: parent.height
                radius: 1.5
                color: root.kit.accent
            }
        }
        PushButton {
            page: root
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: root.desk?.building ? root.tr("Cancel") : root.tr("Build")
            onClicked: {
                if (root.desk.building)
                    root.desk.stopBuild();
                else
                    build.open();
            }
        }
    }
    Dialog {
        id: build

        page: root
        title: root.tr("Build TwinDesk?")
        accept: root.tr("Download and build")
        onAccepted: root.desk.build()

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            text: root.tr("About 118 MB come from github.com and npmjs.org and are checked against fixed checksums. After that it is compiled here, which takes some minutes, and Shared desk is turned on.")
        }
    }
    ErrorLabel {
        page: root
        width: root.width
        topPadding: 4
        text: [root.tr("Running"), root.tr("Stopped"), root.tr("TwinDesk is not built yet")].includes(root.desk?.statusMessage) ? "" : (root.desk?.statusMessage ?? "")
    }

    LinkRow {
        page: root
        arrow: false
        visible: root.twin && root.on && root.desk?.access === false
        icon: "keyboard"
        title: root.tr("Allow mouse and keyboard")
        sub: root.tr("Asks for your password. Only the helper of TwinDesk gets this right, not your whole account")

        PushButton {
            page: root
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            enabled: !root.desk?.busy
            text: root.tr("Allow")
            onClicked: root.desk.giveAccess()
        }
    }

    LinkRow {
        page: root
        arrow: false
        visible: root.twin && !root.on && root.desk?.built === true && root.desk?.given === true
        icon: "keyboard"
        title: root.tr("Take back mouse and keyboard")
        sub: root.tr("The helper of TwinDesk may still read all keys, though the shared desk is off. Asks for your password")

        PushButton {
            page: root
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            enabled: !root.desk?.busy
            text: root.tr("Take back")
            onClicked: root.desk.takeAccess()
        }
    }

    LinkRow {
        page: root
        arrow: false
        visible: root.twin && root.on && root.desk?.canOpenWall === true
        icon: "shield"
        title: root.tr("Let your computers in")
        sub: root.desk?.wallText ?? ""

        PushButton {
            page: root
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            enabled: !root.desk?.busy
            text: root.tr("Allow")
            onClicked: root.desk.fitWall()
        }
    }
    Label {
        page: root
        visible: root.twin && root.on && text !== "" && !root.desk?.canOpenWall
        width: root.width
        topPadding: 8
        wrapMode: Text.Wrap
        soft: true
        text: root.desk?.wallText ?? ""
    }

    Heading {
        page: root
        text: root.tr("Arrange your computers")
    }
    Label {
        page: root
        width: root.width
        bottomPadding: 8
        wrapMode: Text.Wrap
        soft: true
        text: [root.tr("Drag a computer to where it stands. The pointer goes over where screens touch, at the lit edges."), root.tr("No computer is the main one: whichever mouse you move goes over the edge to the other.")].join("\n")
    }
    Rectangle {
        width: root.width
        height: map.height
        radius: root.kit.cardRadius
        color: root.kit.cardColor
        border.width: 1
        border.color: root.kit.cardBorderColor

        DeskMap {
            id: map

            width: parent.width
            height: 300
            computers: root.computers
            ways: root.desk?.ways ?? []
            movable: !root.twin || root.on
            ink: root.kit.fg
            soft: root.kit.subfg
            face: root.kit.inputBg
            faceLit: root.kit.cardHover
            line: root.kit.inputBottomBorder
            accent: root.kit.accent
            myInk: root.kit.accentFg
            family: root.kit.fontFamily
            hereText: root.tr("This PC")
            onText: root.tr("Connected")
            offText: root.tr("Not connected")
            onMoved: (id, x, y) => root.desk.moveComputer(id, x, y)
        }
        Label {
            page: root
            visible: text !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.computers.length > 0 ? parent.height - 30 : (parent.height - height) / 2
            soft: true
            text: root.computers.length > 1 ? "" : root.twin && !root.on ? root.tr("Turn on shared desk to arrange your computers") : root.computers.length === 1 ? root.tr("No other computers yet") : root.desk?.old ? "" : root.tr("Waiting for TwinDesk")
        }
    }
    Repeater {
        model: root.gone

        LinkRow {
            id: goneRow

            required property var modelData

            page: root
            arrow: false
            icon: "monitor"
            title: goneRow.modelData.label
            sub: root.tr("Not connected")

            PushButton {
                page: root
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                enabled: !root.desk?.busy
                text: root.tr("Remove")
                onClicked: {
                    root.leaving = goneRow.modelData;
                    remove.open();
                }
            }
        }
    }
    Dialog {
        id: remove

        page: root
        title: root.tr("Remove %1?").arg(root.leaving?.label ?? "")
        accept: root.tr("Remove")
        onAccepted: root.desk.removeComputer(root.leaving.fingerprint)

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            text: root.tr("It leaves this map. To use it here again, both computers have to be connected anew with the same number.")
        }
    }
    LinkRow {
        page: root
        visible: root.twin
        enabled: root.on
        external: true
        icon: "link_add"
        title: root.tr("Add a computer or a phone")
        sub: root.on ? root.tr("Opens TwinDesk. Check that both devices show the same number") : root.tr("Turn on shared desk first")
        onOpened: root.desk.openWindow()
    }

    Heading {
        page: root
        text: root.tr("Share across devices")
    }
    SwitchRow {
        page: root
        icon: "keyboard"
        title: root.tr("Mouse and keyboard")
        sub: root.tr("Move the pointer over the edge of the screen to the next computer")
        on: Boolean(root.desk?.pointerEnabled)
        onMoved: on => root.desk.setSetting("pointer", on)
    }
    SwitchRow {
        page: root
        icon: "clipboard"
        title: root.tr("Clipboard")
        sub: root.tr("Copied text and pictures. What a password manager copies stays here")
        on: Boolean(root.desk?.clipboardEnabled)
        onMoved: on => root.desk.setSetting("clipboard", on)
    }
    SwitchRow {
        page: root
        icon: "folder"
        title: root.tr("Files")
        sub: root.twin ? root.tr("Drag a file against the edge and keep pushing, or copy it with Ctrl+Alt+C and paste it there with Ctrl+Alt+V. It lands in the open folder or on the desktop under the pointer, else in Downloads; a folder inside a window cannot be aimed at") : root.tr("Every copied file is sent at once, saved in one folder and never opened")
        on: Boolean(root.desk?.filesEnabled)
        onMoved: on => root.desk.setSetting("files", on)
    }
    SwitchRow {
        page: root
        visible: root.twin
        icon: "phone"
        title: root.tr("Phone")
        sub: root.tr("Lets a phone with the TwinDesk app join, also over Bluetooth. Computers you paired can then see and use a phone that is connected here")
        on: Boolean(root.desk?.phoneEnabled)
        onMoved: on => root.desk.setSetting("phone", on)
    }

    Heading {
        page: root
        text: root.tr("Related settings")
    }
    ComboRow {
        page: root
        visible: (root.desk?.installed ?? []).length > 1
        icon: "apps"
        title: root.tr("App")
        sub: root.tr("All your computers need the same one")
        choices: (root.desk?.programs ?? []).map(p => ({ text: p.label, value: p.module }))
        value: root.desk?.module ?? null
        onPicked: value => root.desk.setProgram(value)
    }
    ComboRow {
        page: root
        visible: !root.twin
        icon: "pointer"
        title: root.tr("Direction")
        choices: [
            { text: root.tr("Send and receive"), value: "both" },
            { text: root.tr("Send only"), value: "give" },
            { text: root.tr("Receive only"), value: "receive" },
            { text: root.tr("Automatic (send on battery)"), value: "auto" }
        ]
        value: root.desk?.role ?? "both"
        onPicked: value => root.desk.setSetting("role", value)
    }
    ComboRow {
        page: root
        visible: !root.twin
        icon: "clipboard"
        title: root.tr("Largest clipboard content")
        choices: [1, 5, 10, 25, 50].map(n => ({ text: `${n} MB`, value: n }))
        value: root.desk?.clipboardMaxMb ?? 10
        otherText: `${root.desk?.clipboardMaxMb ?? 10} MB`
        onPicked: value => root.desk.setSetting("clipboard_max_mb", value)
    }
    ComboRow {
        page: root
        visible: !root.twin
        icon: "folder"
        title: root.tr("Largest file transfer")
        choices: [5, 10, 25, 50, 100].map(n => ({ text: `${n} MB`, value: n }))
        value: root.desk?.fileMaxMb ?? 25
        otherText: `${root.desk?.fileMaxMb ?? 25} MB`
        onPicked: value => root.desk.setSetting("file_max_mb", value)
    }
    ValueRow {
        page: root
        visible: !root.twin
        icon: "folder"
        title: root.tr("Received files")
        value: root.desk?.fileReceiveDir || "~/Downloads/SharedDesk"
    }
    ValueRow {
        page: root
        visible: !root.twin && Boolean(root.desk?.localFingerprint)
        icon: "key"
        title: root.tr("Fingerprint of this PC")
        value: String(root.desk?.localFingerprint ?? "").slice(0, 23)
    }
}
