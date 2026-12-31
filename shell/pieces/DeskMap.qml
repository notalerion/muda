// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at ScreenMap.qml of our Displays pages (one computer, one tile a screen) and ui-monitor-map.js of TwinDesk.
// All screens of all computers as they stand; a computer is dragged as one block. Colours and letters come from the style
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

Item {
    id: root

    required property var computers
    required property var ways
    property bool movable: true

    property color ink: "#ffffff"
    property color soft: "#c5c5c5"
    property color face: "#2d2d2d"
    property color faceLit: "#323232"
    property color line: "#9a9a9a"
    property color accent: "#4cc2ff"
    property color myFace: root.accent
    property color myInk: "#000000"
    property real radius: 4
    property string family: "Noto Sans"
    property string hereText
    property string onText
    property string offText

    signal moved(id: string, x: real, y: real)

    readonly property var screens: [].concat(...root.computers.map(c => c.screens.map(s => Object.assign({ owner: c.id }, s))))
    readonly property var drawn: RealSize.drawnScreens(root.screens)
    readonly property rect around: {
        const left = Math.min(...root.drawn.map(s => s.x));
        const top = Math.min(...root.drawn.map(s => s.y));
        return root.drawn.length > 0 ? Qt.rect(left, top, Math.max(...root.drawn.map(s => s.x + s.w)) - left, Math.max(...root.drawn.map(s => s.y + s.h)) - top) : Qt.rect(0, 0, 1, 1);
    }
    readonly property real zoom: Math.min((width - 2 * root.room) / root.around.width, (height - 2 * root.room) / root.around.height, root.largest)
    readonly property real room: 36
    readonly property real largest: root.drawn.length > 0 ? 190 / Math.max(...root.drawn.map(s => Math.max(s.w, s.h))) : 1
    readonly property real offX: (width - root.around.width * root.zoom) / 2 - root.around.x * root.zoom
    readonly property real offY: (height - root.around.height * root.zoom) / 2 - root.around.y * root.zoom

    function push(id: string, byX: real, byY: real): void {
        const shift = RealSize.droppedBy(root.screens, root.drawn, s => s.owner === id, { x: byX / root.zoom, y: byY / root.zoom });
        const it = root.computers.find(c => c.id === id);
        if (shift && (shift.x !== 0 || shift.y !== 0))
            root.moved(id, it.x + shift.x, it.y + shift.y);
    }

    implicitHeight: 300

    Repeater {
        model: root.computers.length

        Item {
            id: block

            required property int index
            readonly property var computer: root.computers[block.index] ?? null
            readonly property string owner: block.computer?.id ?? ""
            readonly property bool me: Boolean(block.computer?.me)
            readonly property var parts: root.drawn.filter(s => s.owner === block.owner)
            readonly property int widest: block.parts.reduce((best, s, i) => s.w * s.h > block.parts[best].w * block.parts[best].h ? i : best, 0)
            readonly property string standing: block.me ? root.hereText : block.computer?.connected === undefined ? "" : block.computer.connected ? root.onText : root.offText
            property bool held: false
            property bool lit: false
            property point start

            width: root.width
            height: root.height
            z: block.held ? 2 : block.activeFocus ? 1 : 0
            opacity: block.computer?.connected === false ? 0.6 : 1
            activeFocusOnTab: root.movable && root.computers.length > 1

            Accessible.role: Accessible.Button
            Accessible.name: `${block.computer?.name ?? ""}, ${block.standing}`

            Keys.onPressed: event => {
                const way = ({ [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] })[event.key];
                if (!way || !root.movable)
                    return;
                event.accepted = true;
                const step = Math.min(...block.parts.map(s => Math.min(s.w, s.h))) * root.zoom / 4;
                root.push(block.owner, way[0] * step, way[1] * step);
            }

            Repeater {
                model: block.parts.length

                Rectangle {
                    id: tile

                    required property int index
                    readonly property var part: block.parts[tile.index] ?? null

                    x: root.offX + (tile.part?.x ?? 0) * root.zoom + 1.5
                    y: root.offY + (tile.part?.y ?? 0) * root.zoom + 1.5
                    width: Math.max(4, (tile.part?.w ?? 0) * root.zoom - 3)
                    height: Math.max(4, (tile.part?.h ?? 0) * root.zoom - 3)
                    radius: Math.min(root.radius, tile.height / 4)
                    color: block.me ? root.myFace : block.lit || block.held ? root.faceLit : root.face
                    border.width: block.activeFocus || block.held ? 2 : 1
                    border.color: block.activeFocus ? root.ink : block.held ? root.accent : root.line

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 10

                        Text {
                            width: parent.width
                            visible: tile.height > 24
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: block.computer?.name ?? ""
                            color: block.me ? root.myInk : root.ink
                            font.family: root.family
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        Text {
                            width: parent.width
                            visible: text !== "" && tile.index === block.widest && tile.height > 44
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: block.standing
                            color: block.me ? root.myInk : root.soft
                            font.family: root.family
                            font.pixelSize: 11
                        }
                        Text {
                            width: parent.width
                            visible: text !== "" && tile.height > 62
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: tile.part?.size ?? ""
                            color: block.me ? root.myInk : root.soft
                            font.family: root.family
                            font.pixelSize: 11
                        }
                    }

                    MouseArea {
                        id: hand

                        anchors.fill: parent
                        enabled: root.movable && root.computers.length > 1
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: block.held ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        onContainsMouseChanged: block.lit = hand.containsMouse
                        onPressed: event => {
                            block.start = hand.mapToItem(root, event.x, event.y);
                            block.held = true;
                        }
                        onPositionChanged: event => {
                            if (!block.held)
                                return;
                            const at = hand.mapToItem(root, event.x, event.y);
                            block.x = at.x - block.start.x;
                            block.y = at.y - block.start.y;
                        }
                        onReleased: {
                            const by = Qt.point(block.x, block.y);
                            block.letGo();
                            if (Math.hypot(by.x, by.y) >= 4)
                                root.push(block.owner, by.x, by.y);
                        }
                        onCanceled: block.letGo()
                    }
                }
            }

            function letGo(): void {
                block.held = false;
                block.x = 0;
                block.y = 0;
            }
        }
    }

    Repeater {
        model: root.ways.map(w => RealSize.drawnEdge(root.screens, root.drawn, s => s.owner === w.id, w)).filter(Boolean)

        Rectangle {
            id: way

            required property var modelData
            readonly property bool upright: ["left", "right"].includes(way.modelData.side)
            readonly property real long: (way.modelData.to - way.modelData.from) * root.zoom - 6

            z: 3
            x: root.offX + (way.upright ? way.modelData.at : way.modelData.from) * root.zoom + (way.upright ? -2 : 3)
            y: root.offY + (way.upright ? way.modelData.from : way.modelData.at) * root.zoom + (way.upright ? 3 : -2)
            width: way.upright ? 4 : way.long
            height: way.upright ? way.long : 4
            radius: 2
            color: way.modelData.open ? root.accent : root.soft
            opacity: way.modelData.open ? 1 : 0.5
            border.width: 1
            border.color: root.ink
        }
    }
}
