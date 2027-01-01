// From: RegionSelectOverlay.qml, its windows
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.services

Scope {
    id: scope

    required property var overlay

    readonly property RegionState rState: RegionState {
        onCancelled: scope.overlay.cancelled()
    }

    Connections {
        function onOpenChanged(): void {
            if (scope.overlay.open)
                scope.rState.clear();
        }

        target: scope.overlay
    }

    Variants {
        model: Screens.screens

        OverlayWindow {
            id: win

            name: "region-select-overlay"
            open: scope.overlay.open

            RegionSelectSurface {
                anchors.fill: parent
                rState: scope.rState
                screen: win.modelData
                contentOpacity: scope.overlay.contentOpacity
                onSelected: region => scope.overlay.selected(region)
                Component.onCompleted: open = Qt.binding(() => scope.overlay.open)
            }
        }
    }
}
