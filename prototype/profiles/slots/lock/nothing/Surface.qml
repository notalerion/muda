// SPDX-License-Identifier: GPL-3.0-or-later
// New: the services of the shell (LockPart.qml) for Gauge.qml, which is the look
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces
import "../../../styles/nothing/glyph"

LockPart {
    id: root

    // Clock and password on the main screen only; elsewhere nothing, until a key or a click there
    readonly property bool asks: root.onMain || gauge.used || gauge.hasError

    readonly property var facts: [
        `${root.tr("notifications")} · ${root.services.notifications?.count ?? 0}`,
        // Never the name of the network on a lock screen
        `${root.tr("network")} · ${root.services.network?.connected ? root.tr("online") : root.tr("offline")}`,
        ...(root.services.power?.hasBattery ? [`${root.tr("battery")} · ${root.reserve?.leftText ?? `${root.services.power.batteryPercent}%${root.services.power.charging ? "+" : ""}`}`] : []),
        `${root.tr("lock")} · ${root.busy ? root.tr("checking") : root.tr("ready")}`
    ]

    view: gauge
    implicitWidth: 1280
    implicitHeight: 800

    Skin {
        part: root
    }

    SystemClock {
        id: clock

        enabled: root.visible && root.asks && root.services.power?.screensOn !== false
        precision: SystemClock.Seconds
    }

    Gauge {
        id: gauge

        anchors.fill: parent
        focus: true
        look: Theme
        shown: root.asks
        tr: root.tr
        title: root.tr("locked")
        verb: root.tr("unlock")
        prompt: root.tr("enter to unlock")
        spaceWakes: true

        time: root.timeOf(clock.date)
        sixtieth: clock.date.getSeconds()
        date: root.locale.toString(root.services.clock.date, "ddd · d MMM")
        name: root.services.system.user || "user"
        busy: root.busy
        error: root.error
        keyWords: root.keyWords
        keyboard: root.services.layouts?.active?.mark ?? ""
        facts: root.facts
        dial: [root.weather ? `${root.weather.temp} ${root.weather.description || root.weather.city}`.trim() : ""]
        lamps: [["caps", root.services.system.capsLock === true], ["num", root.services.system.numLock === true]]
        power: root.session.offers(["suspend"])

        onEntered: password => root.sendIn(password)

        card: Rectangle {
            width: 400
            height: 124
            radius: Theme.corner(30)
            color: Theme.s1
            visible: root.song !== null

            Art {
                id: cover

                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 96
                height: 96
                step: 4
                url: root.song?.cover.startsWith("file:///") ? root.song.cover : ""
            }

            Column {
                anchors { left: cover.right; leftMargin: 18; right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }

                Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    text: root.song?.title ?? ""
                    font { family: Theme.ui; pixelSize: 17; weight: Font.DemiBold }
                    color: Theme.fg
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                    text: root.song?.artist ?? ""
                    font { family: Theme.ui; pixelSize: 13 }
                    color: Theme.grey
                }

                Item {
                    width: 1
                    height: 8
                }

                Controls {
                    size: 22
                    play: 42
                }
            }
        }
    }
}
