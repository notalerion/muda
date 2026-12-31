// SPDX-License-Identifier: GPL-3.0-or-later
// Icons on the desktop of Caelestia itself, when the user wants them: no profile is loaded there, so the part
// slots/desktop/default is made here, with the colours of the wallpaper.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Scheme
import qs.services

Scope {
    id: root

    required property var services
    required property var bus
    required property bool plain

    readonly property bool wanted: root.plain && root.services.files.view("").showIcons
    readonly property var tokens: {
        const c = Colours.palette;
        return {
            plain: true,
            mode: Colours.mode === ColoursImpl.Light ? "light" : "dark",
            fontFamily: Tokens.font.body.small.family,
            bg: String(c.surface),
            surface: String(c.surfaceContainer),
            fg: String(c.onSurface),
            muted: String(c.onSurfaceVariant),
            accent: String(c.primary),
            border: String(c.surfaceContainerHighest)
        };
    }

    Variants {
        model: root.wanted ? Screens.screens : []

        Scope {
            id: desk

            required property ShellScreen modelData
            property var part: null

            Component.onCompleted: {
                const dir = Quickshell.env("MUDA_PROFILES_ROOT") || Quickshell.shellPath("../prototype/profiles");
                const made = Qt.createComponent(`file://${dir}/slots/desktop/default/Surface.qml`);
                desk.part = made.createObject(desk, { screen: desk.modelData, bus: root.bus, services: root.services, tokens: Qt.binding(() => root.tokens) });
                if (desk.part)
                    desk.part.committed = true;
                else
                    console.warn(`Desktop icons: ${made.errorString()}`);
                made.destroy();
            }
            Component.onDestruction: desk.part?.destroy()
        }
    }
}
