// SPDX-License-Identifier: GPL-3.0-or-later
// "Edit desktop": one window over each screen in which the widgets of the desktop are added, moved, sized and dressed.
// Everything is kept at once; OnDesktop.qml shows the result.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../kit"
import "Places.js" as Places

Variants {
    id: root

    required property var engine
    property string chosen: "" // key
    property bool snap: true

    model: Quickshell.screens

    delegate: PanelWindow {
        id: win

        required property ShellScreen modelData
        readonly property var look: root.engine.look
        readonly property string name: win.modelData.name
        readonly property var keys: root.engine.desktopKeys.filter(k => {
            const on = root.engine.item(k)?.desktop?.screen;
            return on === win.name || (win.modelData === Quickshell.screens[0] && !Quickshell.screens.some(s => s.name === on));
        })
        readonly property string mine: win.keys.includes(root.chosen) ? root.chosen : ""
        property string open: ""
        property var guides: ({ x: -1, y: -1 })

        screen: win.modelData
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        anchors {
            left: true
            right: true
            top: true
            bottom: true
        }
        WlrLayershell.namespace: "muda-widget-arrange"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        function toggle(panel: string): void {
            win.open = win.open === panel ? "" : panel;
        }

        function others(key: string): var {
            return Array.from({ length: cards.count }, (_, i) => cards.itemAt(i)).filter(c => c && c.modelData !== key);
        }

        function put(id: string, size: string): void {
            const own = root.engine.measure(id, size);
            const at = Places.freePlace(win.others(""), own.width, own.height, win);
            root.engine.remember();
            root.chosen = root.engine.addToDesktop(id, size, win.name, at);
        }

        // The wallpaper again, so that no window is in the way
        Loader {
            id: ground

            anchors.fill: parent
            sourceComponent: root.engine.services?.wallpaper?.picture ?? null
            onLoaded: ground.item.screenName = win.name
        }

        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: ground.item?.ready ? 0.15 : 0.6
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                root.chosen = "";
                win.open = "";
            }
        }

        Item {
            id: keysHere

            focus: true
            Keys.onPressed: event => {
                const d = root.engine.item(win.mine)?.desktop;
                const step = event.modifiers & Qt.ShiftModifier ? 1 : 12;
                const by = ({ [Qt.Key_Left]: [-step, 0], [Qt.Key_Right]: [step, 0], [Qt.Key_Up]: [0, -step], [Qt.Key_Down]: [0, step] })[event.key];
                if (event.key === Qt.Key_Escape) {
                    if (win.open !== "")
                        win.open = "";
                    else
                        root.engine.arrange(false);
                } else if (event.key === Qt.Key_Z && event.modifiers & Qt.ControlModifier) {
                    root.engine.undo();
                } else if (d && event.key === Qt.Key_Delete) {
                    root.engine.remember();
                    root.engine.unpin(win.mine);
                } else if (d && by) {
                    root.engine.remember();
                    root.engine.place(win.mine, tools.holder.x + by[0], tools.holder.y + by[1]);
                } else {
                    return;
                }
                event.accepted = true;
            }
        }

        Repeater {
            id: cards

            model: ScriptModel {
                values: win.keys
            }

            delegate: Item {
                id: holder

                required property string modelData
                readonly property var spot: root.engine.item(holder.modelData)?.desktop ?? ({ x: 0, y: 0 })
                readonly property bool on: root.chosen === holder.modelData
                readonly property point rest: root.engine.spot(holder.spot, holder.width, holder.height, Qt.size(win.width, win.height))
                property var to: null
                property real grown: 0
                readonly property bool held: holder.to !== null

                x: (holder.to ?? holder.rest).x
                y: (holder.to ?? holder.rest).y
                width: card.shownWidth
                height: card.shownHeight
                z: holder.spot.order ?? 0

                Card {
                    id: card

                    engine: root.engine
                    key: holder.modelData
                    screen: win.name
                    onDesktop: true
                    live: true
                    dress: holder.spot.dress ?? "card"
                    wears: holder.spot.effect
                    zoom: holder.grown || (holder.spot.zoom ?? 1)
                }

                Rectangle {
                    // Around the widget, but never outside of the screen; the corner below too
                    anchors.fill: parent
                    anchors.leftMargin: -Math.max(0, Math.min(4, holder.x))
                    anchors.topMargin: -Math.max(0, Math.min(4, holder.y))
                    anchors.rightMargin: -Math.max(0, Math.min(4, win.width - holder.x - holder.width))
                    anchors.bottomMargin: -Math.max(0, Math.min(4, win.height - holder.y - holder.height))
                    radius: win.look.radius * card.zoom + 4
                    color: "transparent"
                    border.width: holder.on ? 2 : hand.containsMouse ? 1 : 0
                    border.color: holder.on ? win.look.accent : "#ffffff"
                }

                // Over the whole card: here nothing of the widget itself is pressed, except its settings
                MouseArea {
                    id: hand

                    property point from

                    anchors.fill: parent
                    enabled: card.page !== "settings"
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: holder.held ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: event => {
                        root.chosen = holder.modelData;
                        root.engine.raise(holder.modelData);
                        keysHere.forceActiveFocus();
                        hand.from = Qt.point(event.x, event.y);
                    }
                    onPositionChanged: event => {
                        if (!hand.pressed)
                            return;
                        const p = hand.mapToItem(holder.parent, event.x, event.y);
                        if (!holder.held && Math.hypot(event.x - hand.from.x, event.y - hand.from.y) < 6)
                            return;
                        const { x, y, guides } = Places.snap({ x: p.x - hand.from.x, y: p.y - hand.from.y, width: holder.width, height: holder.height }, root.snap ? win.others(holder.modelData) : null, win);
                        holder.to = { x, y };
                        win.guides = guides;
                    }
                    onReleased: drop()
                    onCanceled: drop()
                    onWheel: event => {
                        root.chosen = holder.modelData;
                        tools.grow(event.angleDelta.y > 0 ? 0.1 : -0.1);
                    }

                    function drop(): void {
                        win.guides = { x: -1, y: -1 };
                        if (!holder.held)
                            return;
                        root.engine.remember();
                        root.engine.place(holder.modelData, holder.x, holder.y);
                        holder.to = null;
                    }
                }

                // The corner that sizes it
                Rectangle {
                    visible: holder.on && card.page === ""
                    x: Math.min(parent.width - 8, win.width - holder.x - 16)
                    y: Math.min(parent.height - 8, win.height - holder.y - 16)
                    width: 16
                    height: 16
                    radius: 8
                    color: win.look.accent
                    border.width: 2
                    border.color: "#ffffff"

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        preventStealing: true
                        cursorShape: Qt.SizeFDiagCursor
                        onPressed: holder.grown = holder.spot.zoom ?? 1
                        onPositionChanged: event => {
                            if (!pressed)
                                return;
                            const p = mapToItem(holder, event.x, event.y);
                            holder.grown = root.engine.fit(card.context.info, Math.max(p.x / card.width, p.y / card.height) * (card.grid > 0 ? card.unit / card.grid : 1));
                        }
                        onReleased: {
                            root.engine.remember();
                            root.engine.wear(holder.modelData, { zoom: holder.grown });
                            holder.grown = 0;
                        }
                        onCanceled: holder.grown = 0
                    }
                }
            }
        }

        Rectangle {
            visible: win.guides.x >= 0
            x: win.guides.x
            width: 1
            height: parent.height
            color: win.look.accent
        }

        Rectangle {
            visible: win.guides.y >= 0
            y: win.guides.y
            width: parent.width
            height: 1
            color: win.look.accent
        }

        component Bar: Rectangle {
            default property alias content: row.data

            width: row.implicitWidth + 16
            height: 44
            radius: win.look.windows ? 8 : 22
            color: win.look.over
            border.width: 1
            border.color: win.look.line

            MouseArea {
                anchors.fill: parent
            }

            Row {
                id: row

                anchors.centerIn: parent
                spacing: 4
            }
        }

        component Split: Item {
            width: 9
            height: 28

            Rectangle {
                anchors.centerIn: parent
                width: 1
                height: 20
                color: win.look.line
            }
        }

        // What can be done with the chosen one
        Bar {
            id: tools

            readonly property var item: root.engine.item(win.mine)
            readonly property var info: root.engine.info(tools.item?.id ?? "")
            readonly property Item holder: {
                win.keys;
                for (let i = 0; i < cards.count; i++)
                    if (cards.itemAt(i)?.modelData === win.mine)
                        return cards.itemAt(i);
                return null;
            }
            readonly property var others: Quickshell.screens.filter(s => s.name !== win.name)

            function grow(by: real): void {
                const now = tools.item?.desktop?.zoom ?? 1;
                root.engine.remember();
                root.engine.wear(win.mine, { zoom: root.engine.fit(tools.info, now + (tools.info?.grid ? Math.sign(by) / tools.info.grid : by)) });
            }

            visible: win.mine !== "" && tools.holder !== null && !tools.holder.held && win.open !== "shelf"
            z: 5
            x: Math.max(8, Math.min((tools.holder?.x ?? 0) + (tools.holder?.width ?? 0) / 2 - width / 2, win.width - width - 8))
            y: (tools.holder?.y ?? 0) > 68 ? tools.holder.y - 56 : Math.min((tools.holder?.y ?? 0) + (tools.holder?.height ?? 0) + 14, win.height - 120)

            Repeater {
                model: (tools.info?.sizes ?? []).length > 1 ? tools.info.sizes : []

                delegate: Btn {
                    required property string modelData

                    text: ({ small: "S", medium: "M", large: "L" })[modelData]
                    hint: modelData
                    on: tools.item?.size === modelData
                    onClicked: {
                        root.engine.remember();
                        root.engine.resize(win.mine, modelData);
                    }
                }
            }

            Split {
                visible: (tools.info?.sizes ?? []).length > 1
            }

            Repeater {
                model: tools.info?.free ? [] : [["card", "Card"], ["glass", "Glass"], ["bare", "Clear"]]

                delegate: Btn {
                    required property var modelData

                    text: root.engine.tr(modelData[1])
                    on: (tools.item?.desktop?.dress ?? "card") === modelData[0]
                    onClicked: {
                        root.engine.remember();
                        root.engine.wear(win.mine, { dress: modelData[0] });
                    }
                }
            }

            Split {
                visible: !tools.info?.free
            }

            Btn {
                readonly property var kinds: [["", "No effect"], ["glow", "Glow"], ["screen", "Old screen"], ["shine", "Shine"], ["glitch", "Glitch"]]
                readonly property int at: Math.max(0, kinds.findIndex(k => k[0] === (tools.item?.desktop?.effect ?? tools.info?.effect ?? "")))

                icon: "auto_awesome"
                hint: root.engine.tr("Change the effect")
                text: root.engine.tr(kinds[at][1])
                onClicked: {
                    root.engine.remember();
                    root.engine.wear(win.mine, { effect: kinds[(at + 1) % kinds.length][0] });
                }
            }

            Split {}

            Btn {
                icon: "remove"
                hint: root.engine.tr("Smaller")
                onClicked: tools.grow(-0.1)
            }

            Txt {
                width: 40
                height: 28
                horizontalAlignment: Text.AlignHCenter
                text: `${Math.round((tools.item?.desktop?.zoom ?? 1) * 100)}%`
            }

            Btn {
                icon: "add"
                hint: root.engine.tr("Larger")
                onClicked: tools.grow(0.1)
            }

            Split {}

            Btn {
                icon: "anchor"
                hint: root.engine.tr("Fix to a side, a corner or the middle")
                on: win.open === "places" || Boolean(tools.item?.desktop?.fixed)
                onClicked: win.toggle("places")
            }

            Btn {
                visible: (tools.info?.settings ?? []).length > 0
                icon: "settings"
                hint: root.engine.tr("Customize widget")
                onClicked: {
                    const c = tools.holder.children[0];
                    c.page = c.page === "settings" ? "" : "settings";
                }
            }

            Btn {
                visible: tools.others.length > 0
                icon: "move_to_inbox"
                hint: root.engine.tr("To the next display")
                onClicked: {
                    const all = Quickshell.screens;
                    root.engine.remember();
                    root.engine.wear(win.mine, { screen: all[(all.indexOf(win.modelData) + 1) % all.length].name });
                }
            }

            Btn {
                icon: "delete"
                hint: root.engine.tr("Remove from desktop")
                onClicked: {
                    root.engine.remember();
                    root.engine.unpin(win.mine);
                }
            }
        }

        // Nine places to fix it to; the same one again, or dragging it, lets it go
        Rectangle {
            z: 6
            visible: win.open === "places" && tools.visible
            x: Math.max(8, Math.min(tools.x + (tools.width - width) / 2, win.width - width - 8))
            y: tools.y + 50 + height > win.height - 8 ? tools.y - height - 6 : tools.y + 50
            width: 132
            height: 96
            radius: win.look.windows ? 8 : 16
            color: win.look.over
            border.width: 1
            border.color: win.look.line

            MouseArea {
                anchors.fill: parent
            }
            Grid {
                anchors.centerIn: parent
                columns: 3
                spacing: 4

                Repeater {
                    model: 9

                    delegate: Rectangle {
                        id: spot

                        required property int index
                        readonly property int column: spot.index % 3
                        readonly property int row: Math.floor(spot.index / 3)
                        readonly property bool on: {
                            const f = tools.item?.desktop?.fixed;
                            return Boolean(f) && f[0] * 2 === spot.column && f[1] * 2 === spot.row;
                        }

                        width: 36
                        height: 24
                        radius: 4
                        color: spot.on || there.containsMouse ? win.look.accent : win.look.tile
                        Accessible.role: Accessible.Button
                        Accessible.name: root.engine.tr(["Top", "Middle", "Bottom"][spot.row]) + " " + root.engine.tr(["Left", "Center", "Right"][spot.column])

                        // A small picture of where it goes
                        Rectangle {
                            x: 4 + spot.column * 9
                            y: 4 + spot.row * 5
                            width: 10
                            height: 6
                            radius: 1
                            color: spot.on || there.containsMouse ? win.look.accentInk : win.look.sub
                        }
                        MouseArea {
                            id: there

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                root.engine.remember();
                                root.engine.wear(win.mine, { fixed: spot.on ? undefined : [spot.column / 2, spot.row / 2] });
                            }
                        }
                    }
                }
            }
        }

        Bar {
            z: 5
            visible: win.open === "layouts"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: main.bottom
            anchors.topMargin: 8

            Repeater {
                model: root.engine.layouts

                delegate: Btn {
                    required property var modelData

                    text: root.engine.tr(modelData.name)
                    onClicked: {
                        root.engine.remember();
                        root.engine.lay(modelData.name, win.modelData);
                    }
                }
            }

            Btn {
                text: root.engine.tr("Empty")
                onClicked: {
                    root.engine.remember();
                    root.engine.clearDesktop(win.name);
                }
            }
        }

        Bar {
            id: main

            z: 5
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 16

            Btn {
                text: root.engine.tr("Add widgets")
                icon: "add"
                flat: true
                onClicked: win.open = "shelf"
            }

            Btn {
                text: root.engine.tr("Layouts")
                icon: "dashboard"
                flat: !on
                on: win.open === "layouts"
                onClicked: win.toggle("layouts")
            }

            Btn {
                text: root.engine.tr("Wallpaper")
                icon: "crop"
                flat: true
                hint: root.engine.tr("Move the wallpaper")
                onClicked: {
                    root.engine.adjusting = true;
                    root.engine.arrange(false);
                }
            }

            // The next of the user's setups; this one is kept as it is
            Btn {
                readonly property var setups: root.engine.services?.setups ?? null

                visible: setups !== null
                icon: "style"
                flat: true
                text: setups?.find(setups.current)?.name ?? ""
                hint: (setups?.list.length ?? 0) > 1 ? root.engine.tr("To the next setup") : root.engine.tr("New setup from this one")
                onClicked: (setups.list.length > 1 ? setups.next() : setups.create(""))
            }

            Btn {
                text: root.engine.tr("Snap")
                on: root.snap
                onClicked: root.snap = !root.snap
            }

            Btn {
                text: root.engine.tr("Undo")
                flat: true
                enabled: root.engine.before.length > 0
                onClicked: root.engine.undo()
            }

            Btn {
                text: root.engine.tr("Done")
                main: true
                onClicked: root.engine.arrange(false)
            }
        }

        Loader {
            z: 6
            anchors.centerIn: parent
            width: Math.min(980, win.width - 32)
            height: Math.min(780, win.height - 120)
            active: win.open === "shelf"
            sourceComponent: Rectangle {
                radius: win.look.radius
                color: win.look.board
                border.width: 1
                border.color: win.look.line

                Shelf {
                    anchors.fill: parent
                    anchors.margins: 16
                    engine: root.engine
                    screen: win.name
                    put: (id, size) => win.put(id, size)
                    onDone: win.open = ""
                }
            }
        }
    }
}
