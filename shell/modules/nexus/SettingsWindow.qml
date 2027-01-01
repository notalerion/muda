import QtQuick
import Quickshell
import Caelestia.Models
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.pieces
import qs.services

// The window of Settings. WindowFactory makes it
FloatingWindow {
    id: win

    property string initialInner: ""
    property Program initialProgram: null

    function show(page: int, inner: string, program: Program): void {
        nexus.show(page, inner, program);
    }

    Component.onCompleted: WindowFactory.opened(win)
    Component.onDestruction: WindowFactory.closed(win)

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

    color: SettingsKit.active ? SettingsKit.colorValue("windowBase", SettingsKit.colorValue("bg", Colours.tPalette.surface)) : Colours.tPalette.surface
    surfaceFormat.opaque: false
    readonly property bool wholeScreen: Boolean(SettingsKit.kit?.wholeScreen)
    readonly property string shownOn: WindowFactory.toplevelOf(win)?.monitor?.name ?? ""
    readonly property bool screenAgreed: shownOn !== "" && shownOn === nexus.Screen.name
    property bool placed: false
    onScreenAgreedChanged: placed = placed || screenAgreed
    fullscreen: wholeScreen && placed

    onResourcesLost: destroy()
    Connections {
        target: nexus.Window.window

        function onClosing(): void {
            win.destroy();
        }
    }

    implicitWidth: wholeScreen && screen ? screen.width : nexus.implicitWidth
    implicitHeight: wholeScreen && screen ? screen.height : nexus.implicitHeight

    minimumSize.width: Math.min(contentItem.Tokens.sizes.nexus.minWidth, 520, nexus.implicitWidth)
    minimumSize.height: Math.min(contentItem.Tokens.sizes.nexus.minHeight, nexus.implicitHeight)

    contentItem.Config.screen: screen.name
    contentItem.Tokens.screen: screen.name

    title: SettingsKit.active
        ? String(SettingsKit.strings.appTitle ?? Tr.tr("Settings"))
        : Tr.tr("Settings — %1").arg(PageRegistry.pages[nexus.nState.currentPageIdx]?.label ?? "")

    Zoomed {
        least: win.minimumSize

        Nexus {
            id: nexus

            anchors.fill: parent
            initialPage: win.initialPage
            initialInner: win.initialInner
            nState.screen: win.screen
            nState.isWindow: true
            nState.selectedApp: win.initialProgram
            onClose: win.destroy()
        }
    }

    Behavior on color {
        CAnim {}
    }
}
