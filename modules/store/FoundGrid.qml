// SPDX-License-Identifier: GPL-3.0-or-later
// From: the grids of default/Face.qml and nothing/Face.qml: what was searched, or one whole row of home
import QtQuick
import Quickshell

GridView {
    id: root

    required property var store
    property bool marks: false

    // From the search: the first result is marked, once the words are answered
    function first(): void {
        root.marks = root.store.searching;
        if (!root.marks)
            root.currentIndex = root.count ? 0 : -1;
    }

    currentIndex: -1
    topMargin: 4
    bottomMargin: 16
    clip: true
    focus: true
    boundsBehavior: Flickable.StopAtBounds
    model: ScriptModel {
        values: root.store.shown
    }
    onContentYChanged: if (contentY > contentHeight - 2 * height) Qt.callLater(root.store.more)

    Connections {
        target: root.store

        function onSearchingChanged(): void {
            if (root.marks)
                Qt.callLater(root.first);
        }

        function onQueryChanged(): void {
            root.marks = false;
            root.currentIndex = -1;
        }
    }
}
