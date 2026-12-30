// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import Caelestia.Scheme
import qs.modules.look
import qs.services

// kind: told (the change), panel (behind the mark) or end (the last minute)
Rectangle {
    id: root

    property string kind: "told"
    readonly property bool panel: root.kind === "panel"
    readonly property bool end: root.kind === "end"
    // Calm at first; clearer only from five minutes on
    readonly property color tint: Reserve.urgent || root.end ? Look.bad : Look.nothing ? Look.fg : Look.windows ? (Look.dark ? "#ffb84d" : "#9d5d00") : Colours.palette.tertiary
    readonly property int pad: Look.windows ? 16 : 20

    signal closed
    signal more

    width: root.end ? 440 : root.panel ? 396 : 364
    height: content.height + 2 * root.pad
    radius: Look.windows ? 8 : Look.radius
    color: Look.windows ? (Look.dark ? "#2c2c2c" : "#f9f9f9") : Look.bg
    border.width: 1
    border.color: Look.windows ? (Look.dark ? "#454545" : "#d6d6d6") : Look.nothing ? Look.line : Colours.palette.outlineVariant

    MouseArea {
        anchors.fill: parent
        cursorShape: root.kind === "told" && !Look.windows ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (root.kind === "told")
                root.more();
        }
    }

    Column {
        id: content

        x: root.pad
        y: root.pad
        width: parent.width - 2 * root.pad
        spacing: Look.windows ? 8 : 10

        // Whose message it is; the red point of nothing
        Row {
            spacing: 8

            Rectangle {
                visible: Look.nothing
                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: 8
                radius: 4
                color: Look.bad
            }
            LookIcon {
                visible: !Look.nothing
                anchors.verticalCenter: parent.verticalCenter
                name: "battery_saver"
                color: root.tint
                size: 18
            }
            LookText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.end ? Tr.tr("Shutting down to protect your files") : Tr.tr("Backup power")
                font.family: Look.smallFont
                font.pixelSize: root.end ? Look.text + 1 : Look.text
                font.weight: Look.nothing ? Font.Normal : Font.DemiBold
            }
        }

        // The time is what counts now, no longer the percent
        LookText {
            visible: root.panel || root.end || Look.nothing
            text: root.end ? String(Math.max(0, Reserve.endsIn)) : Reserve.timeText || "..."
            color: Look.nothing && !root.end ? Look.fg : root.tint
            font.family: Look.titleFont
            font.pixelSize: root.end ? 56 : 40
            font.weight: Look.windows ? Font.DemiBold : Look.nothing ? Font.Black : Font.Medium
        }

        // What is left of it: dots in nothing, else one line
        Row {
            id: dots

            visible: root.panel && Look.nothing
            spacing: 4

            Repeater {
                model: dots.visible ? 20 : 0

                Rectangle {
                    required property int index

                    width: 12
                    height: 12
                    radius: 6
                    color: index >= Math.ceil(Reserve.part * 20) ? Look.cardHover : index === Math.ceil(Reserve.part * 20) - 1 ? Look.bad : Look.fg
                }
            }
        }
        Rectangle {
            visible: root.panel && !Look.nothing
            width: parent.width
            height: 4
            radius: 2
            color: Look.cardHover

            Rectangle {
                width: parent.width * Reserve.part
                height: parent.height
                radius: 2
                color: root.tint
            }
        }

        LookText {
            width: parent.width
            soft: !Look.windows || root.panel
            text: root.end ? Tr.tr("Save now. Programs are asked to close first. With the charger in, everything goes on.")
                : root.panel ? Tr.tr("The battery shows 0%. This is a part kept back for you to save your work. Plug in the charger and everything is as before.")
                : Reserve.timeText === "" ? Tr.tr("Save your work now, or plug in the charger.")
                : Look.nothing ? Tr.tr("to save your work.")
                : (Reserve.about ? Tr.tr("About %1 to save your work.") : Tr.tr("%1 to save your work.")).arg(Reserve.timeText)
        }

        LookText {
            visible: root.panel && Reserve.saving.length > 0
            width: parent.width
            soft: true
            font.family: Look.smallFont
            font.pixelSize: Look.subText
            text: Reserve.saving.join("  ·  ")
        }

        Row {
            visible: root.panel || root.end || Look.windows
            spacing: 8
            topPadding: 4

            LookButton {
                visible: root.kind === "told"
                text: Tr.tr("Show details")
                onClicked: root.more()
            }
            LookButton {
                visible: root.kind === "told"
                text: Tr.tr("Dismiss")
                onClicked: root.closed()
            }
            LookButton {
                visible: root.panel && Nmcli.wifiEnabled && !Reserve.wifiOff
                text: Reserve.wifiGain > 0 ? Tr.tr("Turn Wi-Fi off, +%1 min").arg(Reserve.wifiGain) : Tr.tr("Turn Wi-Fi off")
                onClicked: Reserve.turnWifiOff()
            }
            LookButton {
                visible: root.panel || root.end
                primary: root.end
                text: Tr.tr("Shut down now")
                onClicked: Reserve.shutDown()
            }
        }
    }
}
