// SPDX-License-Identifier: GPL-3.0-or-later
// From: default/AppPage.qml and nothing/AppPage.qml: what is open on the page of a program, and its keys
import QtQuick

FocusScope {
    id: root

    property var model: null
    required property Flickable scroller
    readonly property var app: model.app
    readonly property string ident: app?.id ?? ""
    readonly property var shots: (app?.pictures ?? []).map(p => Object.assign({ key: `${root.ident}/${p.index}` }, p))
    property int large: -1
    property bool whole: false
    property bool others: false

    function turn(way: int): void {
        root.large = (root.large + way + root.shots.length) % root.shots.length;
    }

    onIdentChanged: {
        large = -1;
        whole = others = false;
        scroller.contentY = 0;
    }

    onLargeChanged: if (large >= 0) forceActiveFocus()

    Keys.onPressed: event => {
        const down = ({ [Qt.Key_Down]: 80, [Qt.Key_Up]: -80, [Qt.Key_PageDown]: 400, [Qt.Key_PageUp]: -400 })[event.key];
        if (root.large >= 0 && event.key === Qt.Key_Escape)
            root.large = -1;
        else if (root.large >= 0 && (event.key === Qt.Key_Left || event.key === Qt.Key_Right))
            root.turn(event.key === Qt.Key_Left ? -1 : 1);
        else if (down)
            root.scroller.contentY = Math.max(0, Math.min(root.scroller.contentHeight - root.scroller.height, root.scroller.contentY + down));
        else
            return;
        event.accepted = true;
    }
}
