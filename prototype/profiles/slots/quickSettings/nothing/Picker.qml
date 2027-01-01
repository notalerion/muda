// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Picker.qml
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/nothing/glyph"

Rectangle {
    id: root

    required property var services
    property string kind
    property string shown
    property real max: Infinity
    property string ask: ""
    property string watched: ""

    readonly property var net: root.services.network
    readonly property var bt: root.services.bluetooth
    readonly property bool isWifi: root.shown === "network"
    readonly property bool on: root.isWifi ? root.net.wifiProblem === "" : root.bt.enabled

    signal leaving
    signal done

    readonly property var nets: {
        const seen = {};
        return !root.isWifi || !root.on ? [] : Array.from(root.net.networks ?? []).filter(n => n?.ssid && !seen[n.ssid] && (seen[n.ssid] = true)).map(n => ({
                    id: String(n.ssid),
                    name: String(n.ssid),
                    on: Boolean(n.active),
                    known: Boolean(n.known),
                    busy: Boolean(n.connecting),
                    locked: Boolean(n.secured),
                    needsKey: Boolean(n.needsKey),
                    refused: Boolean(n.refusedText),
                    strength: Math.max(0, Math.min(100, Math.round(Number(n.strength ?? 0))))
                })).sort((a, b) => b.on - a.on || b.known - a.known || b.strength - a.strength).slice(0, 8);
    }
    readonly property var devs: root.isWifi || !root.on ? [] : Array.from(root.bt.devices ?? []).filter(d => d.paired || d.name).map(d => ({
                id: String(d.id),
                name: String(d.name || d.id),
                on: Boolean(d.connected),
                known: Boolean(d.paired),
                busy: Boolean(d.connecting || d.pairing),
                icon: String(d.icon),
                battery: d.percent
            })).slice(0, 8)
    readonly property var rows: root.ask !== "" ? root.nets.filter(n => n.name === root.ask) : root.isWifi ? root.nets : root.devs
    readonly property bool askedIsOn: root.ask !== "" && root.nets.some(n => n.name === root.ask && n.on)
    readonly property string trouble: root.isWifi ? String(root.net.connectError ?? "") : String(root.bt.error ?? "")

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function watch(kind: string): void {
        if (kind === root.watched)
            return;
        root.services[root.watched]?.watch(false);
        root.watched = kind;
        root.services[kind]?.clearError();
        root.services[kind]?.watch(true);
    }

    function bars(n: var): string {
        const i = Math.min(3, Math.floor(n.strength / 25));
        return (n.locked ? ["\u{F0920}", "\u{F0923}", "\u{F0926}", "\u{F0929}"] : ["\u{F091F}", "\u{F0922}", "\u{F0925}", "\u{F0928}"])[i];
    }

    function btIcon(i: string): string {
        return /audio|head/.test(i) ? "\u{F02CB}" : /mouse/.test(i) ? "\u{F037D}" : /keyboard/.test(i) ? "\u{F030C}" : /phone/.test(i) ? "\u{F03F2}" : "\u{F00AF}";
    }

    SecondPress {
        id: again
    }

    function tap(o: var): void {
        again.sure = false;
        if (!root.isWifi) {
            root.bt.toggleDevice(o.id);
            return;
        }
        root.net.clearError();
        if (o.on)
            root.net.portal ? root.net.openPortal() : root.net.disconnect();
        else if (o.needsKey)
            root.ask = o.name;
        else
            root.net.connect(o.name, "");
    }

    function forget(o: var): void {
        if (!o.known)
            return;
        again.about = o.id;
        if (again.press())
            root.isWifi ? root.net.forget(o.name) : root.bt.forget(o.id);
    }

    function closePassword(): bool {
        if (root.ask === "")
            return false;
        root.ask = "";
        return true;
    }

    Component.onCompleted: root.begin()
    Component.onDestruction: root.watch("")
    onKindChanged: root.begin()
    function begin(): void {
        if (root.kind !== "")
            root.shown = root.kind;
        root.ask = "";
        again.sure = false;
        root.watch(root.kind);
        fl.contentY = 0;
    }

    onAskChanged: {
        Secret.wipe(pw);
        if (root.ask === "")
            root.done();
        else
            Qt.callLater(() => pw.forceActiveFocus());
    }
    onAskedIsOnChanged: {
        if (root.askedIsOn)
            root.ask = "";
    }

    Connections {
        target: root.net

        function onConnectErrorSsidChanged(): void {
            if (root.kind === "network" && root.net.connectErrorKind === "password")
                root.ask = root.net.connectErrorSsid;
        }
    }

    height: Math.max(0, Math.min(list.height + 32, root.max))
    radius: Theme.corner(30)
    color: Theme.tile("quick")

    Flickable {
        id: fl

        x: 16
        y: 16
        width: parent.width - 32
        height: Math.max(0, parent.height - 32)
        contentHeight: list.height
        interactive: contentHeight > height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: list

            width: fl.width
            spacing: 4

            Item {
                width: parent.width
                height: 24

                Lb {
                    x: 4
                    anchors.verticalCenter: parent.verticalCenter
                    text: !root.on ? `${root.isWifi ? root.tr("Wi-Fi") : root.tr("Bluetooth")} · ${root.tr("off")}`
                        : root.ask !== "" ? root.tr("password")
                        : root.isWifi ? `${root.tr("networks")} · ${root.net.scanning ? root.tr("scanning") : root.nets.length}`
                        : `${root.tr("devices")} · ${root.bt.discovering ? root.tr("searching") : root.devs.length}`
                }

                Lb {
                    anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                    visible: root.on && root.isWifi
                    text: root.ask !== "" ? root.tr("cancel") : root.tr("rescan")
                    color: Theme.fg

                    Tap {
                        anchors.margins: -5
                        radius: 8
                        onTapped: root.ask !== "" ? (root.ask = "") : root.net.rescan()
                    }
                }
            }

            Repeater {
                model: KeyedRows {
                    objectProp: "id"
                    rows: root.rows
                }

                Rectangle {
                    id: row

                    required property var modelData
                    readonly property var o: row.modelData
                    readonly property bool sure: row.o.known && again.sure && again.about === row.o.id

                    width: list.width
                    height: 56
                    radius: Theme.corner(28)
                    color: hov.containsMouse || gone.visible ? Theme.s3 : "transparent"

                    Tap {
                        id: hov

                        radius: row.radius
                        anchors.margins: activeFocus ? 4 : 0
                        onTapped: root.tap(row.o)
                        onMenu: root.forget(row.o)
                        Keys.onDeletePressed: root.forget(row.o)
                    }

                    Rectangle {
                        id: ic

                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 44
                        height: 44
                        radius: 22
                        color: row.o.on ? Theme.fg : Theme.s3

                        Icon {
                            id: sign

                            anchors.centerIn: parent
                            text: root.isWifi ? root.bars(row.o) : root.btIcon(row.o.icon ?? "")
                            font.pixelSize: 19
                            color: row.o.on ? Theme.ink : Theme.fg

                            SequentialAnimation on opacity {
                                running: row.o.busy && root.kind !== ""
                                loops: Animation.Infinite
                                onRunningChanged: {
                                    if (!running)
                                        sign.opacity = 1;
                                }

                                NumberAnimation { to: 0.25; duration: 450 }
                                NumberAnimation { to: 1; duration: 450 }
                            }
                        }
                    }

                    Column {
                        anchors { left: ic.right; leftMargin: 14; right: parent.right; rightMargin: gone.visible ? 54 : 16; verticalCenter: parent.verticalCenter }

                        Text {
                            width: parent.width
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            text: row.o.name
                            font { family: Theme.ui; pixelSize: 15; weight: Font.DemiBold }
                            color: Theme.fg
                        }

                        Lb {
                            width: parent.width
                            elide: Text.ElideRight
                            px: 10
                            color: row.sure ? Theme.red : Theme.grey
                            text: row.sure ? root.tr("press again to forget") : root.isWifi
                                ? `${row.o.on ? (root.net.portal ? root.tr("sign in") : root.net.online === false ? root.tr("no internet") : root.tr("connected")) : row.o.busy ? root.tr("connecting") : row.o.refused ? root.tr("new password") : row.o.known ? root.tr("saved") : row.o.locked ? root.tr("secured") : root.tr("open")} · ${row.o.strength}%`
                                : (row.o.busy ? root.tr("connecting") : row.o.on ? root.tr("connected") : row.o.known ? root.tr("paired") : root.tr("pair")) + (row.o.battery >= 0 ? ` · ${row.o.battery}%` : "")
                        }
                    }

                    Icon {
                        id: gone

                        anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
                        visible: row.o.known && (hov.containsMouse || goneTap.containsMouse || hov.activeFocus || row.sure)
                        text: "\u{F01B4}"
                        font.pixelSize: 18
                        color: row.sure ? Theme.red : goneTap.containsMouse ? Theme.fg : Theme.grey

                        Tap {
                            id: goneTap

                            anchors.margins: -10
                            activeFocusOnTab: false
                            onTapped: root.forget(row.o)
                        }
                    }
                }
            }

            Rectangle {
                visible: root.ask !== ""
                width: list.width
                height: 56
                radius: Theme.corner(28)
                color: Theme.surf("quick")
                border { width: 1; color: root.trouble !== "" ? Theme.red : Theme.s3 }

                TextInput {
                    id: pw

                    Accessible.role: Accessible.EditableText
                    Accessible.passwordEdit: true

                    anchors { left: parent.left; leftMargin: 22; right: go.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    activeFocusOnTab: true
                    echoMode: TextInput.Password
                    passwordCharacter: "•"
                    font { family: Theme.mono; pixelSize: 16; letterSpacing: 2 }
                    color: Theme.fg
                    selectionColor: Theme.fg
                    selectedTextColor: Theme.ink
                    clip: true
                    onAccepted: go.send()

                    Lb {
                        visible: pw.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.tr("enter password")
                    }
                }

                Rectangle {
                    id: go

                    readonly property bool ready: pw.text.length >= (root.net?.networks.find(n => n.ssid === root.ask)?.shortestKey ?? 8)

                    function send(): void {
                        if (!go.ready)
                            return;
                        const word = pw.text;
                        Secret.wipe(pw);
                        root.net.connect(root.ask, word);
                    }

                    anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    width: 44
                    height: 44
                    radius: 22
                    color: go.ready ? Theme.fg : Theme.s3

                    Icon {
                        anchors.centerIn: parent
                        text: "\u{F0054}"
                        font.pixelSize: 19
                        color: go.ready ? Theme.ink : Theme.grey
                    }

                    Tap {
                        enabled: go.ready
                        onTapped: go.send()
                    }
                }
            }

            Lb {
                visible: root.ask !== "" && text !== ""
                x: 22
                width: list.width - 44
                wrapMode: Text.Wrap
                text: root.services.layouts?.passwordNote ?? ""
            }

            Column {
                id: pair

                readonly property var now: root.isWifi ? null : root.bt.pairing ?? null
                readonly property string step: String(pair.now?.step ?? "")

                visible: pair.now !== null
                x: 4
                width: list.width - 8
                topPadding: 6
                spacing: 12

                Lb {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: `${pair.now?.name ?? ""} · ${({
                            confirm: pair.now?.code ? root.tr("same code on the device?") : root.tr("allow it to connect?"),
                            type: root.tr("type this on the device, then enter"),
                            enter: root.tr("enter the code the device shows")
                        })[pair.step] ?? root.tr("pairing")}`
                }

                Num {
                    visible: text !== ""
                    text: String(pair.now?.code ?? "")
                }

                Rectangle {
                    visible: pair.step === "enter"
                    width: parent.width
                    height: 48
                    radius: Theme.corner(24)
                    color: Theme.surf("quick")

                    TextInput {
                        id: code

                        anchors { fill: parent; leftMargin: 22; rightMargin: 22 }
                        verticalAlignment: TextInput.AlignVCenter
                        activeFocusOnTab: true
                        maximumLength: 16
                        color: Theme.fg
                        font { family: Theme.mono; pixelSize: 16; letterSpacing: 2 }
                        onVisibleChanged: {
                            if (visible)
                                forceActiveFocus();
                        }
                        onAccepted: {
                            root.bt.answerPairing(code.text);
                            Secret.wipe(code);
                        }
                    }
                }

                Row {
                    spacing: 8

                    Word {
                        visible: pair.step === "confirm" || pair.step === "enter"
                        lit: true
                        text: pair.step === "enter" ? root.tr("ok") : root.tr("yes")
                        onTapped: pair.step === "enter" ? code.accepted() : root.bt.answerPairing(true)
                    }

                    Word {
                        text: pair.step === "confirm" ? root.tr("no") : root.tr("cancel")
                        onTapped: root.bt.answerPairing(false)
                    }
                }
            }

            Lb {
                visible: text !== ""
                x: 4
                width: list.width - 8
                topPadding: 4
                wrapMode: Text.Wrap
                px: 11
                text: root.trouble
                color: Theme.light ? Theme.red : Qt.lighter(Theme.red, 1.5)
            }

            Word {
                visible: !root.isWifi && Boolean(root.bt.errorAgain)
                text: root.tr("try again")
                onTapped: root.bt.tryAgain()
            }

            Lb {
                visible: root.isWifi && text !== ""
                x: 4
                width: list.width - 8
                wrapMode: Text.Wrap
                px: 11
                text: String(root.net.repairText || root.net.repaired || "")
            }

            Row {
                visible: root.isWifi && root.ask === "" && (fix.visible || Boolean(root.net.canSignIn))
                topPadding: 4
                spacing: 8

                Word {
                    id: fix

                    visible: String(root.net.connectFix ?? "") !== ""
                    text: root.tr(String(root.net.connectFix ?? ""))
                    onTapped: root.net.fixConnect()
                }

                Word {
                    visible: Boolean(root.net.canSignIn)
                    text: root.tr("open sign-in page")
                    onTapped: root.net.openPortal()
                }
            }

            Lb {
                visible: root.rows.length === 0 && root.ask === ""
                x: 4
                width: list.width - 8
                wrapMode: Text.Wrap
                topPadding: 4
                bottomPadding: 4
                text: root.isWifi ? (root.net.wifiProblemText || (root.net.scanning ? root.tr("looking for networks") : root.tr("no networks found")))
                    : (root.bt.problemText || (root.bt.discovering ? root.tr("looking for devices") : root.tr("no devices nearby")))
            }

            Row {
                id: near

                readonly property var service: root.services.near ?? null
                readonly property bool seen: (near.service?.visible ?? "nobody") !== "nobody"

                visible: !root.isWifi && near.service !== null && !near.service.shut
                topPadding: 8
                spacing: 8

                Word {
                    text: near.service?.phone ? near.service.phone.name + (near.service.phone.battery ? ` ${near.service.phone.battery.level}%` : "") : root.tr("phone")
                    lit: Boolean(near.service?.phone)
                    onTapped: {
                        root.leaving();
                        near.service.open("phone");
                    }
                }

                Word {
                    text: near.seen ? root.tr("visible") : root.tr("not visible")
                    lit: near.seen
                    onTapped: near.service.setVisible(near.seen ? "nobody" : "all")
                }

                Word {
                    text: root.tr("send")
                    onTapped: {
                        root.leaving();
                        near.service.openSend([]);
                    }
                }
            }
        }
    }

    component Word: Rectangle {
        id: word

        property alias text: label.text
        property bool lit: false

        signal tapped

        width: Math.min(label.implicitWidth + 32, 150)
        height: 36
        radius: Theme.corner(18)
        color: word.lit ? Theme.fg : Theme.s3

        Lb {
            id: label

            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 24)
            elide: Text.ElideRight
            px: 10
            color: word.lit ? Theme.ink : Theme.fg
        }

        Tap {
            onTapped: word.tapped()
        }
    }
}
