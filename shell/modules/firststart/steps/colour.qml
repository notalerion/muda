// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets
import Caelestia.I18n
import Caelestia.Scheme
import qs.modules.firststart
import qs.modules.look
import qs.modules.nexus
import qs.services
import qs.utils

Column {
    id: page

    required property FirstStart start
    readonly property var accent: page.start.all.accent
    readonly property bool styled: page.start.styles.activeProfile !== ""
    readonly property var walls: page.start.all.wallpaper
    readonly property var pictures: {
        const there = (page.walls?.collection ?? []).filter(w => w.isImage && (page.start.online || !w.offered));
        const some = (group, most) => there.filter(w => w.category === group).slice(0, most);
        return [...some("Landscapes", 6), ...some("Arcane", 1), ...some("Anime", 1)];
    }
    readonly property int dotSize: (SettingsKit.kit?.accentColors ?? []).length > 12 ? 36 : 44

    spacing: 14

    Row {
        width: parent.width
        spacing: 14

        Repeater {
            model: [{ mode: "dark", text: Tr.tr("Dark") }, { mode: "light", text: Tr.tr("Light") }]

            LookRow {
                required property var modelData

                width: (parent.width - 14) / 2
                title: modelData.text
                chosen: (modelData.mode === "dark") === Look.dark
                onClicked: page.styled ? page.start.styles.setMode(modelData.mode) : Colours.setMode(modelData.mode === "light" ? ColoursImpl.Light : ColoursImpl.Dark)
            }
        }
    }
    LookRow {
        visible: !page.styled
        width: parent.width
        title: Tr.tr("Colors from the wallpaper")
        sub: Tr.tr("This style makes its colors from your picture")
        chosen: true
    }
    LookText {
        visible: page.styled
        text: Tr.tr("Accent color")
    }
    Flow {
        visible: page.styled
        width: parent.width
        spacing: 10

        Repeater {
            model: SettingsKit.kit?.accentColors ?? []

            LookChoice {
                id: dot

                required property string modelData

                picked: Qt.colorEqual(dot.modelData, page.accent.value || "transparent")
                width: page.dotSize
                height: page.dotSize
                radius: Look.windows ? 4 : page.dotSize / 2
                color: dot.modelData
                border.width: dot.picked ? 3 : 0
                border.color: Look.fg
                onClicked: page.accent.pick(dot.modelData)

                LookRing {}

                LookIcon {
                    anchors.centerIn: parent
                    visible: dot.picked
                    name: "check"
                    color: dot.color.hslLightness > 0.6 ? "#000000" : "#ffffff"
                }
            }
        }
    }
    Item {
        width: parent.width
        height: allWalls.height

        LookText {
            anchors.verticalCenter: parent.verticalCenter
            text: page.walls?.trouble ? Tr.tr("The picture could not be downloaded") : Tr.tr("Wallpaper")
        }
        LookButton {
            id: allWalls

            anchors.right: parent.right
            plain: true
            text: Tr.tr("All")
            onClicked: Hypr.dispatch('hl.dsp.event("muda-shell>>toggle>>wallpaper")')
        }
    }
    Grid {
        visible: page.pictures.length > 0
        columns: 4
        spacing: 8

        Repeater {
            model: page.pictures

            LookChoice {
                id: wall

                required property var modelData
                readonly property bool coming: page.walls.coming.includes(wall.modelData.path)
                readonly property string still: page.walls.thumbOf(wall.modelData.path)

                picked: Wallpapers.current.endsWith(`/${wall.modelData.own[0]}`)
                width: (page.width - 24) / 4
                height: 72
                radius: Look.small
                color: Look.card
                Accessible.role: Accessible.Button
                Accessible.name: Tr.tr(wall.modelData.name)
                onClicked: {
                    if (!wall.picked && !wall.coming)
                        page.walls.setWallpaper(wall.modelData.path);
                }

                ClippingRectangle {
                    anchors.fill: parent
                    radius: wall.radius
                    color: "transparent"

                    Image {
                        anchors.fill: parent
                        source: Paths.address(wall.still)
                        sourceSize.width: 320
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        opacity: wall.coming ? 0.4 : wall.hovered ? 0.85 : 1
                    }
                }
                LookText {
                    anchors.centerIn: parent
                    visible: wall.coming
                    text: Tr.tr("Downloading...")
                    font.pixelSize: 12
                }
                Rectangle {
                    anchors.fill: parent
                    visible: wall.picked || wall.activeFocus
                    radius: wall.radius
                    color: "transparent"
                    border.width: 3
                    border.color: wall.activeFocus ? Look.fg : Look.button
                }
            }
        }
    }
}
