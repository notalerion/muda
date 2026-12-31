// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// "Personalize your device": pictures to click, and light or dark
Card {
    id: root

    readonly property var wall: root.page?.services?.wallpaper ?? null
    readonly property string now: root.wall?.current ?? ""
    property string wornAtFirst: ""
    readonly property var pictures: {
        const all = (root.wall?.entries ?? []).filter(e => e.isImage !== false);
        const worn = e => e.path === root.wornAtFirst;
        const here = e => !worn(e) && !e.offered;
        const away = e => !worn(e) && e.offered;
        return [...all.filter(worn), ...all.filter(here), ...all.filter(away)].slice(0, 6);
    }
    readonly property int columns: root.width < 460 ? 3 : (root.width < 700 ? 3 : 6)

    pad: 16
    Component.onCompleted: root.wornAtFirst = root.now

    Column {
        width: parent.width
        spacing: 12

        Label {
            page: root.page
            visible: grid.visible
            width: parent.width
            text: root.page?.tr("Select a background to personalize your device") ?? ""
            font.weight: Font.DemiBold
        }

        Grid {
            id: grid

            width: parent.width
            columns: root.columns
            spacing: 8
            visible: root.pictures.length > 0

            Repeater {
                model: root.pictures

                PictureTile {
                    id: tile

                    required property var modelData

                    page: root.page
                    width: (grid.width - grid.spacing * (root.columns - 1)) / root.columns
                    path: tile.modelData.path
                    name: tile.modelData.offered || tile.modelData.preview ? root.page.tr(tile.modelData.name) : ""
                    away: tile.modelData.offered === true
                    selected: tile.modelData.path === root.now
                    onClicked: root.wall.setWallpaper(tile.modelData.path)
                }
            }
        }

        Item {
            width: parent.width
            height: 32

            Label {
                page: root.page
                anchors.verticalCenter: parent.verticalCenter
                text: root.page?.tr("Color mode") ?? ""
            }
            Row {
                anchors.right: parent.right
                spacing: 8

                PushButton {
                    page: root.page
                    text: root.page?.tr("Light") ?? ""
                    primary: !root.page.kit.dark
                    onClicked: root.page.services.profile.setMode("light")
                }
                PushButton {
                    page: root.page
                    text: root.page?.tr("Dark") ?? ""
                    primary: root.page.kit.dark
                    onClicked: root.page.services.profile.setMode("dark")
                }
            }
        }
    }
}
