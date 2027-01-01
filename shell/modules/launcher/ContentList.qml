pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.utils

Item {
    id: root

    required property var content
    required property ScreenState screenState
    required property var panels
    required property real maxHeight
    required property SearchBar search
    required property int padding
    required property int rounding

    readonly property bool showWallpapers: search.text.startsWith(`${GlobalConfig.launcher.actionPrefix}wallpaper `)
    readonly property var currentList: showWallpapers ? wallpaperList.item : appList.item // Can be either ListView or PathView, so can't type properly
    property bool showingWallpapers: showWallpapers

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom

    clip: true
    implicitWidth: showingWallpapers ? Math.max(Tokens.sizes.launcher.itemWidth * 1.2, wallpaperList.implicitWidth) : Tokens.sizes.launcher.itemWidth
    implicitHeight: showingWallpapers ? Tokens.sizes.launcher.wallpaperHeight : Math.min(maxHeight, picksRoom.height + (appList.implicitHeight > 0 ? appList.implicitHeight : empty.implicitHeight))

    Behavior on showingWallpapers {
        SequentialAnimation {
            Anim {
                target: root
                property: "opacity"
                from: 1
                to: 0
                type: Anim.DefaultEffects
            }
            PropertyAction {}
            Anim {
                target: root
                property: "opacity"
                from: 0
                to: 1
                type: Anim.DefaultEffects
            }
        }
    }

    Item {
        id: picksRoom

        readonly property AppList list: appList.item as AppList

        anchors.left: parent.left
        anchors.right: parent.right
        height: picks.active ? picks.implicitHeight + Tokens.spacing.small : 0

        Loader {
            id: picks

            active: Boolean(picksRoom.list?.hits.finding && picksRoom.list.hits.finder)
            sourceComponent: FilePicks {
                finder: picksRoom.list?.hits.finder ?? null
            }
        }
    }

    Loader {
        id: appList

        active: !root.showingWallpapers
        clip: true

        anchors.fill: parent
        anchors.topMargin: picksRoom.height

        sourceComponent: AppList {
            objectName: "launcherAppList"

            search: root.search
            screenState: root.screenState
        }
    }

    Loader {
        id: wallpaperList

        asynchronous: true
        active: root.showingWallpapers

        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter

        sourceComponent: WallpaperList {
            objectName: "launcherWallpaperList"

            search: root.search
            screenState: root.screenState
            panels: root.panels
            content: root.content
        }
    }

    Row {
        id: empty

        opacity: root.currentList?.count === 0 ? 1 : 0
        scale: root.currentList?.count === 0 ? 1 : 0.5

        spacing: Tokens.spacing.medium
        padding: Tokens.padding.large

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: picksRoom.height / 2

        MaterialIcon {
            text: root.showingWallpapers ? "wallpaper_slideshow" : "manage_search"
            color: Colours.palette.onSurfaceVariant
            fontStyle: Tokens.font.icon.extraLarge

            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter

            StyledText {
                text: root.showingWallpapers ? Tr.tr("No wallpapers found") : Tr.tr("No results")
                color: Colours.palette.onSurfaceVariant
                font: Tokens.font.body.builders.large.weight(Font.Medium).build()
            }

            StyledText {
                text: root.showingWallpapers && Wallpapers.model.entries.length === 0 ? Tr.tr("Try putting some wallpapers in %1").arg(Paths.shortenHome(LibConfig.wallpapersDir)) : Tr.tr("Try searching for something else")
                color: Colours.palette.onSurfaceVariant
                font: Tokens.font.body.medium
            }
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on scale {
            Anim {}
        }
    }

    Behavior on implicitWidth {
        enabled: root.screenState.launcher

        Anim {}
    }

    Behavior on implicitHeight {
        enabled: root.screenState.launcher

        Anim {}
    }
}
