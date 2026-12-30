// SPDX-License-Identifier: GPL-3.0-or-later
// The board: the widgets in columns, taken by an empty place of theirs and dropped elsewhere. No window and no ground: those are of the style.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../kit"

Item {
    id: root

    required property var engine
    property bool live: false
    property string screen: ""
    property int most: 2 // columns there is room for
    property real room: 1000 // height there is room for
    readonly property var look: root.engine.look
    readonly property int columns: Math.max(1, Math.min(root.most, root.engine.boardKeys.length))
    property string taken: ""
    property bool adding: false
    property string menuOf: "" // room for a menu under the last card

    // { key: { x, y } } and the height of all: each goes to the shortest column
    readonly property var plan: {
        const tops = Array(root.columns).fill(0);
        const at = {};
        for (const key of root.engine.boardKeys) {
            const column = tops.indexOf(Math.min(...tops));
            at[key] = Qt.point(column * (root.look.cardWidth + root.look.gap), tops[column]);
            tops[column] += root.look.heightOf(root.engine.item(key)?.size) + root.look.gap;
        }
        return { at, height: Math.max(0, Math.max(...tops) - root.look.gap) };
    }

    readonly property int cardsWidth: root.columns * root.look.cardWidth + (root.columns - 1) * root.look.gap
    implicitWidth: root.cardsWidth
    implicitHeight: Math.min(root.room, head.height + 12 + root.plan.height)

    property bool counted: false

    function count(on: bool): void {
        if (on === root.counted)
            return;
        root.counted = on;
        root.engine.boards += on ? 1 : -1;
    }

    onLiveChanged: {
        root.count(root.live);
        if (!root.live)
            root.adding = false;
    }
    Component.onCompleted: root.count(root.live)
    Component.onDestruction: root.count(false)

    Item {
        id: head

        width: parent.width
        height: 44

        Column {
            width: parent.width - buttons.width - 8

            Txt {
                width: parent.width
                sub: true
                font.capitalization: root.look.capitals ? Font.AllUppercase : Font.MixedCase
                text: {
                    const locale = Qt.locale(root.engine.services?.i18n?.locale || "en_US");
                    const now = root.engine.services?.clock?.date?.getTime() > 0 ? root.engine.services.clock.date : new Date();
                    return locale.toString(now, locale.name === "en_US" ? "dddd, MMMM d" : "dddd, d MMMM");
                }
            }

            Num {
                width: parent.width
                elide: Text.ElideRight
                px: 22
                text: {
                    const time = String(root.engine.services?.clock?.timeText ?? "");
                    if (root.look.nothing && time !== "")
                        return time;
                    const h = root.live ? new Date().getHours() : 0;
                    const hello = h >= 5 && h < 12 ? root.engine.tr("Good morning") : h >= 12 && h < 18 ? root.engine.tr("Good afternoon") : root.engine.tr("Good evening");
                    const first = String(root.engine.services?.system?.displayName ?? "").trim().split(/\s+/)[0];
                    return first ? `${hello}, ${first}` : hello;
                }
            }
        }

        Row {
            id: buttons

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            Btn {
                icon: "dashboard_customize"
                hint: root.engine.tr("Edit desktop")
                onClicked: root.engine.arrange(true)
            }

            Btn {
                text: root.engine.tr("Add widgets")
                icon: "add"
                flat: true
                onClicked: root.adding = true
            }
        }
    }

    Flickable {
        id: area

        anchors.fill: parent
        anchors.topMargin: head.height + 12
        contentHeight: root.plan.height + (root.menuOf !== "" ? 100 : 0)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: root.taken === ""

        Repeater {
            model: ScriptModel {
                values: root.engine.boardKeys
            }

            delegate: Card {
                id: card

                required property string modelData
                readonly property point spot: root.plan.at[card.modelData] ?? Qt.point(0, 0)
                readonly property bool held: root.taken === card.modelData
                property point from

                engine: root.engine
                key: card.modelData
                screen: root.screen
                // Only what can be seen works
                live: root.live && !root.engine.locked && !root.adding && card.y + card.height > area.contentY && card.y < area.contentY + area.height
                z: card.held ? 3 : card.page === "menu" ? 2 : 1
                scale: card.held ? 1.03 : 1
                x: card.held ? card.x : card.spot.x
                y: card.held ? card.y : card.spot.y

                onPageChanged: root.menuOf = card.page === "menu" ? card.modelData : ""

                Behavior on x {
                    enabled: !card.held && root.live
                    NumberAnimation {
                        duration: root.look.moving
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on y {
                    enabled: !card.held && root.live
                    NumberAnimation {
                        duration: root.look.moving
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: root.look.moving
                    }
                }

                Connections {
                    target: card.grip

                    function onPressed(event: var): void {
                        card.from = Qt.point(event.x, event.y);
                    }

                    function onPositionChanged(event: var): void {
                        if (!card.grip.pressed || !(event.buttons & Qt.LeftButton))
                            return;
                        const dx = event.x - card.from.x, dy = event.y - card.from.y;
                        if (!card.held) {
                            if (Math.hypot(dx, dy) < 8)
                                return;
                            card.page = "";
                            card.grip.preventStealing = true;
                            root.taken = card.modelData;
                        }
                        card.x += dx;
                        card.y += dy;
                        const mx = card.x + card.width / 2, my = card.y + Math.min(card.height, root.look.unit) / 2;
                        const over = root.engine.boardKeys.find(k => {
                            const p = root.plan.at[k];
                            return k !== card.modelData && mx > p.x && mx < p.x + root.look.cardWidth && my > p.y && my < p.y + root.look.heightOf(root.engine.item(k)?.size);
                        });
                        if (over && !settle.running) {
                            settle.start();
                            root.engine.move(card.modelData, over);
                        }
                    }

                    function onReleased(): void {
                        root.drop(card);
                    }

                    function onCanceled(): void {
                        root.drop(card);
                    }
                }
            }
        }
    }

    function drop(card: var): void {
        if (root.taken !== card.modelData)
            return;
        root.taken = "";
        card.grip.preventStealing = false;
        card.x = Qt.binding(() => card.spot.x);
        card.y = Qt.binding(() => card.spot.y);
    }

    // The others have moved before the next place is looked for
    Timer {
        id: settle

        interval: 250
    }

    Empty {
        anchors.topMargin: head.height
        visible: root.engine.loaded && root.engine.boardKeys.length === 0 && !root.adding
        icon: "widgets"
        text: root.engine.tr("Your board is empty")
        button: root.engine.tr("Add widgets")
        onClicked: root.adding = true
    }

    Loader {
        anchors.fill: parent
        active: root.adding
        sourceComponent: Gallery {
            engine: root.engine
            screen: root.screen
            onDone: root.adding = false
        }
    }
}
