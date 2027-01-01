// SPDX-License-Identifier: GPL-3.0-or-later
// Icons on the desktop of Caelestia itself, when the user wants them: no profile is loaded there, so the part
// slots/desktop/default is made here, with the colours of the wallpaper.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services

Scope {
    id: root

    required property var services
    required property var bus
    required property bool plain

    readonly property bool wanted: root.plain && root.services.files.view("").showIcons

    function made(slot: string, owner: var, screen: var): var {
        const made = Qt.createComponent(`${PlainLook.parts}/${slot}/default/Surface.qml`);
        const part = made.createObject(owner, { screen: screen, bus: root.bus, services: root.services, tokens: Qt.binding(() => PlainLook.tokens) });
        if (part)
            part.committed = true;
        else
            console.warn(`Part ${slot}: ${made.errorString()}`);
        made.destroy();
        return part;
    }

    readonly property bool asked: root.plain && root.services.asks.current !== null
    property var question: null
    onAskedChanged: {
        root.question?.destroy();
        root.question = root.asked ? root.made("ask", root, null) : null;
    }

    Variants {
        model: root.wanted ? Screens.screens : []

        Scope {
            id: desk

            required property ShellScreen modelData
            property var part: null

            Component.onCompleted: desk.part = root.made("desktop", desk, desk.modelData)
            Component.onDestruction: desk.part?.destroy()
        }
    }
}
