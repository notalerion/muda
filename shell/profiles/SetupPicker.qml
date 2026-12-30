// SPDX-License-Identifier: GPL-3.0-or-later
// The setups (services/setups.qml) as pictures: put one on, say which styles wear it, make, name and remove them.
// The Settings of every style load this one and give it their colours
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Column {
    id: root

    property var services: null
    property var tr: text => text
    property color fg: "#ffffff"
    property color sub: "#c0c0c0"
    property color tile: "#2b2b2b"
    property color line: "#3a3a3a"
    property color accent: "#4cc2ff"
    property string face: ""
    property real radius: 4

    readonly property var setups: root.services?.setups ?? null
    readonly property var worn: root.setups?.find(root.setups.current) ?? null
    readonly property color accentInk: root.accent.hslLightness > 0.55 ? "#101010" : "#ffffff"
    readonly property ShellScreen screen: Quickshell.screens.find(s => s.width > s.height) ?? Quickshell.screens[0] ?? null
    readonly property var themes: {
        const all = root.setups?.themes() ?? [], out = [["default", "Default"], ["windows", "Windows"], ["nothing", "Nothing"]];
        for (const t of all)
            if (t.state !== "broken" && !out.some(o => o[0] === t.name))
                out.push([t.name, String(t.label || t.name)]);
        return out;
    }
    property string leaving: "" // asked once more before it is removed

    spacing: 10
    topPadding: 6
    bottomPadding: 6

    component Words: Text {
        color: root.fg
        font.family: root.face
        font.pixelSize: 13
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    component Chip: Rectangle {
        id: chip

        property bool on: false
        property string text: ""

        signal picked()

        width: Math.min(word.implicitWidth + 20, 180)
        height: 26
        radius: Math.min(13, root.radius * 2)
        color: chip.on ? root.accent : over.containsMouse ? Qt.alpha(root.fg, 0.14) : Qt.alpha(root.fg, 0.07)
        border.width: chip.activeFocus ? 2 : 0
        border.color: root.fg
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: chip.text
        Accessible.checked: chip.on
        Keys.onReturnPressed: chip.picked()
        Keys.onSpacePressed: chip.picked()

        Words {
            id: word

            anchors.centerIn: parent
            width: Math.min(implicitWidth, chip.width - 16)
            font.pixelSize: 12
            color: chip.on ? root.accentInk : root.fg
            text: chip.text
        }
        MouseArea {
            id: over

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.picked()
        }
    }

    Words {
        width: root.width
        wrapMode: Text.Wrap
        color: root.sub
        text: root.tr("A setup keeps your widgets, wallpaper, colors, pointer and taskbar. Each theme wears one; what you change is kept in it.")
    }

    Grid {
        id: grid

        columns: Math.max(1, Math.floor((root.width + 10) / 250))
        spacing: 10

        Repeater {
            model: (root.setups?.list ?? []).map(s => s.id)

            delegate: Rectangle {
                id: card

                required property string modelData
                readonly property var setup: root.setups?.find(card.modelData) ?? null
                readonly property bool on: card.modelData === root.setups?.current
                readonly property string wall: card.setup?.kept.wallpaper?.screens?.[root.screen?.name ?? ""] || card.setup?.kept.wallpaper?.all || ""

                width: Math.floor((root.width - (grid.columns - 1) * 10) / grid.columns)
                height: inside.height + 20
                radius: root.radius
                color: root.tile
                border.width: card.on || card.activeFocus ? 2 : 1
                border.color: card.activeFocus ? root.fg : card.on ? root.accent : root.line
                activeFocusOnTab: true
                Accessible.role: Accessible.RadioButton
                Accessible.name: card.setup?.name ?? ""
                Accessible.checked: card.on
                Keys.onReturnPressed: root.setups.wear(card.modelData)
                Keys.onSpacePressed: root.setups.wear(card.modelData)

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.setups.wear(card.modelData)
                }

                Column {
                    id: inside

                    x: 10
                    y: 10
                    width: parent.width - 20
                    spacing: 8

                    // The wallpaper with the widgets where they lie
                    Rectangle {
                        id: view

                        readonly property real unit: view.width / Math.max(1, root.screen?.width ?? 1920)

                        width: parent.width
                        height: Math.round(width * (root.screen ? root.screen.height / root.screen.width : 0.5625))
                        color: Qt.alpha(root.fg, 0.08)
                        clip: true

                        Image {
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 480
                            source: {
                                const still = card.wall !== "" ? root.services?.wallpaper?.stillOf(card.wall) ?? "" : card.on ? root.services?.wallpaper?.currentStill ?? "" : "";
                                return still ? `file://${still}` : "";
                            }
                        }
                        Repeater {
                            model: (card.setup?.kept.widgets ?? []).filter(i => i.desktop?.screen === root.screen?.name && root.setups.engine?.info(i.id))

                            delegate: Rectangle {
                                id: spot

                                required property var modelData
                                readonly property size measure: root.setups.engine.measure(spot.modelData.id, spot.modelData.size)
                                readonly property real zoom: spot.modelData.desktop.zoom ?? 1
                                readonly property point at: root.setups.engine.spot(spot.modelData.desktop, spot.measure.width * spot.zoom, spot.measure.height * spot.zoom, Qt.size(root.screen.width, root.screen.height))

                                x: spot.at.x * view.unit
                                y: spot.at.y * view.unit
                                width: spot.measure.width * spot.zoom * view.unit
                                height: spot.measure.height * spot.zoom * view.unit
                                radius: 3
                                color: Qt.alpha("#101014", 0.62)
                                border.width: 1
                                border.color: Qt.alpha("#ffffff", 0.55)

                                Words {
                                    anchors.centerIn: parent
                                    width: parent.width - 4
                                    visible: parent.height > 12 && parent.width > 30
                                    horizontalAlignment: Text.AlignHCenter
                                    font.pixelSize: 9
                                    color: "#ffffff"
                                    text: root.setups.engine.tr(root.setups.engine.info(spot.modelData.id)?.name ?? "")
                                }
                            }
                        }
                    }

                    Item {
                        width: parent.width
                        height: 26

                        Words {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - (away.visible ? away.width + 8 : 0)
                            font.weight: Font.DemiBold
                            text: card.setup?.name ?? ""
                        }
                        Chip {
                            id: away

                            anchors.right: parent.right
                            visible: !card.on
                            text: root.leaving === card.modelData ? root.tr("Remove it?") : root.tr("Remove")
                            onPicked: {
                                if (root.leaving === card.modelData)
                                    root.setups.remove(card.modelData);
                                else
                                    root.leaving = card.modelData;
                            }
                        }
                    }

                    // Which styles wear it
                    Flow {
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: root.themes

                            delegate: Chip {
                                required property var modelData

                                text: modelData[1]
                                on: root.setups.worn[modelData[0]] === card.modelData
                                onPicked: root.setups.link(card.modelData, modelData[0])
                            }
                        }
                    }
                }
            }
        }
    }

    // The one on the screen
    Rectangle {
        width: root.width
        height: mine.height + 24
        radius: root.radius
        color: root.tile
        border.width: 1
        border.color: root.line

        Column {
            id: mine

            x: 12
            y: 12
            width: parent.width - 24
            spacing: 10

            Row {
                spacing: 8

                Rectangle {
                    width: Math.min(260, mine.width * 0.45)
                    height: 30
                    radius: Math.min(8, root.radius)
                    color: Qt.alpha(root.fg, 0.06)
                    border.width: 1
                    border.color: name.activeFocus ? root.accent : root.line

                    TextInput {
                        id: name

                        readonly property string is: root.worn?.name ?? ""

                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        maximumLength: 40
                        color: root.fg
                        selectionColor: root.accent
                        selectedTextColor: root.accentInk
                        font.family: root.face
                        font.pixelSize: 13
                        Accessible.name: root.tr("Name")
                        onIsChanged: name.text = name.is
                        onEditingFinished: root.setups?.rename(root.setups.current, name.text)
                        Component.onCompleted: name.text = name.is
                    }
                }
                Chip {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.tr("New setup from this one")
                    onPicked: root.setups?.create("")
                }
                Chip {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.tr("Arrange widgets")
                    onPicked: root.setups?.engine?.arrange(true)
                }
            }

            Flow {
                width: parent.width
                spacing: 6

                Words {
                    height: 26
                    rightPadding: 4
                    verticalAlignment: Text.AlignVCenter
                    color: root.sub
                    text: root.tr("It keeps")
                }
                Repeater {
                    model: root.setups?.parts ?? []

                    delegate: Chip {
                        required property string modelData

                        text: root.setups.partNames[modelData]
                        on: root.worn?.parts.includes(modelData) ?? false
                        onPicked: root.setups.setPart(root.setups.current, modelData, !on)
                    }
                }
            }
        }
    }
}
