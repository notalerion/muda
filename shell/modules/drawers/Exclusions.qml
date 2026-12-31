pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Components
import Caelestia.Config
import qs.services
import qs.modules.bar as Bar

Scope {
    id: root

    required property ShellScreen screen
    required property Bar.BarWrapper bar

    Component.onCompleted: Hypr.extras.registerLayerRule({
        match: {
            namespace: "caelestia-border-exclusion"
        },
        no_anim: true
    })

    Edge {
        edge: Qt.LeftEdge
        zone: root.bar.exclusiveZone
        onZoneChanged: Hypr.roomChanged()
    }

    Edge {
        edge: Qt.TopEdge
    }

    Edge {
        edge: Qt.RightEdge
    }

    Edge {
        edge: Qt.BottomEdge
    }

    component Edge: ExclusionZone {
        screen: root.screen?.name ?? ""
        name: "caelestia-border-exclusion"
        zone: root.bar.Config.border.thickness
    }
}
