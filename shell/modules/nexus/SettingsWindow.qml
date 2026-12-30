import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.services

// The window of Settings. WindowFactory makes it
FloatingWindow {
    id: win

    function show(page: int): void {
        nexus.show(page);
    }

    Component.onCompleted: WindowFactory.last = win
    Component.onDestruction: {
        if (WindowFactory.last === win)
            WindowFactory.last = null;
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
    fullscreen: Boolean(SettingsKit.kit?.wholeScreen)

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
