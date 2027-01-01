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

    required property var services

    // The tiles of Windows that have something behind them here, in its order. Without: Live captions
    readonly property var defaultToggles: ["network", "bluetooth", "airplane", "accessibility", "energySaver", "nightLight", "roomLight", "rotation", "cast", "project", "hotspot", "near", "security"]
    property var toggles: root.defaultToggles
    // As Windows does: no tile for what this computer does not have
    readonly property var shownToggles: root.toggles.filter(id => root.faces[id] && switches.all[id].there)

    readonly property var faces: ({
            // Off, Windows shows the same picture, only not lit
            network: { name: root.networkName, icon: WIcons.wifiIcon === "wifi-off" ? "wifi-1" : WIcons.wifiIcon, page: wifiPage },
            bluetooth: { name: root.bluetoothName, icon: WIcons.bluetoothIcon, page: bluetoothPage },
            airplane: { name: root.tr("Airplane mode"), icon: "airplane" },
            accessibility: { name: root.tr("Accessibility"), icon: "accessibility", page: accessibilityPage },
            energySaver: { name: root.tr("Energy saver"), icon: "battery-saver" },
            nightLight: { name: root.tr("Night light"), icon: "weather-moon" },
            roomLight: { name: root.tr("Auto brightness"), icon: "weather-sunny" },
            rotation: { name: root.tr("Rotation lock"), icon: "orientation" },
            touchScreen: { name: root.tr("Touch screen"), icon: "tap-single" },
            cast: { name: root.tr("Cast"), icon: "cast" },
            project: { name: root.tr("Project"), icon: "project", page: projectPage },
            hotspot: { name: root.tr("Mobile hotspot"), icon: "hotspot", settings: "hotspot" },
            near: { name: root.until(root.tr("All until %1"), root.services?.near?.allUntil) || root.tr("Nearby sharing"), icon: "share" },
            security: { name: root.services?.security?.current?.title ?? root.tr("Security"), icon: "shield", page: securityPage },
            powerProfile: { name: root.profileName, icon: WIcons.powerProfileIcon },
            darkMode: { name: root.tr("Dark Mode"), icon: "dark-theme" },
            notifications: { name: root.tr("Do not disturb"), icon: WIcons.notificationsIcon },
            mic: { name: root.tr("Mute mic"), icon: WIcons.micIcon, on: Boolean(root.services?.audio?.micMuted), page: inputPage },
            gameMode: { name: root.tr("Game mode"), icon: "games" },
            idleInhibitor: { name: root.awakeName, icon: "drink-coffee", page: awakePage },
            screenSnip: { name: root.tr("Screen snip"), icon: "cut" },
            colorPicker: { name: root.tr("Color picker"), icon: "eyedropper" },
            audio: { name: root.tr("Audio output"), icon: WIcons.volumeIcon, page: outputPageComp }
        })

    // Named after the network, "Available" while there is only a choice, as Windows does
    readonly property string networkName: {
        const net = root.services?.network;
        return net?.wifiEnabled ? String(net.connectingSsid || net.ssid || root.tr("Available")) : root.tr("Wi-Fi");
    }
    // Off: its name. On: the device, or how many
    readonly property string bluetoothName: {
        const bt = root.services?.bluetooth;
        if (!bt?.enabled)
            return root.tr("Bluetooth");
        if (bt.connectedCount === 0)
            return root.tr("Not connected");
        return bt.connectedCount === 1 && bt.connectedName ? bt.connectedName : `${bt.connectedCount} ${root.tr("connected")}`;
    }
    readonly property string profileName: {
        const names = { "power-saver": root.tr("Power Saver"), performance: root.tr("Performance") };
        return names[root.services?.power?.profile] ?? root.tr("Balanced");
    }
    readonly property string awakeName: {
        const power = root.services?.power;
        const until = root.until(root.tr("Awake until %1"), root.services?.system?.idleInhibit ? power.awakeUntil : 0);
        return until ? `${until} (${power.awakeLeft})` : root.tr("Keep awake");
    }

    readonly property alias outputPage: outputPageComp

    property int columns: 3
    property int rows: 2
    property int currentPage: 0
    readonly property int itemsPerPage: root.columns * root.rows
    readonly property int pages: Math.max(1, Math.ceil(root.shownToggles.length / root.itemsPerPage))

    // The height of one page; fewer than four tiles in all need one row
    readonly property int shownRows: Math.min(root.rows, Math.max(1, Math.ceil(root.shownToggles.length / root.columns)))
    readonly property real gridHeight: root.shownRows * 80 + (root.shownRows - 1) * 16
    property real padding: 23
    property real topPadding: 22
    property real bottomPadding: 14

    signal openMenuRequested(pageComp: Component)
    signal settingsRequested(page: string)
    signal leaving()

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function until(words: string, time: var): string {
        return time > 0 ? words.arg(root.services.clock.time(new Date(time))) : "";
    }

    function press(id: string): void {
        if (switches.press(id))
            return;
        const face = root.faces[id];
        if (face.page)
            root.openMenuRequested(face.page);
        else
            root.settingsRequested(face.settings);
    }

    QuickSwitches {
        id: switches

        services: root.services
        onLeaving: root.leaving()
    }

    implicitHeight: root.gridHeight + root.topPadding + root.bottomPadding
    clip: true

    function togglesInPage(index: int): var {
        const list = root.shownToggles;
        const start = index * root.itemsPerPage;
        return list.slice(start, start + root.itemsPerPage);
    }

    function decreasePage(): void {
        if (root.currentPage > 0)
            root.currentPage -= 1;
    }

    function increasePage(): void {
        if (root.currentPage < root.pages - 1)
            root.currentPage += 1;
    }

    SwipeView {
        id: swipeView

        anchors {
            fill: parent
            topMargin: root.topPadding
            bottomMargin: root.bottomPadding
        }
        padding: 0
        leftPadding: root.padding
        rightPadding: root.padding
        spacing: root.padding
        orientation: Qt.Vertical
        clip: true
        currentIndex: root.currentPage
        onCurrentIndexChanged: root.currentPage = swipeView.currentIndex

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
                        values: root.togglesInPage(grid.index)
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
                        onMenuRequested: root.openMenuRequested(tile.face.page)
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
        onClicked: index => {
            root.currentPage = index;
        }
        onIncreasePage: root.increasePage()
        onDecreasePage: root.decreasePage()
    }

    FocusedScrollMouseArea {
        z: 999
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: false
        onScrollUp: root.decreasePage()
        onScrollDown: root.increasePage()
    }

    Component {
        id: wifiPage

        WifiControl {}
    }

    Component {
        id: bluetoothPage

        BluetoothControl {}
    }

    Component {
        id: accessibilityPage

        AccessibilityControl {}
    }

    Component {
        id: projectPage

        ProjectControl {}
    }

    Component {
        id: securityPage

        SecurityControl {}
    }

    Component {
        id: awakePage

        KeepAwakeControl {}
    }

    Component {
        id: outputPageComp

        VolumeControl {}
    }

    Component {
        id: inputPage

        VolumeControl {
            output: false
        }
    }
}
