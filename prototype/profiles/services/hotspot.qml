// SPDX-License-Identifier: GPL-3.0-or-later
// Stand-in; the real one is shell/profiles/services/hotspot.qml
import QtQuick

QtObject {
    id: root

    property bool available: true
    property bool on: false
    property bool radio: true
    property string leaves: ""
    property string name: "Desk"
    property bool busy: false
    property string error: ""
    property string password: ""

    function setOn(on: bool): void {
        root.on = on;
    }

    function goodPassword(text: string): bool {
        return text.length >= 8 && text.length <= 63;
    }

    function goodName(text: string): bool {
        return text.trim() !== "";
    }

    function change(name: string, pw: string): void {
        root.name = name;
    }

    function reveal(): void {
        root.password = "example password";
    }

    function hide(): void {
        root.password = "";
    }
}
