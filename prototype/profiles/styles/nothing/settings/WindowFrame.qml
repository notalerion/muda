// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml, components/Stage.qml (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import ".."

Rectangle {
    id: root

    property var nState: null
    property var pages: []
    property var kit: null
    property var tokens: ({})
    property var strings: ({})
    property string userName: ""
    property string userAvatar: ""
    property string appIcon: ""
    property var pageContent: null

    readonly property alias contentHost: contentSlot
    readonly property alias searching: search.visible
    readonly property bool deep: (root.nState?.subPageIdxStack?.length ?? 0) > 0
    readonly property int above: root.kit?.table?.page(root.nState?.currentPageIdx ?? -1)?.parent ?? 0

    signal closeRequested
    signal popOutRequested

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function go(idx: int): void {
        root.forceActiveFocus();
        if (root.nState.currentPageIdx === idx)
            root.nState.show(idx, []);
        else
            root.nState.currentPageIdx = idx;
    }

    function back(): void {
        if (root.deep)
            root.nState.closeSubPage();
        else if (root.above)
            root.nState.currentPageIdx = root.above;
        else
            root.closeRequested();
    }

    color: root.kit.bg
    activeFocusOnTab: true
    Component.onCompleted: forceActiveFocus()

    Window.onActiveFocusItemChanged: {
        const item = Window.activeFocusItem;
        for (let up = root.parent; up; up = up.parent) {
            if (up === item) {
                Qt.callLater(root.forceActiveFocus);
                return;
            }
        }
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Up)
            names.step(-1);
        else if (event.key === Qt.Key_Down)
            names.step(1);
        else if (event.key === Qt.Key_Right && root.activeFocus && Window.activeFocusItem === root)
            root.nextItemInFocusChain(true)?.forceActiveFocus(Qt.TabFocusReason);
        else if (event.key === Qt.Key_Escape)
            root.back();
        else if (event.key === Qt.Key_F && event.modifiers === Qt.ControlModifier)
            search.open("");
        else if (!(event.modifiers & (Qt.ControlModifier | Qt.MetaModifier | Qt.AltModifier)) && /[^\s\x00-\x1f\x7f-\x9f]/.test(event.text))
            search.open(event.text);
        else
            return;
        event.accepted = true;
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.forceActiveFocus()
    }

    Item {
        id: stage

        readonly property real smallestReadable: 0.9
        readonly property real s: Math.max(stage.smallestReadable, Math.min(root.width / 1920, root.height / 1080))
        readonly property real start: Math.max(48, Math.min(150, width * 150 / 1920))
        readonly property real middle: Math.min(800, width * 800 / 1920)

        width: root.width / stage.s
        height: root.height / stage.s
        scale: stage.s
        transformOrigin: Item.TopLeft

        NavPane {
            id: names

            x: stage.start
            y: 60
            width: stage.middle - stage.start - 48
            height: stage.height - 60 - 130
            kit: root.kit
            nState: root.nState
            pages: root.pages
            onPicked: idx => root.go(idx)
        }

        Item {
            id: contentSlot

            readonly property var page: root.pageContent?.currentItem?.currentItem ?? root.pageContent?.currentItem ?? null
            readonly property real needed: 60 + Number(contentSlot.page?.flickable?.contentHeight ?? 0)
            readonly property real lowest: stage.height - 130

            x: stage.middle
            y: Math.max(60, Math.round((stage.height - contentSlot.needed) / 2))
            width: Math.min(1000, stage.width - stage.middle - 60)
            height: contentSlot.lowest - contentSlot.y
        }

        Row {
            x: stage.start
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 70
            spacing: 34

            Hint {
                text: "↑↓ " + root.tr("section")
            }
            Hint {
                text: root.tr("tab") + " · ←→ " + root.tr("change")
            }
            Hint {
                text: root.tr("type to search")
                press: () => search.open("")
            }
            Hint {
                visible: root.nState !== null && !root.nState.isWindow
                text: root.tr("own window")
                press: () => root.popOutRequested()
            }
            Hint {
                text: "esc " + (root.deep || root.above ? root.tr("back") : root.tr("close"))
                press: () => root.back()
            }
        }

        Search {
            id: search

            anchors.fill: parent
            z: 10
            kit: root.kit
            strings: root.strings
            entries: names.entries
            onPicked: idx => root.go(idx)
            onDismissed: root.forceActiveFocus()
        }
    }

    component Hint: GlyphLabel {
        id: hint

        property var press: null

        color: hint.press && over.hovered ? root.kit.fg : root.kit.subfg

        HoverHandler {
            id: over

            enabled: hint.press !== null
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            enabled: hint.press !== null
            onTapped: hint.press()
        }
    }
}
