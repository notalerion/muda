// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/tasks/TaskAppButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/windows"

AppButton {
    id: root

    required property var appEntry
    readonly property var windows: root.appEntry?.windows ?? []
    readonly property int windowCount: root.windows.length
    readonly property int minimizedCount: root.appEntry?.minimized ?? 0
    readonly property bool hasWindows: root.windowCount > 0
    readonly property bool active: root.appEntry?.active ?? false
    readonly property bool starting: root.appEntry?.starting ?? false
    readonly property string sound: root.appEntry ? root.options.soundOf(root.appEntry) : ""
    readonly property int unread: root.appEntry ? root.options.unreadOf(root.appEntry) : 0

    waits: root.appEntry ? root.options.waitsFor(root.appEntry) : false
    far: root.appEntry ? root.options.howFar(root.appEntry) : -1
    failed: root.appEntry ? root.options.hasFailed(root.appEntry) : false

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
    tip: root.appEntry?.name ?? ""
    tipAllowed: (!root.hasWindows || !root.previews) && !root.dragging
    iconName: root.appEntry?.icon ?? ""
    tryCustomIcon: false

    onHoverTimedOut: {
        if (root.hasWindows && root.previews)
            root.hoverPreviewRequested();
    }

    onClicked: {
        root.hoverTimer.stop();
        if (root.options.pressButton(root.appEntry, root.shiftHeld))
            root.hoverPreviewDismissed();
        else
            root.hoverPreviewRequested();
    }

    middleClickAction: () => root.options.middlePress(root.appEntry)

    altAction: () => {
        root.hoverPreviewDismissed();
        root.hoverTimer.stop();
        if (!root.menuOpen)
            root.services.files?.loadRecent?.();
        root.toggleMenu();
    }

    DragHold {
        id: hold

        anchors.fill: parent
        onHeld: {
            if (root.multiple)
                root.hoverPreviewRequested();
            else
                root.options.bringWindow(root.windows[0]);
        }
    }

    // On the corner of the icon, in the accent colour
    Loader {
        active: root.unread > 0
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 7
        x: root.label !== "" ? root.iconSize - 2 : parent.width / 2 + 1
        sourceComponent: Rectangle {
            implicitWidth: Math.max(16, badgeText.implicitWidth + 8)
            implicitHeight: 16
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
    }

    Loader {
        active: root.sound === "muted"
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -8
        x: root.label !== "" ? root.iconSize - 2 : parent.width / 2 + 3
        sourceComponent: Rectangle {
            implicitWidth: 16
            implicitHeight: 16
            radius: 8
            color: Looks.colors.bg1Base

            FluentIcon {
                anchors.centerIn: parent
                icon: "speaker-mute"
                implicitSize: 12
            }
        }
    }

    // Active / running bottom indicator pill
    Rectangle {
        id: pill

        readonly property string form: root.options?.get("indicator") ?? "normal"
        property real way: 0

        opacity: root.starting || root.hasWindows && form !== "none" ? 1 : 0
        anchors {
            horizontalCenter: parent.horizontalCenter
            horizontalCenterOffset: root.starting ? pill.way : 0
            bottom: parent.bottom
            bottomMargin: root.bottomInset + 1
        }
        implicitWidth: form === "dot" ? 4 : form === "wide" ? parent.width - (root.active ? 8 : 16) : root.active || root.waits ? 16 : 6
        implicitHeight: form === "dot" ? 4 : 3
        radius: height / 2
        color: root.waits ? Looks.colors.warning : !root.active ? (root.dark ? Looks.darkColors.accentUnfocused : Looks.lightColors.accentUnfocused)
            : root.options?.get("indicatorColor") || (root.dark ? Looks.colors.accent : Looks.accentBase)

        SequentialAnimation on way {
            running: root.starting && root.visible && !Motion.off
            loops: Animation.Infinite

            NumberAnimation {
                from: -10
                to: 10
                duration: 600
                easing.type: Easing.InOutQuad
            }
            NumberAnimation {
                from: 10
                to: -10
                duration: 600
                easing.type: Easing.InOutQuad
            }
        }
        Behavior on implicitWidth {
            Move {
                ms: 250
            }
        }
        Behavior on color {
            ColorFade {}
        }
        Behavior on opacity {
            Fade {}
        }
    }

    // The jump list: files opened last, what the app offers, the app, pin, close
    menuWidth: 256
    rows: {
        if (!root.menuOpen || !root.appEntry)
            return [];
        const tr = text => root.services.i18n.tr(text);
        const own = root.appEntry;
        const menu = root.services.apps.menu(own.appId, ["bar"]);
        const part = (title, list) => list.length > 0 ? [{ type: "header", text: title }, ...list] : [];
        const beside = root.windows.filter(w => !w.isMinimized && w.monitor && w.monitor !== root.screenName);
        const glyphs = { open: "open", strong: "flash-on", properties: "wrench" };
        const offered = [
            ...part(tr("Recent"), root.options.recentOf(own).map(f => ({ text: f.text, iconSource: f.picture, action: f.run }))),
            ...part(tr("Tasks"), menu.filter(m => m.id === "action").map(m => ({ text: m.text, iconSource: m.icon ? root.services.apps.iconNamed(m.icon) : "", action: m.run })))
        ];
        const place = root.services.programPlaces.lineFor(own);
        return [
            ...offered, ...(offered.length > 0 ? [{ type: "separator" }] : []),
            { iconSource: own.icon, text: own.name, action: menu[0]?.run, more: menu.filter(m => glyphs[m.id]).map(m => ({ iconName: glyphs[m.id], text: m.text, action: m.run })) },
            ...menu.filter(m => m.id === "bar").map(m => ({ iconName: m.on ? "pin-off" : "pin", text: m.text, action: m.run })),
            ...(beside.length > 0 ? [{ iconName: "desktop", text: beside.length > 1 ? tr("Bring them here") : tr("Bring it here"), action: () => beside.forEach(w => root.services.elsewhere.bring(w.address, root.screenName)) }] : []),
            ...(root.sound !== "" ? [{ iconName: root.sound === "on" ? "speaker-mute" : "speaker", text: root.sound === "on" ? tr("Mute") : tr("Sound on"), action: () => root.options.toggleSound(own) }] : []),
            ...(place ? [place] : []),
            ...(root.hasWindows ? [{ iconName: "dismiss", text: root.multiple ? tr("Close all windows") : tr("Close window"), action: () => root.options.closeButton(own) }] : [])
        ];
    }
}
