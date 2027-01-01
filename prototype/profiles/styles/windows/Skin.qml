// SPDX-License-Identifier: GPL-3.0-or-later
// From: the Surface.qml of each slot of windows, which had this once each
// Gives Looks the tokens, services and bus of a part: once in each Surface. Light or dark Looks reads from the services
import QtQuick

QtObject {
    id: root

    required property var part
    readonly property var tokens: root.part.tokens

    function give(): void {
        Looks.sync(root.tokens, root.part.services, root.part.bus);
    }

    onTokensChanged: root.give()
    Component.onCompleted: root.give()
}
