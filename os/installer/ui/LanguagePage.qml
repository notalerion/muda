// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick
import "places.js" as Places

Column {
    required property var app

    spacing: 10

    Repeater {
        model: app.choosing ? [] : [["en", "English", "United States, United Kingdom, Ireland…"], ["es", "Español", "España, Latinoamérica"], ["pt", "Português", "Portugal, Brasil"], ["de", "Deutsch", "Deutschland, Österreich, Schweiz"]]

        Choice {
            required property var modelData

            title: modelData[1]
            text: modelData[2]
            chosen: T.lang === modelData[0]
            onPicked: T.lang = modelData[0]
        }
    }
    Repeater {
        model: app.choosing ? [] : [["keyboard", "Keyboard"], ["zone", "Time"]]

        Item {
            id: row

            required property var modelData

            width: parent.width
            height: 34

            Words {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                text: T.tr(row.modelData[1])
                color: "#a5a5aa"
            }
            Words {
                x: 150
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData[0] === "zone" ? Places.zones.find(z => z.value === app.timezone)?.name ?? app.timezone : app.keyboardName
            }
            Link {
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                text: T.tr("Change")
                color: "#c4c4c8"
                onClicked: app.choosing = row.modelData[0]
            }
        }
    }
    Loader {
        active: app.choosing !== ""
        visible: active
        width: parent.width
        sourceComponent: Column {
            spacing: 14

            Search {
                label: T.tr(app.choosing === "zone" ? "Search the nearest big city" : "Search your keyboard")
                entries: app.choosing === "zone" ? Places.zones : Places.keyboards
                at: app.choosing === "zone" ? app.timezone : app.keyboard
                onPicked: value => {
                    if (app.choosing === "keyboard") {
                        app.pickedKeyboard = value;
                        return;
                    }
                    app.pickedZone = value;
                    app.choosing = "";
                }
            }
            Field {
                visible: app.choosing === "keyboard"
                label: T.tr("Try it here: accents, @ and the signs of your password")
                hint: app.keyboardName
            }
        }
    }
}
