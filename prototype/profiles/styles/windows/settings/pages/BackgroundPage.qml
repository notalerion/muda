// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var wall: root.services?.wallpaper ?? null
    readonly property var screens: root.sys?.screens ?? []
    // "" is every screen
    property string screen: ""
    readonly property string now: (root.screen !== "" ? root.wall?.forScreen(root.screen) : root.wall?.current) ?? ""
    readonly property var pictures: root.wall?.entries ?? []
    readonly property var groups: [...new Set(root.pictures.map(e => e.category ?? ""))].sort()
    readonly property int columns: root.narrow ? 3 : 5

    function put(path: string): void {
        if (root.screen !== "")
            root.wall.setWallpaper(path, root.screen);
        else
            root.wall.wearEverywhere(path);
    }

    Card {
        page: root

        Row {
            width: parent.width
            spacing: 24

            Rectangle {
                id: shot

                readonly property var one: root.screens.find(s => s.name === (root.screen || root.services?.displays?.main)) ?? root.screens[0] ?? null
                readonly property real shape: shot.one ? shot.one.shownWidth / shot.one.shownHeight : 16 / 9

                height: 170
                width: Math.min(root.width * 0.5, Math.round(height * shape))
                radius: 8
                color: "#000000"

                Image {
                    anchors.fill: parent
                    anchors.margins: 4
                    source: root.now !== "" ? "file://" + root.wall.stillOf(root.now) : ""
                    sourceSize.height: 340
                    cache: false
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - shot.width - 24
                spacing: 4

                Label {
                    page: root
                    width: parent.width
                    text: root.tr("Personalize your background")
                    font.weight: Font.DemiBold
                }
                Label {
                    page: root
                    width: parent.width
                    text: root.now.split("/").pop()
                    soft: true
                }
            }
        }
    }
    ComboRow {
        page: root
        visible: root.screens.length > 1
        icon: "monitor"
        title: root.tr("Choose a display")
        sub: root.tr("Each display can have its own picture")
        value: root.screen
        choices: [
            {
                text: root.tr("All displays"),
                value: ""
            },
            ...root.screens.map((s, i) => ({
                        text: `${i + 1}: ${s.model || s.name}`,
                        value: s.name
                    }))
        ]
        onPicked: v => root.screen = v
    }
    LinkRow {
        page: root
        visible: root.screen !== "" && Boolean(root.wall?.hasScreenOverride(root.screen))
        icon: "refresh"
        title: root.tr("Use the picture of all displays here")
        onOpened: root.wall.clearScreen(root.screen)
    }
    ButtonRow {
        page: root
        icon: "wallpaper"
        title: root.tr("Choose a photo")
        sub: root.tr("Any picture on this PC")
        button: root.tr("Browse photos")
        onPressed: root.wall?.browse(root.screen)
    }
    ButtonRow {
        page: root
        icon: "wallpaper"
        title: root.tr("Position of the picture")
        sub: root.tr("Drag it on each display to the part you want to see")
        button: root.tr("Adjust")
        onPressed: root.wall.adjust()
    }

    ButtonRow {
        page: root
        visible: (root.wall?.offered.length ?? 0) > 0
        icon: "wallpaper"
        title: root.wall?.trouble ? root.tr("The wallpaper could not be downloaded") : root.tr("Wallpapers of Muda")
        sub: root.wall?.trouble ? root.tr("Check the connection and choose it again") : root.tr("A click downloads one and puts it on. All of them: %1 MB").arg(Math.ceil((root.wall?.offeredSize ?? 0) / 1e6))
        button: root.wall?.coming.length > 0 ? root.tr("Downloading…") : root.tr("Download all")
        ready: root.wall?.coming.length === 0
        onPressed: root.wall.fetchAll()
    }
    Label {
        page: root
        visible: root.pictures.length === 0
        topPadding: 12
        text: root.tr("Pictures in Pictures/Wallpapers show up here")
        soft: true
    }
    Repeater {
        model: root.groups

        Column {
            id: group

            required property string modelData
            readonly property var all: root.pictures.filter(e => (e.category ?? "") === group.modelData)
            property int shown: root.columns * 3

            width: root.width
            spacing: 8

            Heading {
                page: root
                text: group.modelData ? group.modelData.charAt(0).toUpperCase() + group.modelData.slice(1) : root.tr("Pictures")
            }
            Grid {
                id: grid

                width: parent.width
                columns: root.columns
                spacing: 8

                Repeater {
                    model: group.all.slice(0, group.shown)

                    PictureTile {
                        id: tile

                        required property var modelData

                        page: root
                        width: (grid.width - grid.spacing * (root.columns - 1)) / root.columns
                        path: tile.modelData.path
                        name: tile.modelData.offered || tile.modelData.preview ? root.tr(tile.modelData.name) : ""
                        away: tile.modelData.offered === true
                        selected: tile.modelData.path === root.now
                        onClicked: root.put(tile.modelData.path)
                    }
                }
            }
            PushButton {
                page: root
                visible: group.all.length > group.shown
                text: root.tr("Show more")
                onClicked: group.shown += root.columns * 6
            }
        }
    }
}
