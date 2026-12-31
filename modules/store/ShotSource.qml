// SPDX-License-Identifier: GPL-3.0-or-later
// New: which picture of a program is wanted, and its address once the engine has it
import QtQuick

QtObject {
    id: root

    property var store: null
    property string app: ""
    property int index: 0
    property string size: "small"
    readonly property string name: store && app && index >= 0 ? store.pictureName(app, index, size) : ""
    readonly property string answer: name ? store.pictures[name] ?? "" : ""
    readonly property bool none: answer === "none"
    readonly property string url: none ? "" : answer

    function load(): void {
        if (root.name)
            root.store.loadPicture(root.app, root.index, root.size);
    }

    onNameChanged: Qt.callLater(load)
    Component.onCompleted: Qt.callLater(load)
}
