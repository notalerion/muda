// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml (GPL-3.0), the column of sections
pragma ComponentBehavior: Bound

import QtQuick
import ".."

Item {
    id: root

    property var nState: null
    property var pages: []
    property var kit: null

    readonly property int currentIdx: root.nState ? Number(root.nState.currentPageIdx ?? 0) : 0
    readonly property var entries: {
        const table = root.kit?.table ?? null;
        const own = table?.navPages() ?? [];
        const kinds = ["appearance", "connectivity", "system", "shell", "about"];
        const list = [];
        (root.pages ?? []).forEach((p, i) => {
            if (!p || p.underConstruction)
                return;
            const icon = String(p.icon ?? "");
            list.push(own.find(o => o.replaces !== "" && o.replaces === icon) ?? {
                origIndex: i,
                label: String(p.label ?? ""),
                word: String(table?.shellWords?.[icon] ?? p.label ?? ""),
                icon,
                category: String(p.category ?? ""),
                description: `${p.description ?? ""} ${p.words ?? ""}`
            });
        });
        for (const o of own) {
            if (!list.includes(o))
                list.push(o);
        }
        return list.map((page, at) => ({ page, at }))
            .sort((a, b) => kinds.indexOf(a.page.category) - kinds.indexOf(b.page.category) || a.at - b.at)
            .map(e => e.page);
    }
    readonly property int at: root.entries.findIndex(p => p.origIndex === root.currentIdx)

    signal picked(index: int)

    function step(by: int): void {
        const n = root.entries.length;
        if (n > 0)
            root.picked(root.entries[(Math.max(0, root.at) + by + n) % n].origIndex);
    }

    ListView {
        id: list

        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: Math.min(root.entries.length * 57 + 41, parent.height)
        spacing: 15
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        activeFocusOnTab: false
        cacheBuffer: 10000
        model: root.entries
        currentIndex: root.at
        highlightFollowsCurrentItem: true
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: height / 2 - 49
        preferredHighlightEnd: height / 2 + 49
        highlightMoveDuration: Motion.glide
        highlight: Item {}
        onModelChanged: Qt.callLater(list.showCurrent)
        onHeightChanged: Qt.callLater(list.showCurrent)

        function showCurrent(): void {
            if (list.currentIndex >= 0)
                list.positionViewAtIndex(list.currentIndex, ListView.Center);
        }

        delegate: Item {
            id: word

            required property var modelData
            required property int index
            readonly property bool on: ListView.isCurrentItem
            readonly property real room: list.width - (word.on ? 52 : 0)
            readonly property real big: Math.min(1, word.room / Math.max(1, name.implicitWidth))
            readonly property real small: Math.min(46 / 112, word.room / Math.max(1, name.implicitWidth))

            width: list.width
            height: word.on ? Math.max(42, 98 * word.big) : 42

            Behavior on height {
                NumberAnimation {
                    duration: Motion.glide
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Motion.enter
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: word.on
                width: 26
                height: 26
                radius: 13
                color: root.kit?.accent ?? "#d71921"
            }

            GlyphNum {
                id: name

                x: word.on ? 52 : 0
                anchors.verticalCenter: parent.verticalCenter
                px: 112
                text: word.modelData.word ?? ""
                font.capitalization: Font.AllUppercase
                transformOrigin: Item.Left
                scale: word.on ? word.big : word.small
                color: (word.on || hover.hovered ? root.kit?.fg : root.kit?.subfg) ?? "#8c8c8c"

                Behavior on scale {
                    NumberAnimation {
                        duration: Motion.glide
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Motion.enter
                    }
                }
                Behavior on color {
                    ColorAnimation {
                        duration: Motion.fade
                    }
                }
            }

            HoverHandler {
                id: hover

                cursorShape: Qt.PointingHandCursor
            }
            TapHandler {
                onTapped: root.picked(word.modelData.origIndex)
            }
        }
    }

    component Fade: Rectangle {
        property bool upper: false
        readonly property color ground: root.kit?.bg ?? "#000000"

        anchors.left: list.left
        anchors.right: list.right
        height: 90
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Qt.alpha(ground, upper ? 1 : 0)
            }
            GradientStop {
                position: 1
                color: Qt.alpha(ground, upper ? 0 : 1)
            }
        }
    }

    Fade {
        upper: true
        anchors.top: list.top
        visible: !list.atYBeginning
    }
    Fade {
        anchors.bottom: list.bottom
        visible: !list.atYEnd
    }
}
