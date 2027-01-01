pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.services
import qs.utils
import qs.modules.bar.components.status
import qs.modules.nexus

StyledRect {
    id: root

    property color colour: Colours.palette.secondary
    readonly property alias items: iconColumn

    readonly property int spacing: Tokens.spacing.medium / 2
    readonly property int extraGap: root.firstPresent === -1 ? 0 : root.spacing
    readonly property var services: SettingsKit.services

    // Index of the first/last entry that isn't collapsed, for edge margin gating
    readonly property int firstPresent: {
        const values = model.values;
        for (let i = 0; i < values.length; i++)
            if (!collapsed(values[i]))
                return i;
        return -1;
    }
    readonly property int lastPresent: {
        const values = model.values;
        for (let i = values.length - 1; i >= 0; i--)
            if (!collapsed(values[i]))
                return i;
        return -1;
    }

    // Entries that can shrink to nothing, spacing included
    function collapsed(entry: var): bool {
        if (entry.id === "lockStatus")
            return !Hypr.capsLock && !Hypr.numLock;
        return false;
    }

    color: Colours.tPalette.surfaceContainer
    radius: Tokens.rounding.full

    clip: true
    implicitWidth: Tokens.sizes.bar.innerWidth
    implicitHeight: iconColumn.implicitHeight + Tokens.padding.medium * 2

    ColumnLayout {
        id: iconColumn

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.padding.medium

        spacing: 0

        Repeater {
            model: ScriptModel {
                id: model

                values: root.Config.bar.statusIcons.values.filter(e => e.enabled)
            }

            DelegateChooser {
                role: "id"

                DelegateChoice {
                    roleValue: "lockStatus"
                    delegate: EntryWrapper {
                        LockStatus {
                            colour: root.colour
                            parentSpacing: root.spacing
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "audio"
                    delegate: EntryWrapper {
                        margin: Tokens.spacing.extraSmall / 2

                        MaterialIcon {
                            animate: true
                            text: Icons.getVolumeIcon(Audio.volume, Audio.muted)
                            color: root.colour
                            fontStyle: Tokens.font.icon.medium
                            fill: 1
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "microphone"
                    delegate: EntryWrapper {
                        margin: Tokens.spacing.extraSmall / 2
                        name: "audio" // Mic opens audio popout

                        MaterialIcon {
                            animate: true
                            text: Icons.getMicVolumeIcon(Audio.sourceVolume, Audio.sourceMuted)
                            color: root.colour
                            fontStyle: Tokens.font.icon.medium
                            fill: 1
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "kbLayout"
                    delegate: EntryWrapper {
                        StyledText {
                            animate: !(SettingsKit.services?.layouts.keeps ?? false)
                            text: Hypr.kbLayout
                            color: root.colour
                            font: Tokens.font.mono.medium
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "network"
                    delegate: EntryWrapper {
                        MaterialIcon {
                            animate: true
                            text: Nmcli.wired ? "cable" : Nmcli.active ? Icons.getNetworkIcon(Nmcli.active.strength ?? 0) : "wifi_off"
                            color: root.colour
                            fontStyle: Tokens.font.icon.medium
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "bluetooth"
                    delegate: EntryWrapper {
                        BluetoothStatus {
                            colour: root.colour
                        }
                    }
                }
                DelegateChoice {
                    roleValue: "battery"
                    delegate: EntryWrapper {
                        BatteryStatus {
                            colour: root.colour
                        }
                    }
                }
            }
        }

        Extra {
            visible: (root.services?.capture?.marks ?? []).length > 0
            sign: "stop_circle"
            size: Tokens.font.icon.small
            ink: Colours.palette.error
            press: () => root.services.capture.stopMark()
        }

        Extra {
            name: "awake"
            visible: Power.awake
            sign: "coffee"
            label: Power.awakeLeft
        }

        Extra {
            name: "awake"
            visible: Later.on
            sign: Later.what === "sleep" ? "bedtime" : "power_settings_new"
            label: Later.left
            press: () => Later.cancel()
        }

        Extra {
            name: "hint-focus"
            visible: Boolean(root.services?.notifications?.focusText)
            sign: root.services?.notifications?.onBreak ? "self_improvement" : "timer"
            label: root.services?.notifications?.focusText ?? ""
            press: () => {
                const state = ShellState.forScreen(root.QsWindow.window?.screen ?? null);
                if (!state)
                    return;
                state.dashboardTab = 0;
                state.dashboard = !state.dashboard;
            }
        }

        Extra {
            name: "hint-quiet"
            visible: Boolean(root.services?.notifications?.quietByItself)
            sign: "notifications_off"
            press: () => Notifs.setQuiet(false)
        }

        Extra {
            name: "drives"
            visible: (root.services?.devices?.drives.length ?? 0) > 0
            sign: "usb"
            fill: 0
        }

        Extra {
            readonly property var near: root.services?.near ?? null
            readonly property var battery: near?.phone?.battery ?? null

            name: "phone"
            visible: Boolean(near?.phone) || (near?.allUntil ?? 0) > 0
            sign: near?.allUntil > 0 ? "wifi_tethering" : "smartphone"
            label: battery?.level >= 0 ? String(battery.level) : ""
            labelInk: battery?.level <= 15 && !battery?.charging ? Colours.palette.error : ink
        }

        SecurityStatus {
            readonly property string name: "security"

            Layout.topMargin: root.extraGap
            Layout.alignment: Qt.AlignHCenter
            colour: root.colour
        }

        Extra {
            name: "pointerKeys"
            visible: PointerKeys.on
            sign: PointerKeys.holding ? "drag_pan" : "arrow_selector_tool"
            fill: PointerKeys.moving ? 1 : 0
            opacity: PointerKeys.moving ? 1 : 0.5
        }

        Extra {
            name: "screenKeys"
            visible: ScreenKeys.on
            sign: "keyboard"
            fill: ScreenKeys.open ? 1 : 0
            press: () => ScreenKeys.toggle()
        }

        ClipboardStatus {
            readonly property string name: "clipboard"

            Layout.topMargin: root.extraGap
            Layout.alignment: Qt.AlignHCenter
            colour: root.colour
        }
    }

    component Extra: Column {
        id: extra

        property string name: ""
        property string sign: ""
        property string label: ""
        property font size: Tokens.font.icon.medium
        property real fill: 1
        property color ink: root.colour
        property color labelInk: ink
        property var press: null

        Layout.topMargin: root.extraGap
        Layout.alignment: Qt.AlignHCenter

        MaterialIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            fontStyle: extra.size
            text: extra.sign
            color: extra.ink
            fill: extra.fill

            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                visible: extra.press !== null
                cursorShape: Qt.PointingHandCursor
                onClicked: extra.press()
            }
        }

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: text !== ""
            text: extra.label
            horizontalAlignment: Text.AlignHCenter
            color: extra.labelInk
            font: Tokens.font.label.small
        }
    }

    component EntryWrapper: Item {
        required property var modelData
        required property int index
        property int margin: root.spacing / 2
        readonly property bool present: !root.collapsed(modelData)
        property real topGap: present && index !== root.firstPresent ? margin : 0
        property real bottomGap: present && index !== root.lastPresent ? margin : 0
        default property Item item
        property string name: modelData.id.toLowerCase()

        Layout.topMargin: Math.round(topGap)
        Layout.bottomMargin: Math.round(bottomGap)
        Layout.alignment: Qt.AlignHCenter

        implicitWidth: item?.implicitWidth ?? 0
        implicitHeight: item?.implicitHeight ?? 0

        children: item

        Behavior on topGap {
            Anim {
                type: Anim.SlowEffects
            }
        }

        Behavior on bottomGap {
            Anim {
                type: Anim.SlowEffects
            }
        }
    }
}
