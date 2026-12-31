pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.services

OverlayLoader {
    id: root

    signal selected(region: rect)

    onSelected: open = false

    Scope {
        id: scope

        readonly property RegionState rState: RegionState {
            onCancelled: root.cancelled()
        }

        Connections {
            function onOpenChanged(): void {
                if (root.open)
                    scope.rState.clear();
            }

            target: root
        }

        Variants {
            model: Screens.screens

            OverlayWindow {
                id: win

                name: "region-select-overlay"
                open: root.open

                RegionSelectSurface {
                    anchors.fill: parent
                    rState: scope.rState
                    screen: win.modelData
                    contentOpacity: root.contentOpacity
                    onSelected: region => root.selected(region)
                    Component.onCompleted: open = Qt.binding(() => root.open)
                }
            }
        }
    }
}
