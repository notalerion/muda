pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Caelestia.Config
import Caelestia.Scheme
import Caelestia.Services
import Caelestia.State
import qs.components
import qs.pieces
import qs.components.containers
import qs.components.effects
import qs.services
import qs.utils
import qs.modules.nexus
import qs.modules.bar

StyledWindow {
    id: root

    readonly property alias bar: bar
    readonly property alias interactionWrapper: interactions
    readonly property alias panelBlobs: blobs

    readonly property ScreenState screenState: ShellState.forScreen(screen)

    readonly property HyprlandMonitor monitor: Hypr.monitorFor(screen)
    readonly property HyprlandWorkspace specialWs: Hypr.specialWorkspaceFor(monitor)
    readonly property bool hasFullscreenOnNormalWs: Hypr.hasFullscreenWindowOnWs(monitor?.activeWorkspace)
    readonly property bool hasFullscreen: Hypr.hasFullscreenWindow(monitor)

    property real fsTransitionProg: hasFullscreen ? 1 : 0
    readonly property real sdfBorderOffset: 2 * fsTransitionProg // SDFs joins are not exact, so offset by 2px to ensure nothing shows
    readonly property real borderThickness: contentItem.Config.border.thickness * (1 - fsTransitionProg)
    readonly property real roundingScale: (RuntimeState.gameMode && GlobalConfig.utilities.gameMode.options["decoration:rounding"] === 0 ? 0 : 1) * (1 - fsTransitionProg)
    readonly property real shadowOpacity: 0.7 * (1 - fsTransitionProg)
    readonly property bool hasVisibleBlobs: bar.implicitWidth > 0 || borderThickness > 0 || (contentItem.Config.border.rounding * roundingScale > 0) || panelOpen || panels.osd.visible || panels.notifications.visible || panels.popoutsWrapper.visible
    readonly property bool hasShadow: shadowOpacity > 0 && hasVisibleBlobs
    readonly property real borderLayoutThickness: hasFullscreen ? 0 : contentItem.Config.border.thickness
    readonly property bool panelsAboveToplevels: !hasFullscreen || WlrLayershell.layer === WlrLayer.Overlay

    readonly property bool saysSomething: panels.notifications.visible || panels.toasts.implicitHeight > 0
    readonly property bool panelOpen: panels.dashboard.visible || panels.launcher.visible || panels.session.visible || panels.sidebar.visible || panels.utilities.visible
    onPanelOpenChanged: {
        if (root.panelOpen)
            Broom.opened();
        else
            Broom.closed();
    }

    property Item openMenu: null

    property color surfaceColour: Colours.tPalette.surface

    readonly property int dragMaskPadding: {
        if (focusGrab.active || panels.popouts.isDetached || SettingsKit.services?.files?.view("").showIcons)
            return 0;

        if (specialWs || monitor?.activeWorkspace?.toplevels.values.length > 0)
            return 0;

        const thresholds = [];
        for (const panel of ["dashboard", "launcher", "session", "sidebar"])
            if (contentItem.Config[panel].enabled)
                thresholds.push(contentItem.Config[panel].dragThreshold);
        return Math.max(...thresholds);
    }

    function closePanels(): void {
        root.screenState.launcher = false;
        root.screenState.session = false;
        root.screenState.sidebar = false;
        if (interactions.utilitiesKeys)
            root.screenState.utilities = false;
        root.screenState.dashboard = false;
        panels.popouts.close();
        bar.closeTray();
    }

    onHasFullscreenChanged: {
        screenState.launcher = false;
        screenState.session = false;
        screenState.dashboard = false;
        panels.popouts.close();
    }

    name: "drawers"
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: (fsTransitionProg > 0 && (contentItem.Config.general.showOverFullscreen || saysSomething)) || (specialWs && hasFullscreenOnNormalWs) ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.keyboardFocus: screenState.launcher || screenState.session || screenState.sidebar || interactions.utilitiesKeys || (screenState.dashboard && screenState.dashboardTyping) ? asker.asking ? asker.focus : WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    mask: hasFullscreen ? emptyRegion : openMenu ? null : regions

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    Behavior on fsTransitionProg {
        Anim {}
    }

    Behavior on surfaceColour {
        CAnim {}
    }

    KeyboardAsk {
        id: asker

        held: root.contentItem.Window.active
    }

    Connections {
        target: root.screenState

        function onDashboardKeysWanted(): void {
            asker.asking = true;
        }
    }

    Region {
        id: emptyRegion

        x: panels.notifications.x + bar.implicitWidth
        y: panels.notifications.y + root.borderThickness
        width: panels.notifications.width
        height: panels.notifications.height

        Region {
            x: root.width - width
            y: panels.osdWrapper.y + root.borderThickness
            width: panels.osdWrapper.width * (1 - panels.osd.offsetScale) + root.borderThickness
            height: panels.osd.height
        }
    }

    Regions {
        id: regions

        bar: bar
        panels: panels
        win: root
    }

    readonly property bool wantsGrab: {
        const s = root.screenState;
        const conf = root.contentItem.Config;
        if ((s.launcher && conf.launcher.enabled) || (s.session && conf.session.enabled) || (s.sidebar && conf.sidebar.enabled) || (interactions.utilitiesKeys && conf.utilities.enabled))
            return true;
        if (!conf.dashboard.showOnHover && s.dashboard && conf.dashboard.enabled)
            return true;
        if (panels.popouts.isDetached)
            return true;
        return panels.popouts.currentName.startsWith("traymenu") && (panels.popouts.current as StackView)?.depth > 1;
    }
    property bool keyboardSent: false
    onWantsGrabChanged: root.keyboardSent = false

    // keyboardFocus reaches Hyprland with the next frame, a grab at once: the "None" of a panel that just closed would end the grab of
    // the next one. https://github.com/quickshell-mirror/quickshell/blob/v0.3.2/src/wayland/wlr_layershell/wlr_layershell.cpp#L115
    Connections {
        target: root.contentItem.Window.window
        enabled: root.wantsGrab && !root.keyboardSent

        function onFrameSwapped(): void {
            root.keyboardSent = true;
        }
    }

    HyprlandFocusGrab {
        id: focusGrab

        active: root.wantsGrab && root.keyboardSent
        windows: [root, ScreenKeys.window].filter(Boolean)
        onCleared: root.closePanels()
    }

    Connections {
        target: SessionManager

        function onLockedChanged(): void {
            if (SessionManager.locked)
                root.closePanels();
        }
    }

    StyledRect {
        anchors.fill: parent
        opacity: (root.screenState.session && Config.session.enabled) || panels.popouts.detachedMode !== "" ? 0.5 : 0
        color: "black"

        Behavior on opacity {
            Anim {
                type: Anim.SlowEffects
            }
        }
    }

    Item {
        anchors.fill: parent
        opacity: root.surfaceColour.a
        layer.enabled: root.surfaceColour.a < 1 && root.hasVisibleBlobs
        layer.effect: root.hasShadow ? shadowEffect : null

        // The shadow from a copy at half size: a whole one took some 35 MB more on two screens. The mask leaves only what lies
        // outside the panels, or the coarse copy would show as a line around them
        Loader {
            width: Math.ceil(parent.width / 2)
            height: Math.ceil(parent.height / 2)
            scale: 2
            transformOrigin: Item.TopLeft
            active: root.hasShadow && root.surfaceColour.a >= 1
            layer.enabled: active
            layer.smooth: true
            sourceComponent: MultiEffect {
                source: halved
                autoPaddingEnabled: false
                brightness: -1
                maskEnabled: true
                maskInverted: true
                maskSource: halved
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
                shadowEnabled: true
                blurMax: 8
                shadowColor: Qt.alpha("black", Math.max(0, root.shadowOpacity))
            }
        }

        ShaderEffectSource {
            id: halved

            width: Math.ceil(parent.width / 2)
            height: Math.ceil(parent.height / 2)
            visible: false
            live: true
            sourceItem: root.hasShadow && root.surfaceColour.a >= 1 ? blobs : null
            textureSize: Qt.size(width, height)
            sourceRect: Qt.rect(0, 0, blobs.width, blobs.height)
        }

        PanelBlobs {
            id: blobs

            anchors.fill: parent
            visible: root.hasVisibleBlobs
            panels: panels
            bar: bar
            color: root.surfaceColour
            smoothing: root.contentItem.Config.border.smoothing
            deformScale: Config.appearance.deformScale
            borderThickness: root.borderThickness
            borderRounding: Config.border.rounding * root.roundingScale
            sdfBorderOffset: root.sdfBorderOffset
        }
    }

    Component {
        id: shadowEffect

        MultiEffect {
            shadowEnabled: true
            blurMax: 15
            shadowColor: Qt.alpha("black", Math.max(0, root.shadowOpacity))
        }
    }

    Interactions {
        id: interactions

        screen: root.screen
        popouts: panels.popouts
        screenState: root.screenState
        panels: panels
        bar: bar
        borderThickness: root.borderLayoutThickness
        fullscreen: root.hasFullscreen

        Panels {
            id: panels

            screen: root.screen
            screenState: root.screenState
            bar: bar
            borderThickness: root.borderThickness
            fullscreen: root.hasFullscreen

            utilities.horizontalStretch: (blobs.sidebar.rawDeformMatrix.m11 - 1) / 2 + 1
            utilities.keys: interactions.utilitiesKeys
            utilities.deformMatrix: blobs.utilities.rawDeformMatrix

            dashboard.transform: Matrix4x4 {
                matrix: blobs.dashboard.deformMatrix
            }
            launcher.transform: Matrix4x4 {
                matrix: blobs.launcher.deformMatrix
            }
            session.transform: Matrix4x4 {
                matrix: blobs.session.deformMatrix
            }
            sidebar.transform: Matrix4x4 {
                matrix: blobs.sidebar.deformMatrix
            }
            osd.transform: Matrix4x4 {
                matrix: blobs.osd.deformMatrix
            }
            notifications.transform: Matrix4x4 {
                matrix: blobs.notifications.deformMatrix
            }
            utilities.transform: Matrix4x4 {
                matrix: blobs.utilities.deformMatrix
            }
            popouts.transform: Matrix4x4 {
                matrix: blobs.popouts.deformMatrix
            }
        }

        BarWrapper {
            id: bar

            anchors.top: parent.top
            anchors.bottom: parent.bottom

            screen: root.screen
            screenState: root.screenState
            popouts: panels.popouts

            fullscreen: root.hasFullscreen
        }
    }

    InvertedCorners {
        anchors.fill: parent
        radius: Config.border.screenRounding * root.roundingScale
    }

    ShellState.ComponentRef {
        screen: root.screen
        slot: "rootWindow"
        component: root
    }

    ShellState.ComponentRef {
        screen: root.screen
        slot: "interactionWrapper"
        component: interactions
    }

    ShellState.ComponentRef {
        screen: root.screen
        slot: "bar"
        component: bar
    }

    ShellState.ComponentRef {
        screen: root.screen
        slot: "panels"
        component: panels
    }
}
