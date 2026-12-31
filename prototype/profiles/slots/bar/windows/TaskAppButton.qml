// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/tasks/TaskAppButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../../../styles/windows"

AppButton {
    id: root

    required property var appEntry
    required property var services
    property bool barAtBottom: true
    property bool nested: false
    readonly property int minimizedCount: root.appEntry?.minimizedCount !== undefined
        ? Number(root.appEntry.minimizedCount)
        : root.toplevels.filter(t => t?.isMinimized).length
    readonly property int windowCount: root.appEntry?.windowCount !== undefined
        ? Number(root.appEntry.windowCount)
        : root.toplevels.length
    readonly property string origAppName: {
        const _rev = root.services.apps?.identityRevision ?? 0;
        const appId = String(root.appEntry?.appId ?? "");
        return _rev >= 0 && appId !== "" ? String(root.services.apps.identity?.(appId)?.origName ?? "") : "";
    }
    // Unread notifications of this app
    readonly property int unread: {
        if (!root.services.taskbar?.get("badges"))
            return 0;
        const id = String(root.appEntry?.appId ?? "").toLowerCase();
        const names = [];
        for (const candidate of [id, id.split(".").pop(), String(root.appEntry?.displayName ?? "").toLowerCase(), root.origAppName.toLowerCase()]) {
            if (candidate && !names.includes(candidate))
                names.push(candidate);
        }
        const byApp = root.services.notifications?.countByApp;
        if (byApp) {
            let total = 0;
            for (let i = 0; i < names.length; i++)
                total += Number(byApp[names[i]] ?? 0);
            return total;
        }
        return (root.services.notifications?.list ?? []).filter(n => names.includes(String(n.appName ?? "").toLowerCase())).length;
    }

    readonly property var toplevels: root.appEntry?.toplevels ?? []
    readonly property bool hasWindows: root.windowCount > 0
    readonly property bool active: {
        if (root.appEntry?.active !== undefined)
            return Boolean(root.appEntry.active);
        for (let i = 0; i < root.toplevels.length; i++) {
            if (root.toplevels[i] && root.toplevels[i].activated)
                return true;
        }
        return false;
    }

    signal hoverPreviewRequested()
    signal hoverPreviewDismissed()
    readonly property alias dragged: hold.containsDrag

    springBack: true
    plate: root.nested || root.options?.get("plate") !== false
    hoverTimer.interval: root.options?.get("previewDelay") ?? 400
    readonly property bool previews: root.options?.get("previews") !== false
    label: String(root.appEntry?.label ?? "")

    property int lastWindows: -1
    property int lastMinimized: 0

    function follow(): void {
        if (root.lastWindows >= 0) {
            if (root.windowCount > root.lastWindows || root.minimizedCount < root.lastMinimized)
                root.hop(-5);
            else if (root.minimizedCount > root.lastMinimized)
                root.hop(5);
        }
        root.lastWindows = root.windowCount;
        root.lastMinimized = root.minimizedCount;
    }

    onWindowCountChanged: Qt.callLater(root.follow)
    onMinimizedCountChanged: Qt.callLater(root.follow)
    Component.onCompleted: Qt.callLater(root.follow)

    multiple: root.windowCount > 1
    checked: root.active
    iconName: String(root.appEntry?.iconName || root.appEntry?.appId || "")
    tryCustomIcon: false

    onHoverTimedOut: {
        if (root.hasWindows && root.previews)
            root.hoverPreviewRequested();
    }

    onClicked: {
        root.hoverTimer.stop();
        if (root.shiftHeld) {
            root.services.apps.launch(String(root.appEntry?.appId ?? ""));
            return;
        }
        if (root.multiple) {
            root.hoverPreviewRequested();
            return;
        }
        root.hoverPreviewDismissed();
        if (root.toplevels.length === 1) {
            const win = root.toplevels[0];
            const addr = String(win?.address ?? "");
            if (addr !== "") {
                if (win.isMinimized)
                    root.services.wm.restoreWindow(addr);
                else if (win.activated)
                    root.services.wm.minimizeWindow(addr);
                else
                    root.services.wm.focusWindow(addr);
            }
        } else {
            root.services.apps.launch(String(root.appEntry?.appId ?? ""));
        }
    }

    middleClickAction: () => {
        const what = root.options?.get("middleClick") ?? "new";
        if (what === "none")
            return;
        if (what === "close") {
            // One window of several would be a guess
            if (root.toplevels.length === 1)
                root.services.wm.closeWindow(String(root.toplevels[0].address ?? ""));
            return;
        }
        root.services.apps.launch(String(root.appEntry?.appId ?? ""));
    }

    altAction: () => {
        root.hoverPreviewDismissed();
        root.hoverTimer.stop();
        if (!contextMenu.active)
            root.services.files?.loadRecent?.();
        contextMenu.toggle();
    }

    DragHold {
        id: hold

        anchors.fill: parent
        onHeld: {
            if (root.multiple)
                root.hoverPreviewRequested();
            else
                root.options?.bringWindow(root.toplevels[0]);
        }
    }

    // On the corner of the icon, in the accent colour
    Rectangle {
        visible: root.unread > 0
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 7
        x: root.label !== "" ? root.iconSize - 2 : parent.width / 2 + 1
        width: Math.max(16, badgeText.implicitWidth + 8)
        height: 16
        radius: 8
        color: Looks.colors.accent

        WText {
            id: badgeText

            anchors.centerIn: parent
            text: root.unread > 99 ? "99+" : String(root.unread)
            font.pixelSize: 11
            color: Looks.colors.accentFg
        }
    }

    // Active / running bottom indicator pill
    Rectangle {
        readonly property string form: root.options?.get("indicator") ?? "normal"

        opacity: root.hasWindows && form !== "none" ? 1 : 0
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: root.bottomInset + 1
        }
        implicitWidth: form === "dot" ? 4 : form === "wide" ? parent.width - (root.active ? 8 : 16) : root.active ? 16 : 6
        implicitHeight: form === "dot" ? 4 : 3
        radius: height / 2
        color: !root.active ? (root.dark ? Looks.darkColors.accentUnfocused : Looks.lightColors.accentUnfocused)
            : root.options?.get("indicatorColor") || (root.dark ? Looks.colors.accent : Looks.accentBase)

        Behavior on implicitWidth {
            animation: Looks.transition.enter.createObject(this)
        }
        Behavior on color {
            animation: Looks.transition.color.createObject(this)
        }
        Behavior on opacity {
            animation: Looks.transition.opacity.createObject(this)
        }
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.shouldShowTooltip && (!root.hasWindows || !root.previews) && !root.dragging && !contextMenu.active
        text: String(root.appEntry?.displayName ?? root.appEntry?.appId ?? "")
    }

    // The jump list: files opened last, what the app offers, the app, pin, close
    BarMenu {
        id: contextMenu

        readonly property var recentFiles: {
            if (!contextMenu.active)
                return [];
            const id = String(root.appEntry?.appId ?? "").toLowerCase();
            const names = [id, id.split(".").pop(), ...root.toplevels.map(t => String(t.appId ?? "").toLowerCase())];
            return (root.services.files?.recent ?? []).filter(f => (f.apps ?? []).some(a => names.includes(a))).slice(0, 10);
        }

        function pictureOf(mime: string): string {
            return root.services.apps.iconForAny([mime.replace("/", "-"), `${mime.split("/")[0]}-x-generic`, "text-x-generic"]);
        }

        anchorItem: root
        barAtBottom: root.barAtBottom
        nested: root.nested
        minimumWidth: 256
        model: {
            if (!contextMenu.active)
                return [];
            const tr = text => root.services.i18n.tr(text);
            const apps = root.services.apps;
            const appId = String(root.appEntry?.appId ?? "");
            const items = [];
            if (contextMenu.recentFiles.length > 0) {
                items.push({ type: "header", text: tr("Recent") });
                for (const f of contextMenu.recentFiles)
                    items.push({
                        text: String(f.name),
                        iconSource: contextMenu.pictureOf(String(f.mime ?? "")),
                        action: () => apps.openWith(appId, f.path)
                    });
            }
            const actions = apps.actions?.(appId) ?? [];
            if (actions.length > 0) {
                items.push({ type: "header", text: tr("Tasks") });
                for (const a of actions)
                    items.push({
                        text: a.name,
                        iconSource: a.icon ? apps.iconNamed(a.icon) : "",
                        action: a.run
                    });
            }
            if (items.length > 0)
                items.push({ type: "separator" });
            items.push({
                iconSource: apps.iconFor(root.iconName),
                text: String(root.appEntry?.displayName ?? appId),
                action: () => apps.launch(appId),
                more: [
                    { iconName: "open", text: tr("Open"), action: () => apps.launch(appId) },
                    { iconName: "wrench", text: tr("Properties"), action: () => apps.showProperties?.(appId) }
                ]
            }, {
                iconName: root.appEntry?.pinned ? "pin-off" : "pin",
                text: root.appEntry?.pinned ? tr("Unpin from taskbar") : tr("Pin to taskbar"),
                action: () => apps.toggleBarPin(appId)
            });
            if (root.hasWindows)
                items.push({
                    iconName: "dismiss",
                    text: root.multiple ? tr("Close all windows") : tr("Close window"),
                    action: () => root.toplevels.forEach(t => root.services.wm.closeWindow(String(t.address ?? "")))
                });
            return items;
        }
    }
}
