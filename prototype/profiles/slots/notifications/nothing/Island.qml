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

    property var notes: ({})
    readonly property int most: 4
    readonly property var arrived: root.allowed ? Array.from(root.services.notifications?.popups ?? []).slice(0, root.most) : []
    readonly property real s: Math.max(1, Theme.scaleOf(root.screen))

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
        for (const n of now.slice().reverse()) {
            if (root.at(String(n.id)) >= 0)
                continue;
            stack.insert(0, { key: String(n.id), leaving: false });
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
    implicitHeight: Math.ceil((24 + root.most * 172) * root.s)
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
        }
    }

    component Drop: Item {
        id: drop

        required property int index
        required property string key
        required property bool leaving
        property var note: null
        readonly property var latest: root.notes[drop.key] ?? null
        readonly property bool critical: Number(drop.note?.urgency ?? 1) === 2
        readonly property bool acts: Array.from(drop.note?.actions ?? []).some(a => a.identifier === "default")
        readonly property var choices: {
            const all = Array.from(drop.note?.actions ?? []).filter(a => a.text);
            return all.some(a => a.identifier !== "default") ? all.slice(0, 3) : [];
        }

        property real p: 0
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
        Behavior on p { NumberAnimation { duration: !Theme.moving ? 0 : drop.leaving ? 450 : 700 } }

        width: 600
        height: (40 + (drop.full - 40) * drop.grow + 12) * drop.fall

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
                    if (mouse.button === Qt.LeftButton && drop.acts)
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

                    Icon {
                        anchors.centerIn: parent
                        visible: picture.status !== Image.Ready
                        text: "\u{F009A}"
                        font.pixelSize: 24
                    }

                    GlyphAppImage {
                        id: picture

                        anchors.centerIn: parent
                        width: 28
                        height: 28
                        services: root.services
                        names: [String(drop.note?.appIcon ?? ""), String(drop.note?.appName ?? "")]
                        layer.enabled: true
                        layer.effect: Dm { step: 2 }
                    }
                }

                Column {
                    id: words

                    anchors { left: disc.right; leftMargin: 16; right: dot.left; rightMargin: 16; verticalCenter: parent.verticalCenter }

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
                        text: Plain.of(drop.note?.body)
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
