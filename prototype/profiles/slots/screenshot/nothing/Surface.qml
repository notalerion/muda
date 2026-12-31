// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/shot/Shot.qml, its windows (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces
import "../../../styles/nothing/glyph"

ScreenPanel {
    id: root

    property string shot: ""
    property rect shotArea
    property bool editing: false

    function drop(): void {
        root.shot = "";
        root.editing = false;
    }

    function hold(on: bool): void {
        root.services.capture.cardHolders += on ? 1 : -1;
    }

    slot: "screenshot"
    style: "nothing"
    everywhere: true
    lingers: true

    onOpened: root.drop()
    onUsableChanged: {
        root.hold(root.usable);
        root.drop();
    }
    Component.onDestruction: {
        if (root.usable)
            root.hold(false);
    }

    Skin {
        tokens: root.tokens
        services: root.services
    }

    Connections {
        target: root.services?.capture ?? null

        function onTaken(file: string, area: rect, edit: bool): void {
            const x = area.x + area.width / 2 - root.screen.x;
            const y = area.y + area.height / 2 - root.screen.y;
            if (!root.usable || x < 0 || y < 0 || x >= root.screen.width || y >= root.screen.height)
                return;
            root.shot = "";
            root.shotArea = Qt.rect(area.x - root.screen.x, area.y - root.screen.y, area.width, area.height);
            root.editing = edit;
            root.shot = file;
        }
    }

    content: Item {
        id: stage

        property real shown: 0

        Component.onCompleted: stage.shown = Qt.binding(() => root.open ? 1 : 0)
        onShownChanged: {
            if (stage.shown === 0)
                root.gone();
        }

        Behavior on shown {
            NumberAnimation {
                duration: Theme.t
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.glide
            }
        }

        Aim {
            screen: root.screen
            services: root.services
            t: stage.shown
            onCancelled: root.close()
            onFired: (seconds, action) => root.closeAndRun(seconds, action)
        }
    }

    LazyLoader {
        active: root.shot !== "" && !root.editing

        component: Fired {
            screen: root.screen
            services: root.services
            shot: root.shot
            area: root.shotArea
            surfaceNamespace: root.surfaceNamespace
            onEdit: root.editing = true
            onDone: root.shot = ""
        }
    }

    LazyLoader {
        active: root.shot !== "" && root.editing

        component: Editor {
            screen: root.screen
            services: root.services
            shot: root.shot
            ratioWidth: root.shotArea.width
            surfaceNamespace: root.surfaceNamespace
            onDone: root.drop()
        }
    }
}
