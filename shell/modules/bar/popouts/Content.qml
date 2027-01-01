pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services
import qs.modules.nexus

Item {
    id: root

    required property PopoutState popouts
    readonly property Popout currentPopout: content.children.find(c => c.shouldBeActive) ?? null
    readonly property Item current: currentPopout?.item ?? null

    readonly property var trayItems: SystemTray.items.values.filter(i => i.status !== Status.Passive && !GlobalConfig.bar.tray.hiddenIcons.includes(i.id))

    onTrayItemsChanged: {
        if (root.popouts.currentName === "traymenu" && !root.trayItems.includes(root.popouts.trayItem))
            root.popouts.hasCurrent = false;
    }

    implicitWidth: currentPopout ? currentPopout.implicitWidth + Tokens.padding.large * 2 : 0
    implicitHeight: currentPopout ? currentPopout.implicitHeight + Tokens.padding.large * 2 : 0

    Item {
        id: content

        anchors.fill: parent
        anchors.margins: Tokens.padding.large

        Popout {
            name: "activewindow"
            sourceComponent: ActiveWindow {
                popouts: root.popouts
            }
        }

        Popout {
            name: "network"
            sourceComponent: Network {
                popouts: root.popouts
                wired: Nmcli.wired
            }
        }

        Popout {
            name: "wirelesspassword"
            sourceComponent: WirelessPassword {
                popouts: root.popouts
            }
        }

        Popout {
            name: "bluetooth"
            sourceComponent: Bluetooth {
                popouts: root.popouts
            }
        }

        Popout {
            name: "clipboard"
            sourceComponent: StyledText {
                text: SettingsKit.services?.clipboard.paused ? Tr.tr("Clipboard history (paused)") : Tr.tr("Clipboard history")
            }
        }

        // What the icons without a panel of their own are
        Repeater {
            model: ["logo", "clock", "power", "focus", "quiet"]

            Popout {
                id: hint

                required property string modelData

                name: `hint-${modelData}`
                sourceComponent: StyledText {
                    text: hint.modelData === "focus" ? (SettingsKit.services?.notifications?.onBreak ? Tr.tr("Break") : Tr.tr("Focus session")) : hint.modelData === "clock" ? Time.format("dddd, d MMMM") : hint.modelData === "power" ? Tr.tr("Power") : hint.modelData === "quiet" ? SettingsKit.services?.notifications?.quietText ?? "" : Tr.tr("Programs")
                }
            }
        }

        Popout {
            name: "drives"
            sourceComponent: Drives {
                popouts: root.popouts
            }
        }

        Popout {
            name: root.popouts.currentName.startsWith("program-") ? root.popouts.currentName : "program-"
            sourceComponent: ProgramWindows {
                popouts: root.popouts
                program: SettingsKit.services?.taskbar?.programsOn(root.popouts.screenName).find(p => `program-${p.key}` === root.popouts.currentName) ?? null
            }
        }

        Popout {
            name: "phone"
            sourceComponent: Phone {
                popouts: root.popouts
            }
        }

        Popout {
            name: "security"
            sourceComponent: Security {
                popouts: root.popouts
            }
        }

        Popout {
            name: "battery"
            sourceComponent: Battery {}
        }

        Popout {
            name: "awake"
            sourceComponent: Awake {}
        }

        Popout {
            name: "audio"
            sourceComponent: AudioPopout {
                popouts: root.popouts
            }
        }

        Popout {
            name: "kblayout"
            sourceComponent: KbLayout {}
        }

        Popout {
            name: "lockstatus"
            sourceComponent: LockStatus {}
        }

        Repeater {
            model: ScriptModel {
                values: root.trayItems.filter(i => i.hasMenu)
            }

            Popout {
                id: trayMenu

                required property SystemTrayItem modelData

                name: root.popouts.trayItem === modelData ? "traymenu" : "traymenu of another"
                sourceComponent: trayMenuComp

                Connections {
                    function onHasCurrentChanged(): void {
                        if (root.popouts.hasCurrent && trayMenu.shouldBeActive) {
                            trayMenu.sourceComponent = null;
                            trayMenu.sourceComponent = trayMenuComp;
                        }
                    }

                    target: root.popouts
                }

                Component {
                    id: trayMenuComp

                    TrayMenu {
                        popouts: root.popouts
                        trayItem: trayMenu.modelData.menu // qmllint disable incompatible-type
                    }
                }
            }
        }
    }

    component Popout: Loader {
        id: popout

        required property string name
        readonly property bool shouldBeActive: root.popouts.currentName === name
        property bool ready: true

        anchors.centerIn: parent

        opacity: 0
        active: false

        states: State {
            name: "active"
            when: popout.shouldBeActive

            PropertyChanges {
                popout.active: true
                popout.opacity: 1
            }
        }

        transitions: [
            Transition {
                from: "active"
                to: ""

                SequentialAnimation {
                    Anim {
                        property: "opacity"
                        type: Anim.DefaultEffects
                    }
                    PropertyAction {
                        property: "active"
                    }
                }
            },
            Transition {
                from: ""
                to: "active"

                SequentialAnimation {
                    PropertyAction {
                        property: "active"
                    }
                    Anim {
                        property: "opacity"
                        type: Anim.SlowEffects
                    }
                }
            }
        ]
    }
}
