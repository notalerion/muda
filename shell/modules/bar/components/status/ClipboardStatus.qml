// SPDX-License-Identifier: GPL-3.0-or-later
// Click: the clipboard history, in the simple panel of the nothing style with our colours.
// Right click: its menu, to clear or pause it.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.profiles
import qs.services

MaterialIcon {
    id: root

    fontStyle: Tokens.font.icon.medium
    required property color colour

    readonly property var services: SettingsKit.services
    readonly property var past: root.services?.clipboard ?? null
    property Component part: null
    property var panel: null

    function open(menu: bool): void {
        const screen = root.QsWindow.window?.screen;
        if (!screen || bus.isOpen("clipboard", screen.name))
            return;
        if (!root.panel) {
            const dir = Quickshell.env("MUDA_PROFILES_ROOT") || Quickshell.shellPath("../prototype/profiles");
            root.part = root.part ?? Qt.createComponent(`file://${dir}/slots/clipboard/nothing/Plain.qml`, Component.PreferSynchronous, root);
            const c = Colours.palette;
            root.panel = root.part.createObject(root, {
                screen: screen,
                committed: true,
                bus: bus,
                services: {
                    clipboard: root.past,
                    i18n: root.services.i18n,
                    session: root.services.session,
                    wm: root.services.wm,
                    profile: { mode: Colours.mode === ColoursImpl.Light ? "light" : "dark" }
                },
                tokens: {
                    plain: true,
                    fontFamily: Tokens.font.body.small.family,
                    mode: Colours.mode === ColoursImpl.Light ? "light" : "dark",
                    bg: String(c.surface),
                    surface: String(c.surfaceContainer),
                    raised: String(c.surfaceContainerHigh),
                    fg: String(c.onSurface),
                    muted: String(c.onSurfaceVariant),
                    accent: String(c.primary),
                    border: String(c.surfaceContainerHighest)
                }
            });
            if (!root.panel) {
                console.warn(`Clipboard panel: ${root.part.errorString()}`);
                return;
            }
        }
        const at = root.mapToItem(null, root.width / 2, root.height / 2);
        root.past.place = { x: Tokens.sizes.bar.innerWidth + 24, y: at.y, side: "left", menu: menu };
        bus.open("clipboard", screen.name);
    }

    function drop(): void {
        const old = root.panel;
        if (!old)
            return;
        root.panel = null;
        old.committed = false;
        old.destroy();
    }

    visible: Boolean(root.past?.available) && Boolean(root.services?.taskbar.get("clipboard"))
    text: "content_paste"
    color: root.colour
    opacity: root.past?.paused ? 0.5 : 1

    SlotBus {
        id: bus

        onSlotOpenChanged: (slot, screenName, isOpen) => {
            if (!isOpen && root.panel)
                Qt.callLater(() => {
                    if (root.panel && !root.panel.open)
                        root.drop();
                });
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            const screen = root.QsWindow.window?.screen;
            if (event.name !== "custom" || String(event.data).trim() !== "muda-shell>>toggle>>clipboard" || Hypr.focusedMonitor?.name !== screen?.name)
                return;
            if (bus.isOpen("clipboard", screen.name))
                bus.close("clipboard", screen.name);
            else if (root.past?.available)
                root.open(false);
        }
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -4
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => root.open(mouse.button === Qt.RightButton)
    }
}
