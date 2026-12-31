// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at shell/modules/bar/components/Programs.qml and slots/bar/windows/Tasks.qml
// The programs that run on this screen, as many as fit, and the card with the windows of one
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"
import qs.pieces

Pile {
    id: root

    required property var bar
    required property real room
    readonly property var options: root.bar.options
    readonly property var programs: root.bar.shown && root.options.get("programs") ? root.options.programsOn(root.bar.screenNameKey) : []
    readonly property int fit: Math.max(0, Math.floor((root.room + root.spacing) / (26 + root.spacing)))
    readonly property bool crowded: root.programs.length > root.fit
    readonly property var shown: root.programs.slice(0, root.crowded ? Math.max(0, root.fit - 1) : root.fit)
    property string pointed: ""
    property Item drag: null

    function dragOver(area: Item): void {
        if (area.containsDrag)
            root.drag = area;
        else if (root.drag === area)
            root.drag = null;
    }

    spacing: 14

    ButtonPlaces {
        wm: root.bar.services.wm
        screenName: root.bar.screenNameKey
        movedBy: [root.shown, root.x, root.y]
        buttons: () => root.shown.map((program, i) => ({ item: signs.itemAt(i), windows: program.windows }))
    }

    Repeater {
        id: signs

        model: KeyedRows {
            objectProp: "key"
            rows: root.shown
        }

        Item {
            id: sign

            required property var modelData
            readonly property var windows: sign.modelData.windows

            width: 26
            height: 26

            AppSign {
                anchors.centerIn: parent
                width: 22
                height: 22
                names: [sign.modelData.appId]
                role: String(root.bar.services.apps.identity(sign.modelData.appId)?.role ?? "")
                opacity: sign.modelData.minimized === sign.windows.length ? 0.4 : 1
            }
            Grid {
                x: root.vert ? -11 : (parent.width - width) / 2
                y: root.vert ? (parent.height - height) / 2 : parent.height + 7
                columns: root.vert ? 1 : 3
                spacing: 3

                Repeater {
                    model: Math.min(3, sign.windows.length)

                    Rectangle { width: 4; height: 4; radius: 2; color: sign.modelData.active ? root.bar.colours.fg : root.bar.colours.mute }
                }
            }
            HoverHandler {
                margin: 6
                cursorShape: Qt.PointingHandCursor
                onHoveredChanged: {
                    if (hovered) {
                        root.pointed = sign.modelData.key;
                        card.aim(sign, sign.modelData.key);
                    } else if (root.pointed === sign.modelData.key)
                        root.pointed = "";
                }
            }
            DragHold {
                id: hold

                anchors.fill: parent
                anchors.margins: -6
                onContainsDragChanged: root.dragOver(hold)
                onHeld: {
                    if (sign.windows.length < 2) {
                        root.options.bringWindow(sign.windows[0]);
                        return;
                    }
                    card.aim(sign, sign.modelData.key);
                    card.show();
                }
            }
            TapHandler {
                margin: 6
                onTapped: {
                    card.close();
                    root.options.openProgram(sign.modelData);
                }
            }
        }
    }
    Icon {
        visible: root.crowded && root.fit > 0
        text: "\u{F01D8}"
        color: root.bar.colours.grey
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: root.bar.toggle("taskView") }
    }

    BarCard {
        id: card

        property string key: ""
        readonly property var program: root.programs.find(p => p.key === card.key) ?? null
        property var windows: []

        function aim(sign: Item, key: string): void {
            card.key = key;
            card.at = sign.mapToItem(root.bar.ground, sign.width / 2, sign.height / 2);
        }

        bar: root.bar
        hot: card.hovered || root.drag !== null || root.pointed !== ""
        allowed: root.options.get("previews")
        delay: root.options.get("previewDelay")
        onProgramChanged: {
            if (card.program)
                card.windows = card.program.windows;
            else
                card.close();
        }

        content: Item {
            width: cards.width
            height: cards.height

            DragHold {
                id: cardsHold

                anchors.fill: parent
                anchors.margins: -card.padding
                onContainsDragChanged: root.dragOver(cardsHold)
            }

            Grid {
                id: cards

                spacing: 8
                columns: Math.max(1, Math.min(card.windows.length, Math.floor((root.bar.stageWidth - 160) / 258)))

                Repeater {
                    model: ScriptModel { values: card.windows.map(w => w.address) }

                    GlyphWindowCard {
                        id: tile

                        required property string modelData

                        services: root.bar.services
                        theme: cardTheme
                        toplevel: card.windows.find(w => w.address === tile.modelData) ?? null
                        previewSize: Qt.size(248, 140)
                        selected: Boolean(tile.toplevel?.activated)
                        onActivateRequested: {
                            root.options.openWindow(tile.toplevel);
                            card.close();
                        }

                        DragHold {
                            id: tileHold

                            anchors.fill: parent
                            onContainsDragChanged: root.dragOver(tileHold)
                            onHeld: {
                                root.options.bringWindow(tile.toplevel);
                                card.close();
                            }
                        }
                    }
                }
            }
        }
    }

    GlyphTheme {
        id: cardTheme

        tokens: root.bar.tokens
        services: root.bar.services
    }
}
