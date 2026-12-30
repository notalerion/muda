// SPDX-License-Identifier: GPL-3.0-or-later
// Gives Theme the tokens and services of a part: once in each Surface
// New: a singleton has no way to the services by itself
import QtQuick
import ".."

QtObject {
    id: root

    property var tokens: null
    property var services: null

    function give(): void {
        if (root.services)
            Theme.services = root.services;
        if (root.tokens)
            Theme.tokens = root.tokens;
    }

    onTokensChanged: root.give()
    onServicesChanged: root.give()
    Component.onCompleted: {
        GlyphFontStore.retain();
        root.give();
    }
    Component.onDestruction: GlyphFontStore.release()
}
