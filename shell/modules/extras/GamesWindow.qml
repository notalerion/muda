// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Caelestia.I18n
import qs.modules.look
import qs.pieces

// All games as covers; one press plays. Windows: the Xbox app. Nothing: grey until the mouse is there
Item {
    id: root

    required property var games
    property bool adding: false
    property var chosen: null
    readonly property var shown: Find.find(root.games.list, find.text, g => g.title)

    signal done

    focus: true
    Keys.onEscapePressed: {
        if (root.adding)
            root.adding = false;
        else
            root.done();
    }
    onAddingChanged: {
        if (!root.adding)
            root.forceActiveFocus();
    }

    LookText {
        id: title

        x: 32
        y: 28
        text: Tr.tr("Games")
        font.family: Look.titleFont
        font.pixelSize: Look.title
        font.weight: Look.nothing ? Font.Black : Font.DemiBold
    }
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 64
        anchors.verticalCenter: title.verticalCenter
        spacing: 8

        LookField {
            id: find

            icon: "search"
            hint: Tr.tr("Find a game")
        }
        LookButton {
            anchors.verticalCenter: parent.verticalCenter
            text: Tr.tr("Add")
            onClicked: root.adding = !root.adding
        }
    }
    Row {
        id: adder

        visible: root.adding
        x: 32
        anchors.top: title.bottom
        anchors.topMargin: 16
        spacing: 8

        LookField {
            id: name

            hint: Tr.tr("Name")
        }
        LookField {
            id: program

            implicitWidth: 420
            hint: Tr.tr("Program, such as /home/me/game/start.sh")
        }
        LookButton {
            anchors.verticalCenter: parent.verticalCenter
            primary: true
            text: Tr.tr("Add")
            onClicked: {
                root.games.add(name.text, program.text);
                name.text = program.text = "";
                root.adding = false;
            }
        }
    }
    GridView {
        id: grid

        readonly property int columns: Math.max(2, Math.floor(width / 180))

        anchors {
            fill: parent
            leftMargin: 32
            rightMargin: 20
            topMargin: root.adding ? 150 : 96
            bottomMargin: note.visible ? 56 : 16
        }
        clip: true
        cellWidth: Math.floor(width / columns)
        cellHeight: Math.round((cellWidth - 12) * 1.5) + 46
        model: root.shown

        delegate: Item {
            id: cell

            required property var modelData

            width: grid.cellWidth
            height: grid.cellHeight

            Rectangle {
                id: cover

                width: parent.width - 12
                height: Math.round(width * 1.5)
                radius: Look.small
                color: over.hovered ? Look.cardHover : Look.card
                border.width: 1
                border.color: over.hovered ? Look.button : Look.line
                scale: over.hovered && !Look.nothing ? 1.02 : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: Look.quick
                    }
                }
                Image {
                    id: art

                    anchors.fill: parent
                    anchors.margins: 1
                    source: cell.modelData.cover ? `file://${cell.modelData.cover.split("/").map(encodeURIComponent).join("/")}` : ""
                    sourceSize: Qt.size(400, 600)
                    cache: false
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    layer.enabled: Look.nothing && !over.hovered
                    layer.effect: MultiEffect {
                        saturation: -1
                    }
                }
                Image {
                    readonly property string mark: cell.modelData.icon

                    visible: art.status !== Image.Ready
                    anchors.centerIn: parent
                    width: 72
                    height: 72
                    sourceSize: Qt.size(144, 144)
                    cache: false
                    source: !mark ? "" : mark.startsWith("/") ? `file://${mark}` : Quickshell.iconPath(mark, true)
                }
                LookIcon {
                    visible: art.status !== Image.Ready && !cell.modelData.icon
                    anchors.centerIn: parent
                    name: "games"
                    color: Look.subfg
                    size: 56
                }
                HoverHandler {
                    id: over
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.games.play(cell.modelData)
                }
                LookButton {
                    visible: over.hovered
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 6
                    implicitWidth: 32
                    icon: "close"
                    onClicked: root.games.remove(cell.modelData)
                }
                LookButton {
                    visible: over.hovered
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.margins: 6
                    implicitWidth: 32
                    icon: "settings"
                    onClicked: root.chosen = cell.modelData
                }
            }
            LookText {
                anchors.top: cover.bottom
                anchors.topMargin: 6
                width: cover.width
                text: cell.modelData.title
                maximumLineCount: 1
                elide: Text.ElideRight
            }
            LookText {
                anchors.top: cover.bottom
                anchors.topMargin: 24
                width: cover.width
                soft: true
                font.family: Look.smallFont
                font.pixelSize: 11
                maximumLineCount: 1
                elide: Text.ElideRight
                text: cell.modelData.source === "own" ? Tr.tr("Added by you") : cell.modelData.source === "Menu" ? Tr.tr("On this computer") : cell.modelData.source
            }
        }
    }
    LookText {
        visible: root.shown.length === 0
        anchors.centerIn: parent
        soft: true
        text: root.games.loading ? Tr.tr("Looking for games...") : Tr.tr("No games found")
    }
    LookText {
        id: note

        visible: !root.games.detector
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
        x: 32
        width: parent.width - 64
        soft: true
        font.pixelSize: 12
        text: Tr.tr("Steam, Epic, GOG, Lutris and Minecraft are read by the program %1 from the AUR, which is not installed.").arg("rusty-game-detector")
    }
    GameChoices {
        anchors.fill: parent
        games: root.games
        game: root.chosen
        onClosed: {
            root.chosen = null;
            root.forceActiveFocus();
        }
    }
}
