// Adapted from end-4/dots-hyprland (waffle/actionCenter/wifi/WWifiNetworkItem.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

LinkRow {
    id: root

    required property int index
    required property var modelData

    readonly property var net: Looks.services?.network ?? null
    readonly property bool isActive: Boolean(root.modelData?.active)
    readonly property bool isConnecting: Boolean(root.modelData?.connecting)
    readonly property bool isSecured: Boolean(root.modelData?.secured)
    readonly property string connectError: root.net?.connectErrorSsid === root.name ? root.net.connectError : ""

    signal settingsRequested

    width: ListView.view?.width ?? 0
    list: ListView.view
    name: root.modelData?.ssid ?? ""
    status: {
        if (root.isConnecting)
            return Looks.tr("Connecting...");
        if (root.isActive && root.net?.type === "wifi" && root.net.online === false)
            return root.net.internetText;
        if (root.isActive)
            return root.isSecured ? Looks.tr("Connected, secured") : Looks.tr("Connected, open");
        if (root.modelData?.refusedText || !root.expanded)
            return root.modelData?.refusedText ?? "";
        return root.isSecured ? Looks.tr("Secured") : Looks.tr("Open");
    }
    busy: root.isConnecting
    shown: root.expanded || root.isActive

    onHeightChanged: {
        if (root.expanded && !root.isActive)
            ListView.view?.positionViewAtIndex(root.index, ListView.Contain);
    }

    Component.onCompleted: root.expanded = root.isActive
    onConnectErrorChanged: {
        if (root.connectError === "")
            return;
        root.expanded = true;
        (root.insideItem as WifiDetails)?.askAgain();
    }

    sign: FluentIcon {
        icon: "wifi-1"
        implicitSize: 26
        color: Looks.colors.inactiveIcon

        FluentIcon {
            icon: WIcons.wifiIconForStrength(root.modelData?.strength ?? 0)
            implicitSize: 26

            FluentIcon {
                anchors {
                    right: parent.right
                    bottom: parent.bottom
                }
                visible: root.isSecured
                icon: "lock-closed"
                filled: true
                implicitSize: 12
            }
        }
    }

    beside: WPanelIconButton {
        visible: root.isActive
        implicitWidth: 32
        implicitHeight: 32
        iconName: "info"
        onClicked: root.settingsRequested()
    }

    inside: WifiDetails {
        row: root
    }
}
