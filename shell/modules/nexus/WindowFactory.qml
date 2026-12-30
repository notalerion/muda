pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.services

Singleton {
    id: root

    // The window opened last, if it is still there
    property var last: null

    // One window for every way in: an open one comes to the front and goes to the page. -1: no page in particular
    function open(page = -1): void {
        const win = root.last;
        if (!win) {
            root.create(null, page >= 0 ? { initialPage: page } : {});
            return;
        }
        const own = Hypr.toplevels.values.find(t => t.title === win.title && Hypr.ipc(t)?.class === "org.quickshell");
        if (page >= 0)
            win.show(page);
        if (!own)
            return;
        if (Hypr.isMinimized(own))
            Hypr.restoreWindow(own.address);
        else
            Hypr.focusWindow(own.address);
    }

    // Always one more
    function create(parent: Item, props: var): void {
        nexusComp.createObject(parent ?? dummy, props);
    }

    QtObject {
        id: dummy
    }

    Component {
        id: nexusComp

        FloatingWindow {
            id: win

            function show(page: int): void {
                nexus.show(page);
            }

            Component.onCompleted: root.last = win
            Component.onDestruction: {
                if (root.last === win)
                    root.last = null;
            }

            // Tab goes through all that can be pressed (components/StateLayer.qml)
            readonly property bool tabs: true

            property int initialPage: {
                const raw = String(Quickshell.env("MUDA_NEXUS_PAGE") || "").trim();
                if (raw === "")
                    return -1;
                const n = Number(raw);
                if (SettingsKit.pageUrl(n))
                    return n;
                return Number.isFinite(n) ? Math.max(0, Math.min(PageRegistry.pages.length - 1, Math.floor(n))) : -1;
            }

            // Known before the window is there: its size is that of the screen it opens on
            screen: Quickshell.screens.find(s => s.name === Hypr.focusedMonitor?.name) ?? Quickshell.screens[0]
            color: SettingsKit.active ? SettingsKit.colorValue("windowBase", SettingsKit.colorValue("bg", Colours.tPalette.surface)) : Colours.tPalette.surface
            surfaceFormat.opaque: false

            onVisibleChanged: {
                if (!visible)
                    destroy();
            }

            implicitWidth: nexus.implicitWidth
            implicitHeight: nexus.implicitHeight

            minimumSize.width: Math.min(contentItem.Tokens.sizes.nexus.minWidth, 520, nexus.implicitWidth)
            minimumSize.height: Math.min(contentItem.Tokens.sizes.nexus.minHeight, nexus.implicitHeight)
            maximumSize.width: screen ? Math.max(minimumSize.width, screen.width) : 0
            maximumSize.height: screen ? Math.max(minimumSize.height, screen.height) : 0

            contentItem.Config.screen: screen.name
            contentItem.Tokens.screen: screen.name

            title: SettingsKit.active
                ? String(SettingsKit.strings.appTitle ?? Tr.tr("Settings"))
                : Tr.tr("Settings — %1").arg(PageRegistry.pages[nexus.nState.currentPageIdx]?.label ?? "")

            Nexus {
                id: nexus

                anchors.fill: parent
                initialPage: win.initialPage
                nState.screen: win.screen
                nState.isWindow: true
                onClose: win.destroy()
            }

            Behavior on color {
                CAnim {}
            }
        }
    }
}
