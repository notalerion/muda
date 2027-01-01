// SPDX-License-Identifier: GPL-3.0-or-later
// What a program says for a moment: its model tells `said(what)` and `copied(what)`
// From: Notice.qml of services, once for each style
import QtQuick

Timer {
    id: root

    required property var model
    property string text: ""

    function say(what: string): void {
        root.text = what;
        root.restart();
    }

    readonly property Connections heard: Connections {
        target: root.model
        ignoreUnknownSignals: true

        function onSaid(what: string): void {
            root.say(what);
        }

        function onCopied(what: string): void {
            root.say(root.model.tr("Copied"));
        }
    }

    onTriggered: root.text = ""
}
