pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Bluetooth
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import Caelestia.State
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.bar.popouts as BarPopouts

StyledRect {
    id: root

    required property ScreenState screenState
    required property BarPopouts.Wrapper popouts

    readonly property var quickToggles: {
        const seenIds = new Set();

        const saver = Power.hasBattery ? [{ id: "saver", enabled: true }] : [];
        const rotation = SettingsKit.services?.rotation?.there ? [{ id: "rotation", enabled: true }] : [];
        const roomLight = SettingsKit.services?.roomLight?.there ? [{ id: "roomLight", enabled: true }] : [];
        const cast = SettingsKit.services?.cast ? [{ id: "cast", enabled: true }] : [];
        return [...Config.utilities.quickToggles.values, ...saver, ...roomLight, ...rotation, ...cast].filter(item => {
            if (!item.enabled || seenIds.has(item.id))
                return false;

            // TODO: hide wallpaper playing toggle if wallpaper is live

            seenIds.add(item.id);
            return item.id !== "vpn" || GlobalConfig.utilities.vpn.selectedProvider.length > 0;
        });
    }
    readonly property bool vpnStuck: ["needs-auth", "error"].includes(VPN.status.state)
    readonly property var switches: ({
            wifi: { name: Tr.tr("Wi-Fi"), icon: "wifi", there: !["service", "adapter", "switch"].includes(SettingsKit.services?.network?.wifiProblem ?? "service"), on: Nmcli.wifiEnabled, press: () => Nmcli.toggleWifi() },
            bluetooth: { name: Tr.tr("Bluetooth"), icon: "bluetooth", there: Boolean(SettingsKit.services?.bluetooth?.available), busy: Boolean(SettingsKit.services?.bluetooth?.busy), on: Bluetooth.defaultAdapter?.enabled ?? false, press: () => SettingsKit.services?.bluetooth?.toggle() },
            mic: { name: Tr.tr("Microphone"), icon: "mic", there: Audio.sources.length > 0, on: Audio.sources.length > 0 && !Audio.sourceMuted, press: () => Audio.setStreamMuted(Audio.source, !Audio.sourceMuted) },
            settings: { name: Tr.tr("Settings"), icon: "settings", plain: true, press: () => {
                    root.screenState.utilities = false;
                    WindowFactory.open();
                } },
            gameMode: { name: Tr.tr("Game mode"), icon: "gamepad", on: RuntimeState.gameMode, press: () => RuntimeState.gameMode = !RuntimeState.gameMode },
            saver: { name: Tr.tr("Energy saver"), icon: "energy_savings_leaf", on: Saver.on, press: () => Saver.set(!Saver.on) },
            roomLight: { name: Tr.tr("Auto brightness"), icon: "brightness_auto", on: SettingsKit.services?.roomLight?.on ?? false, press: () => SettingsKit.services.roomLight.setOn(!SettingsKit.services.roomLight.on) },
            rotation: { name: Tr.tr("Rotation lock"), icon: "screen_lock_rotation", on: SettingsKit.services?.rotation?.held ?? false, press: () => SettingsKit.services.rotation.setHeld(!SettingsKit.services.rotation.held) },
            touchScreen: { name: Tr.tr("Touch screen"), icon: "touch_app", there: Boolean(SettingsKit.services?.inputs?.touchThere && !SettingsKit.services.inputs.touchNeeded), on: SettingsKit.services?.inputs?.touchOn ?? true, press: () => SettingsKit.services.inputs.setTouch(!SettingsKit.services.inputs.touchOn) },
            cast: { name: Tr.tr("Show the screen on a television"), icon: "cast", on: SettingsKit.services?.cast?.sending ?? false, press: () => {
                    root.screenState.utilities = false;
                    SettingsKit.services.cast.asked();
                } },
            wallpaperPlaying: { name: Tr.tr("Moving wallpaper"), icon: "smart_display", on: PersistentState.wallpaperPlaying, press: () => PersistentState.wallpaperPlaying = !PersistentState.wallpaperPlaying },
            dnd: { name: Tr.tr("Do not disturb"), icon: "notifications_off", on: Notifs.quiet, press: () => Notifs.setQuiet(!Notifs.quiet) },
            vpn: { name: Tr.tr("VPN"), icon: "vpn_key", plain: root.vpnStuck, on: VPN.connected && !root.vpnStuck, busy: VPN.connecting || VPN.disconnecting, press: () => VPN.toggle() }
        })
    readonly property int splitIndex: Math.ceil(quickToggles.length / 2)
    readonly property bool needExtraRow: quickToggles.length > 6

    implicitHeight: layout.implicitHeight + Tokens.padding.extraLargeIncreased

    radius: Tokens.rounding.large
    color: Colours.tPalette.surfaceContainer

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        StyledText {
            text: Tr.tr("Quick toggles")
            font: Tokens.font.body.medium
        }

        QuickToggleRow {
            model: root.needExtraRow ? root.quickToggles.slice(0, root.splitIndex) : root.quickToggles
        }

        QuickToggleRow {
            visible: root.needExtraRow
            model: root.needExtraRow ? root.quickToggles.slice(root.splitIndex) : []
        }
    }

    component QuickToggleRow: ButtonRow {
        property alias model: repeater.model

        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        Repeater {
            id: repeater

            delegate: IconButton {
                required property var modelData
                readonly property var what: root.switches[modelData.id] ?? ({ icon: "" })

                visible: what.icon !== ""
                icon: what.icon
                description: what.name ?? ""
                disabled: what.there === false
                enabled: !what.busy
                checked: Boolean(what.on)
                isToggle: !what.plain
                inactiveColour: Colours.layer(Colours.palette.surfaceContainerHighest, 2)
                inactiveOnColour: Colours.palette.onSurfaceVariant
                fillWidth: true
                isRound: true
                shapeMorph: true
                onClicked: what.press()
            }
        }
    }
}
