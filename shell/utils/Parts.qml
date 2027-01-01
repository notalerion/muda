// SPDX-License-Identifier: GPL-3.0-or-later
// From: shell/profiles/DesktopHost.qml, SmallTools.qml and shell/modules/nexus/WindowFactory.qml, which had it each for itself
pragma Singleton

import QtQuick
import Quickshell

Singleton {
    function made(file: url, owner: QtObject, given: var): var {
        const component = Qt.createComponent(file, Component.PreferSynchronous);
        const part = component.createObject(owner, given);
        if (!part)
            console.warn(`[parts] ${file}: ${component.errorString()}`);
        component.destroy();
        return part;
    }
}
