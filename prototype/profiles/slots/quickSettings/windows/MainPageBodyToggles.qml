// Adapted from end-4/dots-hyprland (waffle/actionCenter/mainPage/MainPageBodyToggles.qml
// and waffle/actionCenter/toggles/ActionCenterTogglesDelegateChooser.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.pieces
import "../../../styles/windows"

Item {
    id: root

    readonly property var services: Looks.services

    // The tiles of Windows that have something behind them here, in its order. Without: Live captions
    readonly property var defaultToggles: ["network", "bluetooth", "airplane", "accessibility", "energySaver", "nightLight", "roomLight", "rotation", "cast", "project", "hotspot", "near", "security"]
    property var toggles: root.defaultToggles
    // As Windows does: no tile for what this computer does not have
    readonly property var shownToggles: root.toggles.filter(id => root.faces[id] && switches.all[id].there)

    readonly property var faces: ({
            // Off, Windows shows the same picture, only not lit
            network: { name: root.networkName, icon: WIcons.wifiIcon === "wifi-off" ? "wifi-1" : WIcons.wifiIcon, page: "WifiControl.qml" },
            bluetooth: { name: root.bluetoothName, icon: WIcons.bluetoothIcon, page: "BluetoothControl.qml" },
            airplane: { name: Looks.tr("Airplane mode"), icon: "airplane" },
            accessibility: { name: Looks.tr("Accessibility"), icon: "accessibility", page: "AccessibilityControl.qml" },
            energySaver: { name: Looks.tr("Energy saver"), icon: "battery-saver" },
            nightLight: { name: Looks.tr("Night light"), icon: "weather-moon" },
            roomLight: { name: Looks.tr("Auto brightness"), icon: "weather-sunny" },
            rotation: { name: Looks.tr("Rotation lock"), icon: "orientation" },
            touchScreen: { name: Looks.tr("Touch screen"), icon: "tap-single" },
            cast: { name: Looks.tr("Cast"), icon: "cast" },
            project: { name: Looks.tr("Project"), icon: "project", page: "ProjectControl.qml" },
            hotspot: { name: Looks.tr("Mobile hotspot"), icon: "hotspot", settings: "hotspot" },
            near: { name: root.until(Looks.tr("All until %1"), root.services?.near?.allUntil) || Looks.tr("Nearby sharing"), icon: "share" },
            security: { name: root.services?.security?.current?.title ?? Looks.tr("Security"), icon: "shield", page: "SecurityControl.qml" },
            powerProfile: { name: root.profileName, icon: WIcons.powerProfileIcon },
            darkMode: { name: Looks.tr("Dark Mode"), icon: "dark-theme" },
            notifications: { name: Looks.tr("Do not disturb"), icon: WIcons.notificationsIcon },
            mic: { name: Looks.tr("Mute mic"), icon: WIcons.micIcon, on: Boolean(root.services?.audio?.micMuted), page: "VolumeControl.qml", given: { output: false } },
            gameMode: { name: Looks.tr("Game mode"), icon: "games" },
            idleInhibitor: { name: root.awakeName, icon: "drink-coffee", page: "KeepAwakeControl.qml" },
            screenSnip: { name: Looks.tr("Screen snip"), icon: "cut" },
            colorPicker: { name: Looks.tr("Color picker"), icon: "eyedropper" },
            audio: { name: Looks.tr("Audio output"), icon: WIcons.volumeIcon, page: "VolumeControl.qml" }
        })

    // Named after the network, "Available" while there is only a choice, as Windows does
    readonly property string networkName: {
        const net = root.services?.network;
        return net?.wifiEnabled ? String(net.connectingSsid || net.ssid || Looks.tr("Available")) : Looks.tr("Wi-Fi");
    }
    // Off: its name. On: the device, or how many
    readonly property string bluetoothName: {
        const bt = root.services?.bluetooth;
        if (!bt?.enabled)
            return Looks.tr("Bluetooth");
        if (bt.connectedCount === 0)
            return Looks.tr("Not connected");
        return bt.connectedCount === 1 && bt.connectedName ? bt.connectedName : `${bt.connectedCount} ${Looks.tr("connected")}`;
    }
    readonly property string profileName: {
        const names = { "power-saver": Looks.tr("Power Saver"), performance: Looks.tr("Performance") };
        return names[root.services?.power?.profile] ?? Looks.tr("Balanced");
    }
    readonly property string awakeName: {
        const power = root.services?.power;
        const until = root.until(Looks.tr("Awake until %1"), root.services?.system?.idleInhibit ? power.awakeUntil : 0);
        return until ? `${until} (${power.awakeLeft})` : Looks.tr("Keep awake");
    }


    readonly property int columns: 3
    readonly property int rows: 2
    readonly property int perPage: root.columns * root.rows
    readonly property int pages: Math.max(1, Math.ceil(root.shownToggles.length / root.perPage))
    property alias currentPage: swipeView.currentIndex

    // The height of one page; fewer than four tiles in all need one row
    readonly property int shownRows: Math.min(root.rows, Math.max(1, Math.ceil(root.shownToggles.length / root.columns)))

    signal openMenuRequested(page: string, properties: var)
    signal settingsRequested(page: string)
    signal leaving()

    function until(words: string, time: var): string {
        return time > 0 ? words.arg(root.services.clock.time(new Date(time))) : "";
    }

    function press(id: string): void {
        if (switches.press(id))
            return;
        if (root.faces[id].page)
            root.openMenu(id);
        else
            root.settingsRequested(root.faces[id].settings);
    }

    function openMenu(id: string): void {
        root.openMenuRequested(root.faces[id].page, root.faces[id].given ?? {});
    }

    QuickSwitches {
        id: switches

        services: root.services
        onLeaving: root.leaving()
    }

    implicitHeight: root.shownRows * 96 - 16 + swipeView.anchors.topMargin + swipeView.anchors.bottomMargin
    clip: true

    SwipeView {
        id: swipeView

        anchors {
            fill: parent
            topMargin: 22
            bottomMargin: 14
        }
        padding: 0
        leftPadding: 23
        rightPadding: 23
        spacing: 23
        orientation: Qt.Vertical
        clip: true

        Repeater {
            model: root.pages

            delegate: GridLayout {
                id: grid

                required property int index

                columns: root.columns
                rows: root.rows
                rowSpacing: 16
                columnSpacing: 12

                Repeater {
                    model: ScriptModel {
                        values: root.shownToggles.slice(grid.index * root.perPage, (grid.index + 1) * root.perPage)
                    }

                    delegate: ActionCenterToggleButton {
                        id: tile

                        required property string modelData
                        readonly property var face: root.faces[tile.modelData]
                        readonly property var way: switches.all[tile.modelData]

                        Layout.alignment: Qt.AlignLeft | Qt.AlignTop
                        name: tile.face.name
                        icon: tile.face.icon
                        toggled: tile.face.on ?? tile.way.on
                        hasMenu: Boolean(tile.face.page)
                        menuOnly: tile.hasMenu && !tile.way.press
                        onPressed: root.press(tile.modelData)
                        onMenuRequested: root.openMenu(tile.modelData)
                    }
                }

                // The last page is not full: its tiles stay where they would be in a full one
                Item {
                    Layout.row: root.rows
                    Layout.columnSpan: root.columns
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }
            }
        }
    }

    VerticalPageIndicator {
        visible: root.pages > 1
        anchors {
            verticalCenter: parent.verticalCenter
            right: parent.right
            rightMargin: 6
        }
        currentIndex: root.currentPage
        count: root.pages
        onClicked: index => swipeView.setCurrentIndex(index)
        onIncreasePage: swipeView.incrementCurrentIndex()
        onDecreasePage: swipeView.decrementCurrentIndex()
    }

    FocusedScrollMouseArea {
        z: 999
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: false
        onScrollUp: swipeView.decrementCurrentIndex()
        onScrollDown: swipeView.incrementCurrentIndex()
    }
}
