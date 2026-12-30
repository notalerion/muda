// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph notifications & calendar drawer + top island popups:
// visual design adapted from glyph-rice cal/Cal.qml, quick/Quick.qml, and glyph/Glyph.qml (GPL-3.0),
// rewritten for muda tokens, services.notifications, services.clock, responsive geometry, and zero idle wakeups.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    property int monthOffset: 0

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0

    readonly property string screenNameKey: root.screen ? root.screen.name : ""
    readonly property bool isFocusedScreen: {
        if (root.services?.displays)
            return root.services.displays.shows(root.screenNameKey);
        const fm = String(root.services?.wm?.focusedMonitor ?? "");
        return fm === "" || fm === root.screenNameKey;
    }

    readonly property bool dndEnabled: Boolean(root.services?.notifications?.dnd)
    readonly property bool sessionLocked: Boolean(root.services?.session?.locked)

    readonly property date nowDate: root.services?.clock?.date ?? new Date()
    readonly property int todayYear: root.nowDate.getFullYear()
    readonly property int todayMonth: root.nowDate.getMonth()
    readonly property int todayDay: root.nowDate.getDate()
    readonly property date viewMonthDate: new Date(root.todayYear, root.todayMonth + root.monthOffset, 1)
    // Monday-first leading offset (0 = Monday .. 6 = Sunday)
    readonly property int leadingDays: (root.viewMonthDate.getDay() + 6) % 7

    readonly property string localeName: String(root.services?.i18n?.locale || "en_US")
    readonly property string monthShortText: Qt.locale(root.localeName)
        .standaloneMonthName(root.viewMonthDate.getMonth(), Locale.ShortFormat)
        .toUpperCase()
    readonly property string yearText: String(root.viewMonthDate.getFullYear())
    readonly property string monthNumText: String(root.viewMonthDate.getMonth() + 1).padStart(2, "0")

    readonly property var weekdayHeaders: {
        const loc = Qt.locale(root.localeName);
        const out = [];
        // Qt standaloneDayName: 1 = Monday .. 7 = Sunday
        for (let d = 1; d <= 7; d++) {
            const raw = String(loc.standaloneDayName(d, Locale.NarrowFormat) || "");
            out.push(raw !== "" ? raw.toUpperCase() : ["M", "T", "W", "T", "F", "S", "S"][d - 1]);
        }
        return out;
    }

    readonly property var historyEntries: root.open ? root.normalizeNotifications(root.services?.notifications?.list, 50) : []
    readonly property var popupEntries: root.normalizeNotifications(root.services?.notifications?.popups, 4)

    readonly property bool popupsVisible: root.committed
        && !root.open
        && !root.sessionLocked
        && !root.dndEnabled
        && root.isFocusedScreen
        && root.popupEntries.length > 0

    readonly property bool hasCriticalPopup: {
        for (let i = 0; i < root.popupEntries.length; i++) {
            if (root.popupEntries[i].critical)
                return true;
        }
        return false;
    }

    readonly property int cardTargetWidth: Math.max(320, Number(root.tokens?.width ?? 440))
    readonly property int cardCornerRadius: Math.max(16, Number(root.tokens?.radius ?? 32))
    readonly property int topBarClearance: Math.max(34, Number(root.tokens?.offset ?? 38))
    readonly property int drawerWidth: Math.max(296, Math.min(root.cardTargetWidth, Math.max(296, root.width - 28)))
    readonly property int maxDrawerHeight: Math.max(280, root.height - root.topBarClearance - 20)
    readonly property bool compactHeight: root.maxDrawerHeight < 540

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function closeDrawer(): void {
        root.bus.close("notifications", root.screenNameKey);
    }

    function stripNotificationMarkup(raw: string): string {
        const s = String(raw ?? "");
        if (s === "")
            return "";
        const noTags = s.replace(/<br\s*\/?>/gi, "\n").replace(/<\/?[a-zA-Z][^>]*>/g, "");
        return noTags.replace(/&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+);/g, (full, ent) => {
            const low = String(ent).toLowerCase();
            if (low === "amp")
                return "&";
            if (low === "lt")
                return "<";
            if (low === "gt")
                return ">";
            if (low === "quot")
                return "\"";
            if (low === "apos")
                return "'";
            if (low === "nbsp")
                return " ";
            if (low.startsWith("#x")) {
                const cp = parseInt(low.slice(2), 16);
                return Number.isFinite(cp) && cp > 0 && cp <= 0x10ffff ? String.fromCodePoint(cp) : full;
            }
            if (low.startsWith("#")) {
                const cp = parseInt(low.slice(1), 10);
                return Number.isFinite(cp) && cp > 0 && cp <= 0x10ffff ? String.fromCodePoint(cp) : full;
            }
            return full;
        }).trim();
    }

    function normalizeNotifications(rawList: var, limit: int): var {
        const out = [];
        if (!rawList || typeof rawList.length !== "number")
            return out;
        for (let i = 0; i < rawList.length && out.length < limit; i++) {
            const n = rawList[i];
            if (!n)
                continue;
            const nid = n.id !== undefined ? n.id : (n.notificationId !== undefined ? n.notificationId : i);
            const appName = String(n.appName ?? "").trim();
            const summary = String(n.summary ?? "").trim();
            const body = root.stripNotificationMarkup(String(n.body ?? ""));
            const urgencyNum = Number(n.urgency ?? 1);
            const timeLabel = String(n.timeStr ?? "").trim();
            const rawActions = n.actions;
            const actions = [];
            let hasDefaultAction = false;
            if (rawActions && typeof rawActions.length === "number") {
                for (let a = 0; a < rawActions.length; a++) {
                    const act = rawActions[a];
                    if (!act)
                        continue;
                    const actId = String(act.id ?? act.identifier ?? "");
                    if (actId === "")
                        continue;
                    if (actId === "default") {
                        hasDefaultAction = true;
                        continue;
                    }
                    if (actions.length < 3) {
                        const actText = String(act.text ?? act.label ?? actId).trim();
                        actions.push({ id: actId, label: actText !== "" ? actText : actId });
                    }
                }
            }
            out.push({
                id: String(nid),
                appName: appName !== "" ? appName : root.tr("app"),
                appIcon: String(n.appIcon ?? ""),
                summary: summary !== "" ? summary : (appName !== "" ? appName : root.tr("Notification")),
                body: body,
                timeLabel: timeLabel !== "" ? timeLabel : root.tr("now"),
                critical: urgencyNum === 2 || String(n.urgency ?? "").toLowerCase() === "critical",
                hasDefaultAction: hasDefaultAction,
                actions: actions
            });
        }
        return out;
    }

    function activateNotification(entry: var, isPopup: bool): void {
        if (!entry)
            return;
        const notifSvc = root.services?.notifications;
        if (!notifSvc)
            return;
        if (entry.hasDefaultAction && typeof notifSvc.invokeAction === "function")
            notifSvc.invokeAction(entry.id, "default");
        if (isPopup && typeof notifSvc.dismissPopup === "function")
            notifSvc.dismissPopup(entry.id);
        else if (typeof notifSvc.dismiss === "function")
            notifSvc.dismiss(entry.id);
    }

    visible: root.committed && (root.open || root.popupsVisible)
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-notifications-nothing"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: (root.committed && root.open)
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    mask: Region {
        item: root.open ? drawerLoader.item : islandLoader.item
    }

    Component.onCompleted: {
        if (root.bus && typeof root.bus.isOpen === "function")
            root.open = Boolean(root.bus.isOpen("notifications", root.screenNameKey));
    }

    onOpenChanged: {
        if (root.open)
            root.monthOffset = 0;
    }

    GlyphPalette {
        id: pal

        tokens: root.tokens
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "notifications" && (screenName === "" || screenName === root.screenNameKey))
                root.open = isOpen;
        }
    }

    // 1. Drawer mode: centered below top bar clock (Glyph 7x6 Month Calendar + Notification Center)
    Loader {
        id: drawerLoader

        anchors.fill: parent
        active: root.open

        sourceComponent: FocusScope {
            id: drawerStage

            anchors.fill: parent
            focus: root.open

            GlyphFonts {
                id: fonts
            }

            Component.onCompleted: {
                if (root.open)
                    drawerStage.forceActiveFocus();
            }

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                root.closeDrawer();
            } else if (event.key === Qt.Key_Left) {
                root.monthOffset -= 1;
            } else if (event.key === Qt.Key_Right) {
                root.monthOffset += 1;
            } else if (event.key === Qt.Key_Home || event.key === Qt.Key_0) {
                root.monthOffset = 0;
            } else {
                return;
            }
            event.accepted = true;
        }

        // Light backdrop scrim; clicking outside dismisses drawer
        Rectangle {
            anchors.fill: parent
            color: pal.fade(pal.bg, pal.light ? 0.28 : 0.42)

            MouseArea {
                anchors.fill: parent
                onClicked: root.closeDrawer()
            }
        }

        Rectangle {
            id: drawerCard

            readonly property int pad: root.compactHeight ? 18 : 24
            readonly property int innerW: width - pad * 2
            readonly property int chromeH: pad * 2
                + calHeader.height + 12
                + (weekdayGrid.implicitHeight + 2 + dayGrid.implicitHeight) + 12
                + 1 + 12
                + notifHeader.height + 12
            readonly property int availListH: Math.max(46, root.maxDrawerHeight - chromeH)
            readonly property int desiredListH: root.historyEntries.length === 0
                ? 46
                : Math.min(availListH, Math.max(76, notifList.contentHeight))

            x: Math.max(14, Math.round((root.width - width) / 2))
            y: root.topBarClearance
            width: root.drawerWidth
            height: Math.min(root.maxDrawerHeight, chromeH + desiredListH)
            radius: root.cardCornerRadius
            color: pal.s1
            border {
                width: 1
                color: pal.s3
            }

            MouseArea {
                anchors.fill: parent
            }

            Column {
                id: cardColumn

                x: drawerCard.pad
                y: drawerCard.pad
                width: drawerCard.innerW
                spacing: 12

                // Month header (click month to jump back to current month; < / > buttons step month)
                Item {
                    id: calHeader

                    width: parent.width
                    height: root.compactHeight ? 36 : 42

                    Row {
                        anchors {
                            left: parent.left
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 12

                        GlyphNum {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.monthShortText
                            px: root.compactHeight ? 32 : 40
                            color: pal.fg
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            GlyphLabel {
                                text: root.yearText
                                px: 11
                                color: pal.fg
                            }

                            GlyphLabel {
                                text: root.monthNumText
                                px: 10
                                color: pal.grey
                            }
                        }
                    }

                    MouseArea {
                        anchors {
                            left: parent.left
                            top: parent.top
                            bottom: parent.bottom
                            right: monthNavRow.left
                            rightMargin: 12
                        }
                        cursorShape: root.monthOffset !== 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.monthOffset = 0
                    }

                    Row {
                        id: monthNavRow

                        anchors {
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 8

                        Rectangle {
                            width: 34
                            height: 34
                            radius: 17
                            color: prevHover.containsMouse ? pal.s3 : pal.s2

                            GlyphLabel {
                                anchors.centerIn: parent
                                text: "‹"
                                px: 15
                                color: pal.fg
                            }

                            MouseArea {
                                id: prevHover

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.monthOffset -= 1
                            }
                        }

                        Rectangle {
                            width: 34
                            height: 34
                            radius: 17
                            color: nextHover.containsMouse ? pal.s3 : pal.s2

                            GlyphLabel {
                                anchors.centerIn: parent
                                text: "›"
                                px: 15
                                color: pal.fg
                            }

                            MouseArea {
                                id: nextHover

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.monthOffset += 1
                            }
                        }
                    }
                }

                // Weekday labels (Monday-first 7 columns)
                Column {
                    width: parent.width
                    spacing: 2

                    Grid {
                        id: weekdayGrid

                        width: parent.width
                        columns: 7

                        Repeater {
                            model: root.weekdayHeaders

                            Text {
                                required property string modelData

                                width: Math.floor(weekdayGrid.width / 7)
                                height: 22
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                textFormat: Text.PlainText
                                text: modelData
                                font {
                                    family: fonts.mono
                                    pixelSize: 11
                                }
                                color: pal.grey
                            }
                        }
                    }

                    // 7 x 6 month day cells; today gets an inverted white circle
                    Grid {
                        id: dayGrid

                        readonly property int cellW: Math.floor(width / 7)
                        readonly property int cellH: root.compactHeight ? 30 : 36
                        readonly property int badgeD: Math.min(cellW - 4, cellH - 4)

                        width: parent.width
                        columns: 7

                        Repeater {
                            model: 42

                            Item {
                                id: dayCell

                                required property int index

                                readonly property date cellDate: new Date(
                                    root.viewMonthDate.getFullYear(),
                                    root.viewMonthDate.getMonth(),
                                    dayCell.index - root.leadingDays + 1
                                )
                                readonly property bool inCurrentMonth: dayCell.cellDate.getMonth() === root.viewMonthDate.getMonth()
                                readonly property bool isToday: dayCell.cellDate.getFullYear() === root.todayYear
                                    && dayCell.cellDate.getMonth() === root.todayMonth
                                    && dayCell.cellDate.getDate() === root.todayDay
                                readonly property bool isWeekend: (dayCell.index % 7) >= 5

                                width: dayGrid.cellW
                                height: dayGrid.cellH

                                Rectangle {
                                    visible: dayCell.isToday
                                    anchors.centerIn: parent
                                    width: dayGrid.badgeD
                                    height: dayGrid.badgeD
                                    radius: dayGrid.badgeD / 2
                                    color: pal.fg
                                }

                                Text {
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: String(dayCell.cellDate.getDate())
                                    font {
                                        family: fonts.mono
                                        pixelSize: root.compactHeight ? 12 : 13
                                    }
                                    color: dayCell.isToday
                                        ? pal.ink
                                        : (!dayCell.inCurrentMonth
                                            ? pal.mute
                                            : (dayCell.isWeekend ? pal.grey : pal.fg))
                                }
                            }
                        }
                    }
                }

                // Hairline separator
                Rectangle {
                    width: parent.width
                    height: 1
                    color: pal.s3
                }

                // Notifications header + DND pill + Clear All action
                Item {
                    id: notifHeader

                    width: parent.width
                    height: 28

                    Row {
                        anchors {
                            left: parent.left
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 8

                        Rectangle {
                            visible: root.historyEntries.length > 0 && !root.dndEnabled
                            anchors.verticalCenter: parent.verticalCenter
                            width: 6
                            height: 6
                            radius: 3
                            color: pal.accent
                        }

                        GlyphLabel {
                            anchors.verticalCenter: parent.verticalCenter
                            text: `${root.tr("notifications")} · ${root.historyEntries.length}`
                            px: 11
                            color: pal.grey
                        }
                    }

                    Row {
                        anchors {
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 8

                        // Do Not Disturb toggle pill
                        Rectangle {
                            width: dndLabel.implicitWidth + 20
                            height: 26
                            radius: 13
                            color: root.dndEnabled ? pal.fg : pal.s2
                            border {
                                width: 1
                                color: root.dndEnabled ? pal.fg : pal.s3
                            }

                            GlyphLabel {
                                id: dndLabel

                                anchors.centerIn: parent
                                text: root.tr("dnd")
                                px: 10
                                color: root.dndEnabled ? pal.ink : pal.grey
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.services?.notifications && typeof root.services.notifications.toggleDnd === "function")
                                        root.services.notifications.toggleDnd();
                                }
                            }
                        }

                        // Clear all button
                        Rectangle {
                            visible: root.historyEntries.length > 0
                            width: clearLabel.implicitWidth + 18
                            height: 26
                            radius: 13
                            color: clearHover.containsMouse ? pal.s3 : pal.s2

                            GlyphLabel {
                                id: clearLabel

                                anchors.centerIn: parent
                                text: root.tr("clear all")
                                px: 10
                                color: pal.fg
                            }

                            MouseArea {
                                id: clearHover

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.services?.notifications && typeof root.services.notifications.clearAll === "function")
                                        root.services.notifications.clearAll();
                                }
                            }
                        }
                    }
                }

                // Empty state when no notifications are queued
                Item {
                    visible: root.historyEntries.length === 0
                    width: parent.width
                    height: 46

                    GlyphLabel {
                        anchors.centerIn: parent
                        text: root.dndEnabled
                            ? root.tr("do not disturb active")
                            : root.tr("no notifications")
                        px: 11
                        color: pal.grey
                    }
                }

                // Scrollable notification history cards
                ListView {
                    id: notifList

                    visible: root.historyEntries.length > 0
                    width: parent.width
                    height: drawerCard.desiredListH
                    clip: true
                    spacing: 8
                    boundsBehavior: Flickable.StopAtBounds
                    model: ScriptModel {
                        objectProp: "id"
                        values: root.historyEntries
                    }

                    delegate: Rectangle {
                        id: histCard

                        required property var modelData

                        width: notifList.width
                        height: cardTextCol.implicitHeight + 26
                        radius: 20
                        color: pal.s2
                        border {
                            width: 1
                            color: histCard.modelData.critical ? pal.danger : pal.s3
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.activateNotification(histCard.modelData, false)
                        }

                        // Circular app icon badge
                        Rectangle {
                            id: histBadge

                            x: 14
                            y: 13
                            width: 36
                            height: 36
                            radius: 18
                            color: pal.s3

                            GlyphAppImage {
                                anchors.centerIn: parent
                                width: 20
                                height: 20
                                services: root.services
                                names: [String(histCard.modelData.appIcon ?? ""), String(histCard.modelData.appName ?? "")]
                                active: root.open
                            }
                        }

                        // Dismiss button (top-right)
                        Rectangle {
                            id: dismissBtn

                            anchors {
                                right: parent.right
                                rightMargin: 10
                                top: parent.top
                                topMargin: 10
                            }
                            width: 22
                            height: 22
                            radius: 11
                            color: dismissHover.containsMouse ? pal.s3 : "transparent"

                            GlyphLabel {
                                anchors.centerIn: parent
                                text: "×"
                                px: 13
                                color: pal.grey
                            }

                            MouseArea {
                                id: dismissHover

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.services?.notifications && typeof root.services.notifications.dismiss === "function")
                                        root.services.notifications.dismiss(histCard.modelData.id);
                                }
                            }
                        }

                        Column {
                            id: cardTextCol

                            x: 62
                            y: 13
                            width: parent.width - x - 36
                            spacing: 3

                            GlyphLabel {
                                width: parent.width
                                elide: Text.ElideRight
                                text: `${histCard.modelData.appName} · ${histCard.modelData.timeLabel}`
                                px: 10
                                color: pal.grey
                            }

                            Text {
                                width: parent.width
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                text: String(histCard.modelData.summary ?? "")
                                font {
                                    family: fonts.ui
                                    pixelSize: 14
                                    weight: Font.DemiBold
                                }
                                color: pal.fg
                            }

                            Text {
                                visible: String(histCard.modelData.body ?? "") !== ""
                                width: parent.width
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                                text: String(histCard.modelData.body ?? "")
                                font {
                                    family: fonts.ui
                                    pixelSize: 13
                                }
                                color: pal.grey
                            }

                            // Optional notification action chips
                            Row {
                                visible: (histCard.modelData.actions ? histCard.modelData.actions.length : 0) > 0
                                topPadding: 4
                                spacing: 6

                                Repeater {
                                    model: ScriptModel {
                                        objectProp: "id"
                                        values: histCard.modelData.actions ?? []
                                    }

                                    Rectangle {
                                        id: actChip

                                        required property var modelData

                                        width: actText.implicitWidth + 16
                                        height: 22
                                        radius: 11
                                        color: pal.s3

                                        GlyphLabel {
                                            id: actText

                                            anchors.centerIn: parent
                                            text: String(actChip.modelData.label ?? "")
                                            px: 9
                                            color: pal.fg
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.services?.notifications && typeof root.services.notifications.invokeAction === "function")
                                                    root.services.notifications.invokeAction(histCard.modelData.id, actChip.modelData.id);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    }

    // 2. Popup mode: Glyph top segmented LED strip + centered Dynamic Island stack
    Loader {
        id: islandLoader

        readonly property int islandWidth: Math.max(280, Math.min(480, root.width - 32))

        active: root.popupsVisible
        x: Math.round((root.width - width) / 2)
        y: root.topBarClearance - 4
        width: islandWidth

        sourceComponent: Column {
            id: islandColumn

            readonly property int islandWidth: islandLoader.islandWidth

            width: islandWidth
            spacing: 10

            GlyphFonts {
                id: fonts
            }

        // Top 12-segment Glyph LED notification flash bar
        GlyphSegments {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(islandColumn.width - 24, 380)
            height: 3
            count: 12
            gap: 6
            value: 1.0
            onColor: root.hasCriticalPopup ? pal.danger : pal.fg
            offColor: pal.s3
        }

        Repeater {
            model: ScriptModel {
                objectProp: "id"
                values: root.popupsVisible ? root.popupEntries : []
            }

            Rectangle {
                id: toastCard

                required property var modelData
                required property int index

                width: islandColumn.width
                height: Math.max(72, toastTextCol.implicitHeight + 28)
                radius: Math.min(28, height / 2)
                color: pal.s1
                border {
                    width: 1
                    color: toastCard.modelData.critical ? pal.danger : pal.fg
                }

                Rectangle {
                    id: toastBadge

                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 42
                    height: 42
                    radius: 21
                    color: pal.s2

                    GlyphAppImage {
                        anchors.centerIn: parent
                        width: 22
                        height: 22
                        services: root.services
                        names: [String(toastCard.modelData.appIcon ?? ""), String(toastCard.modelData.appName ?? "")]
                        active: root.popupsVisible
                    }
                }

                Column {
                    id: toastTextCol

                    anchors {
                        left: toastBadge.right
                        leftMargin: 14
                        right: toastRightSlot.left
                        rightMargin: 12
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 2

                    GlyphLabel {
                        width: parent.width
                        elide: Text.ElideRight
                        text: `${toastCard.modelData.appName} · ${toastCard.modelData.timeLabel}`
                        px: 10
                        color: pal.grey
                    }

                    Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        text: String(toastCard.modelData.summary ?? "")
                        font {
                            family: fonts.ui
                            pixelSize: 15
                            weight: Font.DemiBold
                        }
                        color: pal.fg
                    }

                    Text {
                        visible: String(toastCard.modelData.body ?? "") !== ""
                        width: parent.width
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        text: String(toastCard.modelData.body ?? "")
                        font {
                            family: fonts.ui
                            pixelSize: 13
                        }
                        color: Qt.alpha(pal.fg, 0.75)
                    }
                }

                // Newest toast gets the single Nothing Red dot
                Item {
                    id: toastRightSlot

                    anchors {
                        right: parent.right
                        rightMargin: 18
                        verticalCenter: parent.verticalCenter
                    }
                    width: 12
                    height: 12

                    Rectangle {
                        visible: toastCard.index === 0
                        anchors.centerIn: parent
                        width: 10
                        height: 10
                        radius: 5
                        color: pal.accent
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            if (root.services?.notifications && typeof root.services.notifications.dismissPopup === "function")
                                root.services.notifications.dismissPopup(toastCard.modelData.id);
                        } else {
                            root.activateNotification(toastCard.modelData, true);
                        }
                    }
                }
            }
        }
    }
    }
}
