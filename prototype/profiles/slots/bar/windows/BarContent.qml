// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/WaffleBarContent.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"
import "../menu.js" as Menu

Item {
    id: root

    required property var tokens
    required property var services
    required property var bus
    required property string screenName
    property string openSlot: ""

    property bool barAtBottom: true
    // { look, color, strength } from the options
    property var look: null
    readonly property string shape: root.options.get("shape")
    readonly property int gap: root.options.get("spacing")
    readonly property color ground: {
        const usual = Looks.colors.bg0;
        const c = Qt.color(root.look?.color ?? "#000000");
        const strength = root.look?.strength ?? 0;
        switch (root.look?.look) {
        case "clear":
            return "transparent";
        case "opaque":
            return Qt.rgba(c.r, c.g, c.b, 1);
        case "tint":
            return Qt.rgba(c.r, c.g, c.b, strength);
        case "blur":
            // The compositor blurs nothing behind what is fully clear (ignore_alpha in hypr/profiles/windows.lua)
            return Qt.rgba(c.r, c.g, c.b, Math.max(0.04, strength));
        case "acrylic": {
            // The colour of the style below, so it never gets as clear as plain blur
            const base = Looks.colors.bg0Base;
            return Qt.rgba(base.r + (c.r - base.r) * strength, base.g + (c.g - base.g) * strength, base.b + (c.b - base.b) * strength, 0.6 + 0.3 * strength);
        }
        }
        return usual;
    }

    // The ground of the bar, or of one island
    component Plate: Rectangle {
        height: root.height
        color: root.ground
        radius: root.shape === "full" ? 0 : Math.min(root.height / 2, root.options.get("radius"))
        border.width: root.shape !== "full" && root.options.get("line") ? 1 : 0
        border.color: Looks.colors.bg0Border

        Behavior on color {
            ColorAnimation {
                duration: 167
            }
        }
    }

    function place(list: string, part: string): int {
        return root.options.get(list).indexOf(part);
    }

    // The wheel over the bar. Volume and tray icons take theirs before
    function wheelStep(up: bool): void {
        const what = root.options.get("wheel");
        const wm = root.services.wm;
        if (what === "volume") {
            root.services.audio.setVolume(Math.max(0, Math.min(1, Number(root.services.audio.volume ?? 0) + (up ? 0.02 : -0.02))));
        } else if (what === "desktops") {
            const ids = wm.desktopsFor?.(root.screenName).map(d => d.id) ?? wm.workspaces;
            const next = ids[ids.indexOf(wm.activeWorkspaceFor(root.screenName)) + (up ? -1 : 1)];
            if (next !== undefined)
                wm.focusWorkspace(next, root.screenName);
        } else if (what === "windows") {
            const wins = root.options.windowsOn(root.screenName).sort((a, b) => String(a.address) < String(b.address) ? -1 : 1);
            const at = wins.findIndex(w => w.activated);
            if (wins.length > 0)
                wm.focusWindow(wins[(at + (up ? -1 : 1) + wins.length) % wins.length].address);
        }
    }

    WheelHandler {
        property real turned: 0

        enabled: root.options.get("wheel") !== "none"
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            turned += event.angleDelta.y;
            while (Math.abs(turned) >= 120) {
                root.wheelStep(turned > 0);
                turned -= Math.sign(turned) * 120;
            }
        }
    }

    Plate {
        visible: root.shape !== "islands"
        width: root.width
    }
    Plate {
        visible: root.shape === "islands" && leftRow.visible
        width: leftRow.width + 8
    }
    Plate {
        visible: root.shape === "islands"
        x: appsRow.x - 6
        width: appsRow.width + 12
    }
    Plate {
        visible: root.shape === "islands"
        x: rightRow.x - 6
        width: root.width - x
    }
    property bool mainBar: true
    // What the user chose; a style can leave a button out
    readonly property var options: root.services.taskbar
    readonly property bool preferLeftAlign: root.options.get("alignment") === "left" || Boolean(root.tokens?.leftAlignApps ?? false)
    readonly property bool showWidgets: root.mainBar && root.tokens?.showWidgets === true && root.options.get("widgets")
    readonly property bool showStart: root.options.get("start")
    readonly property bool showSearch: root.tokens?.showSearch !== false && root.options.get("search")
    readonly property bool showTaskView: root.tokens?.showTaskView !== false && root.options.get("taskView")
    // Win + T and Win + B: along the buttons with the arrows
    readonly property bool byKeys: keyRow !== null
    property var keyRow: null

    function takeKeys(row: var): void {
        if (root.keyRow === row)
            row.moveKey(1);
        else if (row.startKeys())
            root.keyRow = row;
        root.forceActiveFocus();
    }

    function leaveKeys(): void {
        root.keyRow?.endKeys();
        root.keyRow = null;
    }

    // The compositor gives the keys to the bar when the menu is not on the screen in time
    focus: true
    Keys.forwardTo: OpenPopup.current?.body ? [OpenPopup.current.body] : []
    Keys.onPressed: event => {
        if (OpenPopup.current && event.key === Qt.Key_Escape) {
            event.accepted = true;
            OpenPopup.current.close();
            return;
        }
        if (!root.keyRow)
            return;
        event.accepted = true;
        if (event.key === Qt.Key_Escape)
            root.leaveKeys();
        else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right)
            root.keyRow.moveKey(event.key === Qt.Key_Right ? 1 : -1);
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            const row = root.keyRow;
            const at = row.keyAt;
            root.leaveKeys();
            Qt.callLater(() => row.press(at));
        }
    }

    Connections {
        target: root.bus

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (!root.mainBar)
                return;
            if (topic.startsWith("taskbar.open "))
                tasks.press(Number(topic.slice(13)) - 1);
            else if (topic === "taskbar.focus")
                root.takeKeys(tasks);
            else if (topic === "taskbar.tray")
                root.takeKeys(tray);
        }
    }

    readonly property bool busy: tasks.busy || root.byKeys || Boolean(OpenPopup.current)

    function openBarMenu(x: real): void {
        menuPlace.x = x;
        barMenu.open();
    }

    // The bar itself, between the buttons
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: OpenPopup.current?.close()
        onClicked: event => {
            if (event.button === Qt.RightButton)
                root.openBarMenu(event.x);
            else
                root.bus.closeAll("");
        }
    }

    Item {
        id: menuPlace

        width: 1
        height: parent.height
    }

    BarMenu {
        id: barMenu

        anchorItem: menuPlace
        barAtBottom: root.barAtBottom
        // Windows 11 has these two only: Task Manager and Taskbar settings
        model: Menu.items("bar", root.services, root.screenName, {}).slice(0, 2)
    }

    // From the buttons themselves: the rows change with the alignment, which would ask itself
    readonly property real sideWidth: Math.max(root.showWidgets ? widgetsButton.implicitWidth : 0,
        (root.mainBar ? tray.implicitWidth + (systemButton.visible ? systemButton.implicitWidth : 0) : 0) + timeButton.implicitWidth + 12)
    readonly property real staticAppsWidth: (tasks.cell + root.gap) * ((root.showStart ? 1 : 0) + (root.showSearch ? 1 : 0) + (root.showTaskView ? 1 : 0))
    // Fall back to left alignment on narrow/portrait monitors so center apps never collide with system tray.
    readonly property bool effectiveLeftAlign: root.preferLeftAlign || (root.width > 0 && root.width < (root.sideWidth * 2 + root.staticAppsWidth + 96))
    readonly property real availableTasksWidth: Math.max(
        48,
        root.effectiveLeftAlign
            ? (root.width - rightRow.implicitWidth - root.staticAppsWidth - 20)
            : (root.width - root.sideWidth * 2 - root.staticAppsWidth - 24)
    )

    implicitHeight: Number(root.tokens?.thickness ?? 48)

    Rectangle {
        anchors {
            left: parent.left
            right: parent.right
            top: root.barAtBottom ? parent.top : undefined
            bottom: root.barAtBottom ? undefined : parent.bottom
        }
        visible: root.shape === "full" && root.options.get("line")
        color: Looks.colors.bg0Border
        implicitHeight: 1
    }

    // Left zone: Widgets button (when apps are centered)
    RowLayout {
        id: leftRow

        anchors {
            top: parent.top
            bottom: parent.bottom
            left: parent.left
        }
        spacing: 0
        visible: root.showWidgets && !root.effectiveLeftAlign

        WidgetsButton {
            id: widgetsButton

            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            leftAlignApps: false
            openSlot: root.openSlot
        }
    }

    // Center (or left-aligned) zone: Start, Search, Task View, Tasks
    GridLayout {
        id: appsRow

        anchors {
            top: parent.top
            bottom: parent.bottom
        }
        x: root.effectiveLeftAlign ? 10 : Math.round((root.width - appsRow.width) / 2)
        rows: 1
        rowSpacing: 0
        columnSpacing: root.gap

        StartButton {
            id: startButton

            Layout.row: 0
            Layout.column: root.place("leftOrder", "start") * 2
            visible: root.showStart
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            openSlot: root.openSlot
        }

        SearchButton {
            id: searchButton

            Layout.row: 0
            Layout.column: root.place("leftOrder", "search") * 2
            altAction: () => root.openBarMenu(searchButton.mapToItem(root, searchButton.width / 2, 0).x)
            visible: root.showSearch
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            openSlot: root.openSlot
        }

        TaskViewButton {
            id: taskViewButton

            Layout.row: 0
            Layout.column: root.place("leftOrder", "taskView") * 2
            altAction: () => root.openBarMenu(taskViewButton.mapToItem(root, taskViewButton.width / 2, 0).x)
            visible: root.showTaskView
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            openSlot: root.openSlot
        }

        Tasks {
            id: tasks

            Layout.row: 0
            Layout.column: root.place("leftOrder", "apps") * 2
            screenName: root.screenName
            mainBar: root.mainBar
            services: root.services
            barAtBottom: root.barAtBottom
            maxAvailableWidth: root.availableTasksWidth
            onAppClicked: root.bus.closeAll("")
        }
    }

    // Right zone: optional Widgets (left-aligned mode), Tray, System indicators, Clock/Notifications
    GridLayout {
        id: rightRow

        anchors {
            top: parent.top
            bottom: parent.bottom
            right: parent.right
        }
        rows: 1
        rowSpacing: 0
        columnSpacing: 0

        WidgetsButton {
            Layout.row: 0
            Layout.column: root.place("rightOrder", "widgets") * 2
            visible: root.showWidgets && root.effectiveLeftAlign && root.width >= 540
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            leftAlignApps: true
            openSlot: root.openSlot
        }

        // The other taskbars only have the clock, as in Windows
        Tray {
            id: tray

            Layout.row: 0
            Layout.column: root.place("rightOrder", "tray") * 2
            visible: root.mainBar
            services: root.services
            barAtBottom: root.barAtBottom
        }

        // While a program records the screen, ours or another: a click ends it
        BarIconButton {
            Layout.row: 0
            Layout.column: root.place("rightOrder", "tray") * 2 + 1
            visible: root.mainBar && (root.services.capture?.marks ?? []).length > 0
            iconName: "record-filled"
            iconMonochrome: true
            iconGenuine: true
            iconColor: Looks.colors.danger
            barAtBottom: root.barAtBottom
            tooltipText: `${root.services.i18n.tr("Stop recording")}: ${root.services.capture?.marksText ?? ""}`
            onClicked: root.services.capture.stopMark()
        }

        ClipboardButton {
            Layout.row: 0
            Layout.column: root.place("rightOrder", "clipboard") * 2
            visible: root.mainBar && root.options.get("clipboard") && root.services.clipboard.available
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            openSlot: root.openSlot
        }

        AwakeButton {
            visible: root.mainBar && Boolean(root.services.power?.awake)
            services: root.services
            barAtBottom: root.barAtBottom
        }

        FocusButton {
            visible: root.mainBar && Boolean(root.services.notifications.focusText)
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
        }

        LayoutButton {
            visible: root.mainBar && root.services.layouts.list.length > 1
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            openSlot: root.openSlot
        }

        SystemButton {
            id: systemButton

            Layout.row: 0
            Layout.column: root.place("rightOrder", "system") * 2
            visible: root.mainBar && root.options.get("system")
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            openSlot: root.openSlot
        }

        TimeButton {
            id: timeButton

            Layout.row: 0
            Layout.column: root.place("rightOrder", "clock") * 2
            services: root.services
            bus: root.bus
            screenName: root.screenName
            barAtBottom: root.barAtBottom
            openSlot: root.openSlot
        }

        ShowDesktopButton {
            Layout.row: 0
            Layout.column: 19
            Layout.fillHeight: true
            enabled: root.options.get("corner")
            services: root.services
            barAtBottom: root.barAtBottom
        }
    }
}
