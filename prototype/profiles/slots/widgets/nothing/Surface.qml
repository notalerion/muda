// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Widgets board surface (bento deck: weather, calendar, system dials, media & activity).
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
    property bool panelActive: false
    property bool warmed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string myScreenName: root.screen ? root.screen.name : ""
    readonly property bool barAtBottom: root.tokens?.barAtBottom !== undefined ? Boolean(root.tokens.barAtBottom) : false

    function closeSlot(): void {
        if (root.bus && root.bus.isOpen("widgets", root.myScreenName))
            root.bus.close("widgets", root.myScreenName);
        else if (root.bus && root.bus.isOpen("widgets", ""))
            root.bus.close("widgets", "");
        else if (contentLoader.item) {
            const view = contentLoader.item as WidgetsContent;
            if (view)
                view.close();
            else
                root.panelActive = false;
        } else {
            root.panelActive = false;
        }
    }

    onCommittedChanged: {
        if (!root.committed) {
            root.open = false;
            root.panelActive = false;
        }
    }

    PanelLife {
        bus: root.bus
        slot: "widgets"
        screenName: root.screen ? root.screen.name : ""
        committed: root.committed
        built: root.warmed
        showing: root.panelActive
        onBuild: root.warmed = true
        onRelease: root.warmed = false
    }

    visible: root.committed && root.panelActive
    color: "transparent"
    exclusiveZone: 0

    WlrLayershell.namespace: "muda-proto-widgets-nothing"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    WlrLayershell.keyboardFocus: root.committed && root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    GlyphTheme {
        id: glyphTheme

        tokens: root.tokens
        services: root.services
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "widgets")
                return;
            if (screenName !== "" && screenName !== root.myScreenName)
                return;

            root.open = isOpen;
            if (isOpen) {
                if (!root.warmed || contentLoader.status !== Loader.Ready) {
                    contentLoader.asynchronous = false;
                    root.warmed = true;
                }
                root.panelActive = true;
                const view = contentLoader.item as WidgetsContent;
                if (view)
                    view.open();
            } else if (contentLoader.item) {
                const view = contentLoader.item as WidgetsContent;
                if (view)
                    view.close();
                else
                    root.panelActive = false;
            } else {
                root.panelActive = false;
            }
        }
    }

    Connections {
        target: root.services?.session ?? null

        function onLockedChanged(): void {
            if (root.services?.session?.locked) {
                root.open = false;
                root.panelActive = false;
                if (root.bus && root.bus.isOpen("widgets", root.myScreenName))
                    root.bus.close("widgets", root.myScreenName);
            }
        }
    }

    Item {
        id: hostArea

        anchors.fill: parent
        focus: root.visible
        Keys.onEscapePressed: root.closeSlot()

        MouseArea {
            anchors.fill: parent
            onClicked: root.closeSlot()
        }

        Loader {
            id: contentLoader

            anchors {
                left: parent.left
                top: root.barAtBottom ? undefined : parent.top
                bottom: root.barAtBottom ? parent.bottom : undefined
                margins: 12
            }
            asynchronous: !root.panelActive
            active: root.committed && (root.warmed || root.panelActive)
            visible: root.panelActive

            sourceComponent: WidgetsContent {
                services: root.services
                theme: glyphTheme
                bus: root.bus
                screenName: root.myScreenName
                startOpen: root.panelActive
                availableWidth: hostArea.width - 24
                availableHeight: hostArea.height - 24

                onCloseRequested: root.closeSlot()
                onClosed: {
                    root.open = false;
                    root.panelActive = false;
                    if (root.bus && root.bus.isOpen("widgets", root.myScreenName))
                        root.bus.close("widgets", root.myScreenName);
                }
            }
        }
    }
}
