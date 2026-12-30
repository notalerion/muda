// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

// Settings: open again after signing in, sets, and the first start once more. The same in every style
Column {
    id: root

    readonly property var again: SettingsKit.services.openAgain

    spacing: 6

    LookText {
        text: Tr.tr("Open again after signing in what was open")
    }
    Repeater {
        model: [
            { id: "off", title: Tr.tr("No"), sub: Tr.tr("Nothing is remembered") },
            { id: "ask", title: Tr.tr("Ask me"), sub: Tr.tr("A question after signing in") },
            { id: "always", title: Tr.tr("Always"), sub: Tr.tr("On the same screen, desktop and place") }
        ]

        LookRow {
            required property var modelData

            width: root.width
            title: modelData.title
            sub: modelData.sub
            chosen: root.again.mode === modelData.id
            onClicked: root.again.setMode(modelData.id)
        }
    }
    LookText {
        width: parent.width
        soft: true
        font.pixelSize: Look.subText
        text: Tr.tr("Programs come back with what they keep themselves, such as tabs. Terminals come back in their folder.")
    }
    LookText {
        topPadding: 14
        text: Tr.tr("Sets")
    }
    LookText {
        width: parent.width
        soft: true
        font.pixelSize: Look.subText
        text: Tr.tr("Programs, places, style and quiet by one click, for Study, Work or Game.")
    }
    Repeater {
        model: root.again.sets

        Column {
            id: set

            required property var modelData

            width: root.width
            spacing: 4

            LookRow {
                width: parent.width
                icon: "apps"
                title: set.modelData.name
                sub: [...new Set(set.modelData.windows.map(w => w.class.split(".").pop()))].join(", ")

                LookButton {
                    text: Tr.tr("Remove")
                    plain: true
                    onClicked: root.again.removeSet(set.modelData.name)
                }
                LookButton {
                    text: Tr.tr("Open")
                    primary: true
                    onClicked: root.again.startSet(set.modelData.name)
                }
            }
            Row {
                spacing: 6

                LookButton {
                    text: Tr.tr("Do not disturb")
                    primary: Boolean(set.modelData.dnd)
                    onClicked: root.again.changeSet(set.modelData.name, { dnd: !set.modelData.dnd })
                }
                LookButton {
                    text: Tr.tr("Game mode")
                    primary: Boolean(set.modelData.gameMode)
                    onClicked: root.again.changeSet(set.modelData.name, { gameMode: !set.modelData.gameMode })
                }
                LookButton {
                    text: Tr.tr("Style: %1").arg(set.modelData.style === "none" ? "Caelestia" : set.modelData.style || Tr.tr("as it is"))
                    onClicked: root.again.changeSet(set.modelData.name, { style: set.modelData.style ? "" : root.again.style })
                }
            }
        }
    }
    Row {
        spacing: 8

        LookField {
            id: name

            hint: Tr.tr("Name of a new set")
            onAccepted: keep.clicked()
        }
        LookButton {
            id: keep

            anchors.verticalCenter: parent.verticalCenter
            enabled: name.text.trim() !== ""
            text: Tr.tr("Keep what is open now")
            onClicked: {
                root.again.keepSet(name.text);
                name.text = "";
            }
        }
    }
    LookText {
        visible: text !== ""
        width: parent.width
        color: Look.bad
        text: root.again.error
    }
    LookText {
        topPadding: 14
        text: Tr.tr("First start")
    }
    LookButton {
        text: Tr.tr("Ask the questions again")
        onClicked: SettingsKit.services.firstStart.show()
    }
}
