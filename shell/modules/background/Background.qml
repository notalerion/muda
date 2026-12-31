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
        property bool covered: false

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

        IdleMonitor {
            id: nobody

            timeout: 180
            respectInhibitors: false // the screen stays on, the wallpaper needs not move
        }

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
                    menu.active = true;
            }
        }

        LazyLoader {
            id: menu

            property point at

            DesktopMenu {
                screen: win.modelData
                at: menu.at
                onDone: Qt.callLater(() => menu.active = false)
            }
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
                        SettingsKit.services?.wallpaper?.awaitPicture(win.modelData.name, !picture.arrived);
                    }

                    onArrivedChanged: picture.tell()
                    Component.onDestruction: SettingsKit.services?.wallpaper?.awaitPicture(win.modelData.name, false)

                    screenName: win.modelData.name
                    source: {
                        Wallpapers.current;
                        Wallpapers.screenWallpapers;
                        win.modelData.height; // turning the screen can change the picture
                        return DayNight.pick(Wallpapers.wallpaperForScreen(win.modelData.name), win.modelData.height > win.modelData.width);
                    }
                    playing: {
                        // A film takes far more than all the rest together
                        if (SessionManager.locked || nobody.isIdle || Power.onBattery || Saver.on)
                            return false;

                        return !win.covered;
                    }
                }
            }

            Loader {
                anchors.fill: parent
                sourceComponent: SettingsKit.services?.wallpaper?.covers?.[win.modelData.name] ?? null
            }

            Loader {
                asynchronous: true
                anchors.fill: parent
                active: !bgRoot.wallpaperOnly

                sourceComponent: Visualiser {
                    screen: win.modelData
                    wallpaper: wallpaper
                }
            }
        }

        Loader {
            id: clockLoader

            asynchronous: true
            active: !bgRoot.wallpaperOnly && Config.background.desktopClock.enabled

            anchors.margins: Tokens.padding.extraLargeIncreased
            anchors.leftMargin: Tokens.padding.extraLargeIncreased + Tokens.sizes.bar.innerWidth + Math.max(Tokens.padding.small, Config.border.thickness)

            state: Config.background.desktopClock.position
            states: [
                State {
                    name: "top-left"

                    AnchorChanges {
                        target: clockLoader
                        anchors.top: parent.top
                        anchors.left: parent.left
                    }
                },
                State {
                    name: "top-center"

                    AnchorChanges {
                        target: clockLoader
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                    }
                },
                State {
                    name: "top-right"

                    AnchorChanges {
                        target: clockLoader
                        anchors.top: parent.top
                        anchors.right: parent.right
                    }
                },
                State {
                    name: "middle-left"

                    AnchorChanges {
                        target: clockLoader
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                    }
                },
                State {
                    name: "middle-center"

                    AnchorChanges {
                        target: clockLoader
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.horizontalCenter: parent.horizontalCenter
                    }
                },
                State {
                    name: "middle-right"

                    AnchorChanges {
                        target: clockLoader
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right
                    }
                },
                State {
                    name: "bottom-left"

                    AnchorChanges {
                        target: clockLoader
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                    }
                },
                State {
                    name: "bottom-center"

                    AnchorChanges {
                        target: clockLoader
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                    }
                },
                State {
                    name: "bottom-right"

                    AnchorChanges {
                        target: clockLoader
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                    }
                }
            ]

            transitions: Transition {
                AnchorAnim {}
            }

            sourceComponent: DesktopClock {
                wallpaper: behindClock
                absX: clockLoader.x
                absY: clockLoader.y
            }
        }

        Item {
            id: styleRoom

            readonly property var service: SettingsKit.services?.wallpaper ?? null
            readonly property string screenName: win.modelData.name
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
