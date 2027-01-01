pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import Caelestia.Scheme
import Caelestia.Services
import qs.components
import qs.components.containers
import qs.components.widgets
import qs.services
import qs.modules.nexus

Variants {
    id: bgRoot

    property bool wallpaperOnly: false

    model: Screens.screens.filter(s => GlobalConfig.forScreen(s.name).background.enabled)

    StyledWindow {
        id: win

        required property ShellScreen modelData
        property string rememberedName: ""
        readonly property string screenName: win.modelData?.name || win.rememberedName
        property bool covered: false
        readonly property Component styleCover: win.screenName ? SettingsKit.services?.wallpaper?.covers?.[win.screenName] ?? null : null

        onScreenNameChanged: {
            if (win.modelData?.name)
                win.rememberedName = win.modelData.name;
        }

        Binding {
            target: win
            property: "covered"
            value: Hypr.isCovered(Hypr.monitorFor(win.screen))
            when: !Hypr.windowLeaving
            restoreMode: Binding.RestoreNone
        }

        screen: modelData
        name: "background"
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: contentItem.Config.background.wallpaperEnabled ? WlrLayer.Background : WlrLayer.Bottom
        color: contentItem.Config.background.wallpaperEnabled ? "black" : "transparent"
        surfaceFormat.opaque: contentItem.Config.background.wallpaperEnabled
        WlrLayershell.keyboardFocus: widgetRoom.keyboard || styleRoom.keyboard

        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true

        ShellState.ComponentRef {
            screen: win.screen
            slot: "background"
            component: win
        }

        MouseArea {
            anchors.fill: parent
            enabled: !bgRoot.wallpaperOnly && !SettingsKit.services?.files?.view("").showIcons
            acceptedButtons: Qt.RightButton
            onClicked: mouse => {
                menu.at = Qt.point(mouse.x, mouse.y);
                if (menu.item)
                    menu.item.open();
                else
                    menu.asked = true;
            }
        }

        OpenedPart {
            id: menu

            property point at

            asked: false
            file: Qt.resolvedUrl("DesktopMenu.qml")
            given: ({ place: menu, screen: win.modelData })
        }

        Item {
            id: behindClock

            anchors.fill: parent

            Loader {
                id: wallpaper

                asynchronous: true

                anchors.fill: parent
                active: Config.background.wallpaperEnabled

                sourceComponent: WallpaperImpl {
                    id: picture

                    function tell(): void {
                        if (win.screenName)
                            SettingsKit.services?.wallpaper?.awaitPicture(win.screenName, !picture.arrived);
                    }

                    onArrivedChanged: picture.tell()
                    Component.onDestruction: {
                        if (win.screenName)
                            SettingsKit.services?.wallpaper?.awaitPicture(win.screenName, false);
                    }

                    screenName: win.screenName
                    source: {
                        Wallpapers.current;
                        Wallpapers.screenWallpapers;
                        const w = win.modelData?.width ?? 0;
                        const h = win.modelData?.height ?? 0;
                        return w > 0 ? DayNight.pick(Wallpapers.wallpaperForScreen(win.screenName), h > w) : "";
                    }
                    playing: {
                        // A film takes far more than all the rest together
                        if (SessionManager.locked || Films.rest)
                            return false;

                        return !win.covered && !win.styleCover;
                    }
                }
            }

            Loader {
                anchors.fill: parent
                sourceComponent: win.styleCover
            }
        }

        OpenedPart {
            id: clockLoader

            asynchronous: true
            file: Qt.resolvedUrl("DesktopClock.qml")
            given: ({ wallpaper: behindClock, place: clockLoader })
            asked: !bgRoot.wallpaperOnly && Config.background.desktopClock.enabled

            readonly property string place: Config.background.desktopClock.position
            readonly property real margin: Tokens.padding.extraLargeIncreased
            readonly property real besideBar: Tokens.sizes.bar.innerWidth + Math.max(Tokens.padding.small, Config.border.thickness)
            property real across: place.endsWith("-left") ? 0 : place.endsWith("-center") ? 0.5 : 1
            property real down: place.startsWith("top-") ? 0 : place.startsWith("middle-") ? 0.5 : 1

            x: margin + across * (parent.width - width - 2 * margin) + Math.max(0, 1 - 2 * across) * besideBar
            y: margin + down * (parent.height - height - 2 * margin)

            Behavior on across {
                Anim {}
            }

            Behavior on down {
                Anim {}
            }
        }

        Item {
            id: styleRoom

            readonly property var service: SettingsKit.services?.wallpaper ?? null
            readonly property string screenName: win.screenName
            readonly property Item above: widgetRoom
            readonly property var taken: Hypr.monitorFor(win.screen)?.lastIpcObject?.reserved ?? [0, 0, 0, 0]
            readonly property int keyboard: styleRoom.children[styleRoom.children.length - 1]?.keyboard ?? WlrKeyboardFocus.None

            anchors {
                fill: parent
                leftMargin: styleRoom.taken[0]
                topMargin: styleRoom.taken[1]
                rightMargin: styleRoom.taken[2]
                bottomMargin: styleRoom.taken[3]
            }

            onServiceChanged: styleRoom.service?.lendRoom(styleRoom.screenName, styleRoom, true)
            Component.onCompleted: styleRoom.service?.lendRoom(styleRoom.screenName, styleRoom, true)
            Component.onDestruction: styleRoom.service?.lendRoom(styleRoom.screenName, styleRoom, false)
        }

        Item {
            id: widgetRoom

            readonly property int keyboard: widgetRoom.children[widgetRoom.children.length - 1]?.keyboard ?? WlrKeyboardFocus.None

            anchors.fill: parent
        }
    }
}
