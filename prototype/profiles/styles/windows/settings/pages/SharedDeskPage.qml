// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Mouse, keyboard, copied text and files across computers. What it shows and does: sys.desk
Page {
    id: root

    readonly property var desk: root.sys?.desk ?? null
    readonly property bool on: Boolean(root.desk?.deskEnabled)
    readonly property bool twin: Boolean(root.desk?.twin)
    readonly property var peers: root.desk?.peers ?? []
    // The computer in the hand, and the side it would go to
    property string held: ""
    property string wanted: ""
    property var holding: null

    function sideName(side: string): string {
        return ({ left: root.tr("Left"), right: root.tr("Right"), top: root.tr("Above") })[side] ?? root.tr("Below");
    }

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
        visible: root.twin && (root.desk?.built === false || Boolean(root.desk?.building))
        icon: "build"
        title: root.desk?.building ? root.tr("Building TwinDesk") : root.tr("TwinDesk is not built yet")
        sub: root.desk?.building ? root.desk.buildStep : root.tr("The program behind this. It is downloaded and compiled once, about 118 MB")

        Rectangle {
            visible: Boolean(root.desk?.building)
            x: 58
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            width: parent.width - 200
            height: 3
            radius: 1.5
            color: root.kit?.dividerColor ?? "#323232"

            Rectangle {
                width: parent.width * (root.desk?.buildPart ?? 0)
                height: parent.height
                radius: 1.5
                color: root.kit?.accent ?? "#4cc2ff"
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
        text: root.tr("Drag a computer to the side where it stands. The pointer goes over that edge of the screen.")
    }
    Rectangle {
        id: map

        readonly property int tileW: 132
        readonly property int tileH: 76

        function place(side: string): point {
            const x = (map.width - map.tileW) / 2;
            const y = (map.height - map.tileH) / 2;
            return ({
                    left: Qt.point(x - map.tileW - 4, y),
                    right: Qt.point(x + map.tileW + 4, y),
                    top: Qt.point(x, y - map.tileH - 4)
                })[side] ?? Qt.point(x, y + map.tileH + 4);
        }

        width: root.width
        height: 280
        radius: 4
        color: root.kit?.cardColor ?? "#2b2b2b"
        border.width: 1
        border.color: root.kit?.cardBorderColor ?? "#353535"

        // Where the one in the hand would land
        Rectangle {
            readonly property point at: map.place(root.wanted)

            visible: root.held !== ""
            x: at.x
            y: at.y
            width: map.tileW
            height: map.tileH
            radius: 4
            color: "transparent"
            border.width: 2
            border.color: root.kit?.accent ?? "#4cc2ff"
        }

        Rectangle {
            readonly property point at: Qt.point((map.width - width) / 2, (map.height - height) / 2)

            x: at.x
            y: at.y
            width: map.tileW
            height: map.tileH
            radius: 4
            color: root.kit?.accent ?? "#4cc2ff"

            Label {
                page: root
                anchors.centerIn: parent
                width: parent.width - 16
                horizontalAlignment: Text.AlignHCenter
                text: root.tr("This PC")
                font.weight: Font.DemiBold
                color: root.kit?.accentFg ?? "#000000"
            }
        }

        Repeater {
            model: root.peers

            Rectangle {
                id: tile

                required property var modelData
                readonly property string side: String(tile.modelData.position ?? "right")
                readonly property point home: map.place(tile.side)

                function goHome(): void {
                    tile.x = Qt.binding(() => tile.home.x);
                    tile.y = Qt.binding(() => tile.home.y);
                }

                x: tile.home.x
                y: tile.home.y
                z: hand.drag.active ? 2 : 1
                width: map.tileW
                height: map.tileH
                radius: 4
                color: (hand.containsMouse ? root.kit?.cardHover : root.kit?.inputBg) ?? "#2d2d2d"
                border.width: 1
                border.color: root.kit?.inputBottomBorder ?? "#9a9a9a"

                Column {
                    anchors.centerIn: parent
                    width: parent.width - 16

                    Label {
                        page: root
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: String(tile.modelData.label || tile.modelData.fingerprint)
                        textFormat: Text.PlainText
                        font.weight: Font.DemiBold
                    }
                    Label {
                        page: root
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        soft: true
                        font.pixelSize: 12
                        text: tile.modelData.connected === undefined ? root.sideName(tile.side) : tile.modelData.connected ? root.tr("Connected") : root.tr("Not connected")
                    }
                }

                MouseArea {
                    id: hand

                    anchors.fill: parent
                    enabled: !root.twin || root.on
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    drag.target: tile
                    drag.minimumX: 0
                    drag.maximumX: map.width - tile.width
                    drag.minimumY: 0
                    drag.maximumY: map.height - tile.height
                    onPressed: {
                        root.wanted = tile.side;
                        root.held = String(tile.modelData.fingerprint);
                    }
                    onPositionChanged: {
                        if (!drag.active)
                            return;
                        const dx = (tile.x + tile.width / 2 - map.width / 2) / tile.width;
                        const dy = (tile.y + tile.height / 2 - map.height / 2) / tile.height;
                        root.wanted = Math.abs(dx) >= Math.abs(dy) ? (dx < 0 ? "left" : "right") : dy < 0 ? "top" : "bottom";
                    }
                    onReleased: {
                        const side = root.wanted;
                        const id = root.held;
                        root.held = "";
                        tile.goHome();
                        if (side !== tile.side)
                            root.desk.movePeer(id, side);
                    }
                    onCanceled: {
                        root.held = "";
                        tile.goHome();
                    }
                }
            }
        }

        Label {
            page: root
            visible: root.peers.length === 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: map.height - 48
            soft: true
            text: root.tr("No other computers yet")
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
        sub: root.twin ? root.tr("Ctrl+Alt+C copies files, Ctrl+Alt+V pastes them on the other computer") : root.tr("Every copied file is sent at once, saved in one folder and never opened")
        on: Boolean(root.desk?.filesEnabled)
        onMoved: on => root.desk.setSetting("files", on)
    }
    SwitchRow {
        page: root
        visible: root.twin
        icon: "phone"
        title: root.tr("Phone")
        sub: root.tr("Lets a phone with the TwinDesk app join, also over Bluetooth")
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
