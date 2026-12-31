// SPDX-License-Identifier: GPL-3.0-or-later
// Right-click menu, drawn from a DesktopSkin. Fills the area the menu may use:
//
//   ContextMenu {
//       skin: ...; services: ...
//       anchors.fill: parent
//       rows: [{ id: "view", label: "View", icon: "view", submenu: [...] }, { sep: true }, ...]
//       buttons: [{ id: "cut", label: "Cut", icon: "cut" }]   // the row of picture buttons
//       onTriggered: id => ...                                // and then popdown()
//       onClosed: window.visible = false
//   }
//   menu.popup(x, y)      where the pointer is; popup(x, y, true) opens upwards, as at the taskbar
//
// Rows and icon names: MenuPane.qml and signs.js. Movement as WinUI's
// MenuPopupThemeTransition: opens from half its height in 250 ms, fades in and out in 83 ms.
pragma ComponentBehavior: Bound

import QtQuick

FocusScope {
    id: root

    property var rows: []
    property var buttons: []
    property bool classic: false
    required property DesktopSkin skin
    required property var services
    readonly property real pace: Math.max(0, Number(root.services?.system?.motionScale ?? 1))
    readonly property int menuIn: Math.round(root.skin.menuIn * root.pace)
    readonly property int fade: Math.round(root.skin.fade * (root.pace || 1))

    property bool open: false
    property real pointX: 0
    property real pointY: 0
    property bool preferUp: false
    property string openedId: ""
    property string wantedId: ""
    readonly property int openedRow: main.placeOf(root.openedId)
    property bool inSubmenu: false

    readonly property int gap: 4
    readonly property bool fitsBelow: root.pointY + main.height + root.gap <= root.height
    readonly property bool upwards: (root.preferUp || !root.fitsBelow) && root.pointY - main.height >= root.gap
    readonly property var submenuRows: root.openedRow >= 0 ? (main.entryAt(root.openedRow)?.submenu ?? []) : []

    signal triggered(id: string)
    // Clicked outside. The right button there usually opens another menu
    signal outside(x: real, y: real, button: int)
    signal closed()

    function popup(x: real, y: real, up = false): void {
        fadeOut.stop();
        root.pointX = x;
        root.pointY = y;
        root.preferUp = up;
        root.openedId = "";
        root.inSubmenu = false;
        main.mark(-1);
        main.keyboard = false;
        root.open = true;
        root.forceActiveFocus();
        appear.restart();
    }

    function popdown(): void {
        if (!root.open)
            return;
        root.open = false;
        submenuDelay.stop();
        appear.stop();
        fadeOut.restart();
    }

    function openSubmenu(index: int, byKey: bool): void {
        submenuDelay.stop();
        if (root.openedRow !== index) {
            root.openedId = main.idAt(index);
            sub.mark(-1);
            if (index >= 0)
                subAppear.restart();
        }
        root.inSubmenu = byKey && index >= 0;
        sub.keyboard = byKey;
        if (root.inSubmenu)
            root.step(sub, 1, -1);
    }

    function hasSubmenu(index: int): bool {
        return (main.entryAt(index)?.submenu ?? []).length > 0;
    }

    // Next usable row in a direction, around the end
    function step(pane: var, direction: int, from: int): void {
        for (let n = 1; n <= pane.count; n++) {
            const i = ((from + direction * n) % pane.count + pane.count) % pane.count;
            if (pane.enabledAt(i)) {
                pane.mark(i);
                pane.showRow(i);
                return;
            }
        }
    }

    function activate(pane: var, index: int, byKey: bool): void {
        if (index < 0 || !pane.enabledAt(index))
            return;
        if (pane === main && root.hasSubmenu(index))
            root.openSubmenu(index, byKey);
        else
            root.triggered(String(pane.entryAt(index).id ?? ""));
    }

    Keys.onPressed: event => {
        if (!root.open)
            return;
        const pane = root.inSubmenu ? sub : main;
        const onButtons = pane.current >= 0 && pane.current < pane.buttonCount;
        event.accepted = true;
        pane.keyboard = true;
        switch (event.key) {
        case Qt.Key_Escape:
            if (root.openedRow >= 0)
                root.openSubmenu(-1, false);
            else
                root.popdown();
            break;
        case Qt.Key_Down:
        case Qt.Key_Tab:
            root.step(pane, 1, onButtons ? pane.buttonCount - 1 : pane.current);
            break;
        case Qt.Key_Up:
        case Qt.Key_Backtab:
            root.step(pane, -1, onButtons ? 0 : (pane.current < 0 ? 0 : pane.current));
            break;
        case Qt.Key_Home:
            root.step(pane, 1, -1);
            break;
        case Qt.Key_End:
            root.step(pane, -1, 0);
            break;
        case Qt.Key_Right:
            if (onButtons)
                root.step(pane, 1, pane.current);
            else if (!root.inSubmenu && pane.current >= 0 && root.hasSubmenu(pane.current))
                root.openSubmenu(pane.current, true);
            break;
        case Qt.Key_Left:
            if (onButtons)
                root.step(pane, -1, pane.current);
            else if (root.inSubmenu)
                root.openSubmenu(-1, false);
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            root.activate(pane, pane.current, true);
            break;
        default: {
            // First letter: goes to the next such row, and runs it if it is the only one
            const letter = event.text.toLowerCase();
            if (letter === "")
                break;
            const hits = [];
            for (let i = 0; i < pane.count; i++)
                if (pane.enabledAt(i) && String(pane.entryAt(i).label ?? "").toLowerCase().startsWith(letter))
                    hits.push(i);
            if (hits.length === 1)
                root.activate(pane, hits[0], true);
            else if (hits.length > 1)
                pane.mark(hits.find(i => i > pane.current) ?? hits[0]);
        }
        }
    }

    Timer {
        id: submenuDelay

        interval: 400 // SPI_GETMENUSHOWDELAY of a fresh Windows
        onTriggered: root.openSubmenu(main.placeOf(root.wantedId), false)
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.open
        acceptedButtons: Qt.AllButtons
        onPressed: mouse => {
            root.popdown();
            root.outside(mouse.x, mouse.y, mouse.button);
        }
    }

    MenuPane {
        id: main

        visible: root.open || fadeOut.running
        opacity: 0
        rows: root.rows
        buttons: root.buttons
        classic: root.classic
        skin: root.skin
        upwards: root.upwards
        opened: root.openedRow
        maximumHeight: root.height - root.gap * 2
        enabled: root.open
        x: Math.round(root.pointX + width + root.gap <= root.width ? root.pointX : Math.max(root.gap, root.pointX - width))
        y: Math.round(root.upwards ? root.pointY - height : Math.max(root.gap, Math.min(root.pointY, root.height - height - root.gap)))

        onHovered: index => {
            main.keyboard = false;
            main.mark(index);
            root.inSubmenu = false;
            sub.mark(-1);
            const wanted = index >= 0 && root.hasSubmenu(index) ? index : -1;
            if (wanted === root.openedRow) {
                submenuDelay.stop();
            } else if (!submenuDelay.running || root.wantedId !== main.idAt(wanted)) {
                root.wantedId = main.idAt(wanted);
                submenuDelay.restart();
            }
        }
        onClicked: index => root.activate(main, index, false)
    }

    MenuPane {
        id: sub

        readonly property bool opensRight: main.x + main.width + width - 7 + root.gap <= root.width

        visible: root.openedRow >= 0 && main.visible
        rows: root.submenuRows
        classic: root.classic
        skin: root.skin
        opacity: main.opacity
        enabled: root.open
        maximumHeight: root.height - root.gap * 2
        x: Math.round(sub.opensRight ? main.x + main.width - 7 : Math.max(root.gap, main.x - width + 7))
        y: Math.round(Math.max(root.gap, Math.min(main.y + (root.openedRow >= 0 ? main.rowTop(root.openedRow) + (root.upwards ? 0 : main.stripHeight) : 0) + 3, root.height - height - root.gap)))

        onHovered: index => {
            submenuDelay.stop();
            root.inSubmenu = true;
            main.mark(root.openedRow);
            sub.keyboard = false;
            sub.mark(index);
        }
        onClicked: index => root.activate(sub, index, false)
    }

    ParallelAnimation {
        id: appear

        NumberAnimation {
            target: main
            property: "reveal"
            from: 0
            to: 1
            duration: root.menuIn
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.skin.enterCurve
        }
        NumberAnimation {
            target: main
            property: "opacity"
            from: 0
            to: 1
            duration: root.fade
        }
    }

    NumberAnimation {
        id: subAppear

        target: sub
        property: "reveal"
        from: 0
        to: 1
        duration: root.menuIn
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.skin.enterCurve
    }

    NumberAnimation {
        id: fadeOut

        target: main
        property: "opacity"
        to: 0
        duration: root.fade
        onFinished: root.closed()
    }
}
