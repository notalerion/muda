// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/glyph/Glyph.qml (`top` and `islWin`), filled from services.notifications.popups
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    property bool allowed: false

    signal allWanted()

    property var notes: ({})
    readonly property int most: 4
    readonly property var waiting: root.allowed ? root.services.notifications?.popupsOn(root.screen?.name ?? "") ?? [] : []
    readonly property var arrived: root.waiting.slice(0, root.most)
    readonly property int beyond: root.waiting.length - root.arrived.length
    readonly property real s: Math.max(1, Theme.largerOn(root.screen))

    function tr(text: string): string {
        return root.services.i18n?.tr(text) ?? text;
    }

    function at(key: string): int {
        for (let i = 0; i < stack.count; i++)
            if (stack.get(i).key === key)
                return i;
        return -1;
    }

    function sync(): void {
        const now = root.arrived;
        root.notes = now.reduce((all, n) => Object.assign(all, { [String(n.id)]: n }), Object.assign({}, root.notes));
        for (let i = 0; i < stack.count; i++)
            stack.setProperty(i, "leaving", !now.some(n => String(n.id) === stack.get(i).key));
        for (let i = now.length - 1; i >= 0; i--) {
            const n = now[i];
            if (root.at(String(n.id)) >= 0)
                continue;
            const older = i + 1 < now.length ? root.at(String(now[i + 1].id)) : -1;
            stack.insert(older < 0 ? stack.count : older, { key: String(n.id), leaving: false });
            flash.critical = Number(n.urgency) === 2;
            flash.restart();
        }
    }

    function forget(key: string): void {
        const i = root.at(key);
        if (i < 0 || !stack.get(i).leaving)
            return;
        stack.remove(i);
        const left = Object.assign({}, root.notes);
        delete left[key];
        root.notes = left;
    }

    onArrivedChanged: root.sync()

    visible: stack.count > 0
    color: "transparent"
    anchors.top: true
    margins.top: Theme.barAt === "top" ? Math.ceil(78 * root.s) : 0
    implicitWidth: Math.ceil(640 * root.s)
    implicitHeight: Math.ceil((24 + root.most * 172 + 40) * root.s)
    mask: Region { item: col }
    WlrLayershell.namespace: "muda-proto-notifications-nothing"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Skin {
        tokens: root.tokens
        services: root.services
    }

    ListModel {
        id: stack
    }

    Timer {
        id: flash

        property bool critical: false

        interval: 3000
    }

    Item {
        width: 640
        height: root.implicitHeight / root.s
        scale: root.s
        transformOrigin: Item.TopLeft

        Seg {
            x: 20
            y: 4
            width: 600
            height: 4
            n: 12
            f: 1
            on: flash.critical ? Theme.red : Theme.fg
            visible: flash.running

            SequentialAnimation on opacity {
                running: flash.running && Theme.moving
                loops: Animation.Infinite

                NumberAnimation { from: 0.15; to: 1; duration: 720; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1; to: 0.15; duration: 1680; easing.type: Easing.InOutSine }
            }
        }

        Column {
            id: col

            x: 20
            y: 24
            width: 600

            Repeater {
                model: stack

                Drop {}
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.beyond > 0
                width: beyondWords.implicitWidth + 48
                height: 40
                radius: Theme.corner(20)
                color: openAll.containsMouse ? Theme.fg : Theme.surf("island")
                border { width: 1; color: Theme.fg }

                Lb {
                    id: beyondWords

                    anchors.centerIn: parent
                    text: root.tr("%1 more").arg(root.beyond)
                    color: openAll.containsMouse ? Theme.bg : Theme.fg
                }

                MouseArea {
                    id: openAll

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.allWanted()
                }
            }
        }
    }

    component Drop: Item {
        id: drop

        required property int index
        required property string key
        required property bool leaving
        property var note: null
        property bool choosing: false
        readonly property bool held: over.hovered && !drop.leaving
        readonly property var latest: root.notes[drop.key] ?? null
        readonly property bool critical: Number(drop.note?.urgency ?? 1) === 2
        readonly property var choices: drop.note?.buttons.length > 0 ? drop.note.actions.filter(a => a.text).slice(0, 3) : []

        property real p: 0
        property real roomShare: 1
        property real roomLeaving: 0
        readonly property real fall: drop.phase(0, 0.3)
        readonly property real grow: drop.phase(0.25, 0.8)
        readonly property real full: Math.max(86, words.height + 32)

        function phase(a: real, b: real): real {
            return 1 - Math.pow(1 - Math.max(0, Math.min(1, (drop.p - a) / (b - a))), 4);
        }

        onLatestChanged: {
            if (drop.latest)
                drop.note = drop.latest;
        }
        Component.onCompleted: {
            drop.note = drop.latest;
            drop.p = Qt.binding(() => drop.leaving ? 0 : 1);
        }
        onPChanged: {
            if (drop.leaving && drop.p <= 0)
                Qt.callLater(root.forget, drop.key);
        }
        onHeldChanged: root.services.notifications.holdPopup(drop.key, drop.held)
        Component.onDestruction: {
            if (drop.held)
                root.services?.notifications.holdPopup(drop.key, false);
        }

        HoverHandler {
            id: over
        }

        Behavior on p { NumberAnimation { duration: !Theme.moving ? 0 : drop.leaving ? 220 : 700 } }
        Behavior on roomShare { NumberAnimation { duration: Theme.moving ? 220 : 0; easing.type: Easing.OutCubic } }
        onLeavingChanged: {
            drop.roomLeaving = drop.leaving ? drop.height : 0;
            drop.roomShare = drop.leaving ? 0 : 1;
        }

        width: 600
        z: drop.leaving ? -1 : 0
        height: drop.roomLeaving > 0 ? drop.roomLeaving * drop.roomShare : (40 + (drop.full - 40) * drop.grow + 12) * drop.fall

        Rectangle {
            x: (600 - width) / 2
            y: -24 * (1 - drop.fall)
            width: 140 + 460 * drop.grow
            height: 40 + (drop.full - 40) * drop.grow
            opacity: drop.fall
            radius: Theme.corner(Math.min(34, height / 2))
            clip: true
            color: Theme.surf("island")
            border { width: 1; color: drop.critical ? Theme.red : Theme.fg }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                enabled: !drop.leaving
                onClicked: mouse => {
                    const service = root.services.notifications;
                    if (mouse.button === Qt.LeftButton)
                        service.invokeAction(drop.key, "default");
                    service.dismissPopup(drop.key);
                }
            }

            Item {
                anchors.centerIn: parent
                width: 600
                height: drop.full
                opacity: drop.phase(0.7, 1)

                Rectangle {
                    id: disc

                    x: 16
                    anchors.verticalCenter: parent.verticalCenter
                    width: 54
                    height: 54
                    radius: 27
                    color: Theme.tile("island")

                    AppSign {
                        anchors.centerIn: parent
                        width: 28
                        height: 28
                        names: [String(drop.note?.appIcon ?? ""), String(drop.note?.appName ?? "")]
                    }
                }

                Column {
                    id: words

                    anchors { left: disc.right; leftMargin: 16; right: more.left; rightMargin: 16; verticalCenter: parent.verticalCenter }

                    Lb {
                        width: parent.width
                        elide: Text.ElideRight
                        text: `${drop.note?.appName || root.tr("app")} · ${drop.note?.timeStr || root.tr("now")}`
                    }

                    Text {
                        width: parent.width
                        topPadding: 2
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: String(drop.note?.summary || drop.note?.appName || root.tr("Notification"))
                        font { family: Theme.ui; pixelSize: 17; weight: Font.DemiBold }
                        color: Theme.fg
                    }

                    Text {
                        width: parent.width
                        visible: text !== ""
                        elide: Text.ElideRight
                        maximumLineCount: 2
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        text: String(drop.note?.words ?? "")
                        font { family: Theme.ui; pixelSize: 14 }
                        color: Theme.grey
                    }

                    Row {
                        visible: drop.choices.length > 0
                        topPadding: 10
                        spacing: 8

                        Repeater {
                            model: drop.choices

                            Rectangle {
                                id: choice

                                required property var modelData

                                width: name.implicitWidth + 32
                                height: 30
                                radius: Theme.corner(15)
                                color: press.containsMouse ? Theme.fg : "transparent"
                                border { width: 1; color: Theme.grey }

                                Lb {
                                    id: name

                                    anchors.centerIn: parent
                                    text: choice.modelData.text
                                    color: press.containsMouse ? Theme.bg : Theme.fg
                                }

                                MouseArea {
                                    id: press

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !drop.leaving
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.services.notifications.invokeAction(drop.key, choice.modelData.identifier);
                                        root.services.notifications.dismissPopup(drop.key);
                                    }
                                }
                            }
                        }
                    }

                    NoteChoices {
                        width: parent.width
                        visible: drop.choosing
                        enabled: !drop.leaving
                        note: drop.note
                    }
                }

                Icon {
                    id: more

                    anchors { right: dot.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    visible: Boolean(drop.note)
                    text: "\u{F01D8}"
                    font.pixelSize: 20
                    color: drop.choosing ? Theme.fg : Theme.grey

                    Tap {
                        anchors.margins: -8
                        enabled: !drop.leaving
                        onTapped: drop.choosing = !drop.choosing
                    }
                }

                Rectangle {
                    id: dot

                    anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
                    visible: drop.index === 0
                    width: 12
                    height: 12
                    radius: 6
                    color: Theme.accent
                }
            }
        }
    }
}
