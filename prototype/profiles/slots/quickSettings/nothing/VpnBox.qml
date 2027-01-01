// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Quick.qml
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/nothing/glyph"

Box {
    id: root

    readonly property var net: root.services.network

    Note {
        text: root.net.vpns.length > 0 ? `${root.tr("vpn")} · ${root.net.vpns.length}` : root.tr("no vpn yet. add one in settings")
    }

    Repeater {
        model: KeyedRows {
            objectProp: "key"
            rows: root.net.vpns
        }

        Column {
            id: way

            required property var modelData

            width: parent.width
            spacing: 4

            Line {
                enabled: !way.modelData.busy
                on: Boolean(way.modelData.connected)
                text: way.modelData.name
                note: way.modelData.busy ? root.tr("connecting") : way.modelData.connected ? root.tr("connected") : root.tr("off")
                onTapped: root.net.toggleVpn(way.modelData.index)
            }

            Note {
                px: 10
                text: String(way.modelData.error ?? "")
                color: Theme.fg
            }
        }
    }

    Wide {
        text: root.tr("vpn settings")
        onTapped: root.settingsRequested("network")
    }
}
