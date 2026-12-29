// Adapted from end-4/dots-hyprland (waffle/actionCenter/mainPage/MainPageBodyToggles.qml
// and waffle/actionCenter/toggles/ActionCenterTogglesDelegateChooser.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../../../styles/windows"

Item {
    id: root

    required property var services
    required property var bus
    property string screenName: ""

    // The tiles of Windows that have something behind them here, in its order. Without: Live captions,
    // Cast
    readonly property var defaultToggles: ["network", "bluetooth", "airplane", "accessibility", "energySaver", "nightLight", "project", "hotspot", "near", "security"]
    property var toggles: root.defaultToggles
    // As Windows does: no tile for what this computer does not have
    readonly property var shownToggles: (root.toggles ?? []).filter(name => {
        switch (name) {
        case "network":
            return wifi.available;
        case "bluetooth":
            return bluetooth.available;
        case "airplane":
            return wifi.available || bluetooth.available;
        case "accessibility":
            return root.services?.system?.magnifier !== undefined;
        case "energySaver":
            return energySaver.available;
        case "nightLight":
            return nightLight.available;
        case "hotspot":
            return hotspot.available;
        case "near":
            return near.available;
        case "security":
            return Boolean(root.services?.security?.mode);
        case "project":
            return (root.services?.system?.displays?.length ?? 0) > 1;
        default:
            return true;
        }
    })

    readonly property NetworkToggle wifi: NetworkToggle {
        services: root.services
        // Off or in airplane mode it stays, it only goes without an adapter
        available: !["adapter", "service"].includes(root.services?.network?.wifiProblem ?? "")
    }
    readonly property BluetoothToggle bluetooth: BluetoothToggle {
        services: root.services
    }
    readonly property EnergySaverToggle energySaver: EnergySaverToggle {
        services: root.services
    }
    readonly property HotspotToggle hotspot: HotspotToggle {
        services: root.services
        bus: root.bus
        screenName: root.screenName
    }
    readonly property NearToggle near: NearToggle {
        services: root.services
    }
    readonly property NightLightToggle nightLight: NightLightToggle {
        services: root.services
    }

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

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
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

    function toggleComponentFor(name: string): Component {
        switch (name) {
        case "network":
            return networkToggleComp;
        case "bluetooth":
            return bluetoothToggleComp;
        case "airplane":
            return airplaneToggleComp;
        case "accessibility":
            return accessibilityToggleComp;
        case "energySaver":
            return energySaverToggleComp;
        case "nightLight":
            return nightLightToggleComp;
        case "project":
            return projectToggleComp;
        case "hotspot":
            return hotspotToggleComp;
        case "near":
            return nearToggleComp;
        case "security":
            return securityToggleComp;
        case "powerProfile":
            return powerProfileToggleComp;
        case "darkMode":
            return darkModeToggleComp;
        case "notifications":
            return notificationsToggleComp;
        case "mic":
            return micToggleComp;
        case "gameMode":
            return gameModeToggleComp;
        case "idleInhibitor":
            return idleInhibitorToggleComp;
        case "screenSnip":
            return screenSnipToggleComp;
        case "colorPicker":
            return colorPickerToggleComp;
        case "audio":
            return audioToggleComp;
        default:
            return null;
        }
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

                    delegate: Loader {
                        id: toggleLoader

                        required property string modelData

                        Layout.alignment: Qt.AlignLeft | Qt.AlignTop
                        sourceComponent: root.toggleComponentFor(toggleLoader.modelData)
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
        id: wifiControlComp

        WifiControl {
            services: root.services
            bus: root.bus
            screenName: root.screenName
        }
    }

    Component {
        id: bluetoothControlComp

        BluetoothControl {
            services: root.services
            bus: root.bus
            screenName: root.screenName
        }
    }

    Component {
        id: keepAwakeComp

        KeepAwakeControl {
            services: root.services
            bus: root.bus
            screenName: root.screenName
        }
    }

    Component {
        id: inputVolumeComp

        VolumeControl {
            services: root.services
            bus: root.bus
            screenName: root.screenName
            output: false
        }
    }

    Component {
        id: outputVolumeComp

        VolumeControl {
            services: root.services
            bus: root.bus
            screenName: root.screenName
            output: true
        }
    }

    Component {
        id: networkToggleComp

        ActionCenterToggleButton {
            toggleModel: root.wifi
            name: toggleModel.statusText || toggleModel.name
            // Off, Windows shows the same picture, only not lit
            icon: WIcons.wifiIcon === "wifi-off" ? "wifi-1" : WIcons.wifiIcon
            menu: wifiControlComp
            onOpenMenuRequested: pageComp => root.openMenuRequested(pageComp)
        }
    }

    Component {
        id: bluetoothToggleComp

        ActionCenterToggleButton {
            toggleModel: root.bluetooth
            name: toggleModel.statusText || toggleModel.name
            icon: WIcons.bluetoothIcon
            menu: bluetoothControlComp
            onOpenMenuRequested: pageComp => root.openMenuRequested(pageComp)
        }
    }

    Component {
        id: airplaneToggleComp

        ActionCenterToggleButton {
            toggleModel: AirplaneToggle {
                services: root.services
            }
            icon: "airplane"
        }
    }

    Component {
        id: accessibilityControlComp

        AccessibilityControl {
            services: root.services
            bus: root.bus
            screenName: root.screenName
        }
    }

    Component {
        id: securityControlComp

        SecurityControl {
            services: root.services
            bus: root.bus
            screenName: root.screenName
        }
    }

    Component {
        id: securityToggleComp

        ActionCenterToggleButton {
            toggleModel: QuickToggleModel {
                name: root.services?.security?.current?.title ?? root.tr("Security")
                toggled: !["none", "open"].includes(root.services?.security?.level ?? "none")
                hasMenu: true
                mainAction: null
            }
            icon: "shield"
            menuOnly: true
            menu: securityControlComp
            onOpenMenuRequested: pageComp => root.openMenuRequested(pageComp)
        }
    }

    Component {
        id: projectControlComp

        ProjectControl {
            services: root.services
            bus: root.bus
            screenName: root.screenName
        }
    }

    Component {
        id: accessibilityToggleComp

        ActionCenterToggleButton {
            toggleModel: QuickToggleModel {
                name: root.tr("Accessibility")
                toggled: Boolean(root.services?.system?.magnifier || root.services?.system?.colorFilter)
                hasMenu: true
                mainAction: null
            }
            icon: "accessibility"
            menuOnly: true
            menu: accessibilityControlComp
            onOpenMenuRequested: pageComp => root.openMenuRequested(pageComp)
        }
    }

    Component {
        id: energySaverToggleComp

        ActionCenterToggleButton {
            toggleModel: root.energySaver
            icon: toggleModel.icon
        }
    }

    Component {
        id: nightLightToggleComp

        ActionCenterToggleButton {
            toggleModel: root.nightLight
            icon: toggleModel.icon
        }
    }

    Component {
        id: projectToggleComp

        ActionCenterToggleButton {
            toggleModel: QuickToggleModel {
                name: root.tr("Project")
                toggled: (root.services?.system?.displayMode ?? "extend") !== "extend"
                hasMenu: true
                mainAction: null
            }
            icon: "project"
            menuOnly: true
            menu: projectControlComp
            onOpenMenuRequested: pageComp => root.openMenuRequested(pageComp)
        }
    }

    Component {
        id: hotspotToggleComp

        ActionCenterToggleButton {
            toggleModel: root.hotspot
            icon: toggleModel.icon
        }
    }

    Component {
        id: nearToggleComp

        ActionCenterToggleButton {
            toggleModel: root.near
            name: toggleModel.statusText || toggleModel.name
            icon: toggleModel.icon
        }
    }

    Component {
        id: powerProfileToggleComp

        ActionCenterToggleButton {
            toggleModel: PowerProfilesToggle {
                services: root.services
            }
            name: toggleModel.statusText || toggleModel.name
            icon: toggleModel.icon
        }
    }

    Component {
        id: darkModeToggleComp

        ActionCenterToggleButton {
            toggleModel: DarkModeToggle {
                services: root.services
            }
            icon: "dark-theme"
        }
    }

    Component {
        id: notificationsToggleComp

        ActionCenterToggleButton {
            toggleModel: NotificationToggle {
                services: root.services
            }
            icon: WIcons.notificationsIcon
        }
    }

    Component {
        id: micToggleComp

        ActionCenterToggleButton {
            toggleModel: MicToggle {
                services: root.services
            }
            icon: WIcons.micIcon
            menu: inputVolumeComp
            onOpenMenuRequested: pageComp => root.openMenuRequested(pageComp)
        }
    }

    Component {
        id: gameModeToggleComp

        ActionCenterToggleButton {
            toggleModel: GameModeToggle {
                services: root.services
            }
            icon: "games"
        }
    }

    Component {
        id: idleInhibitorToggleComp

        ActionCenterToggleButton {
            toggleModel: IdleInhibitorToggle {
                services: root.services
            }
            name: toggleModel.statusText || toggleModel.name
            icon: "drink-coffee"
            menu: typeof root.services?.power?.keepAwake === "function" ? keepAwakeComp : null
            onOpenMenuRequested: pageComp => root.openMenuRequested(pageComp)
        }
    }

    Component {
        id: screenSnipToggleComp

        ActionCenterToggleButton {
            toggleModel: ScreenSnipToggle {
                services: root.services
                bus: root.bus
                screenName: root.screenName
            }
            icon: "cut"
        }
    }

    Component {
        id: colorPickerToggleComp

        ActionCenterToggleButton {
            toggleModel: ColorPickerToggle {
                services: root.services
                bus: root.bus
                screenName: root.screenName
            }
            icon: "eyedropper"
        }
    }

    Component {
        id: audioToggleComp

        ActionCenterToggleButton {
            toggleModel: AudioToggle {
                services: root.services
            }
            icon: WIcons.volumeIcon
            menu: outputVolumeComp
            onOpenMenuRequested: pageComp => root.openMenuRequested(pageComp)
        }
    }
}
