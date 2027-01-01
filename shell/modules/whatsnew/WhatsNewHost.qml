// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

CornerCard {
    id: root

    readonly property var service: SettingsKit.services?.whatsNew ?? null

    wanted: root.service?.open ?? false
    overWindows: root.service?.asked ?? false
    crossed: true
    name: "muda-whats-new"
    title: Tr.tr("What is new")
    onClosed: root.service.close()

    body: Column {
        id: points

        spacing: 16

        Repeater {
            model: root.service?.points ?? []

            Item {
                id: point

                required property var modelData

                width: points.width
                height: words.height

                LookIcon {
                    y: 2
                    name: point.modelData.icon ?? "auto_awesome"
                    color: Look.nothing ? Look.fg : Look.accent
                    size: 20
                }
                Column {
                    id: words

                    x: 36
                    width: parent.width - 36
                    spacing: 4

                    LookText {
                        width: parent.width
                        text: Tr.tr(point.modelData.title)
                        font.weight: Font.DemiBold
                    }
                    LookText {
                        width: parent.width
                        visible: text !== ""
                        soft: true
                        text: Tr.tr(point.modelData.text ?? "")
                    }
                    Item {
                        width: 1
                        height: 4
                    }
                    LookButton {
                        text: Tr.tr(point.modelData.button ?? "Open")
                        onClicked: root.service.follow(point.modelData)
                    }
                }
            }
        }
    }
}
