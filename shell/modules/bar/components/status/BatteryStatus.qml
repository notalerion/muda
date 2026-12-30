import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    required property color colour

    implicitWidth: Reserve.on ? Math.max(ring.width, left.implicitWidth) : icon.implicitWidth
    implicitHeight: Reserve.on ? ring.height + left.implicitHeight : icon.implicitHeight

    MaterialIcon {
        id: icon

        visible: !Reserve.on
        fontStyle: Tokens.font.icon.medium
        animate: true
        text: {
            if (!UPower.displayDevice.isLaptopBattery) {
                if (PowerProfiles.profile === PowerProfile.PowerSaver)
                    return "energy_savings_leaf";
                if (PowerProfiles.profile === PowerProfile.Performance)
                    return "rocket_launch";
                return "balance";
            }
            return Icons.getBatteryIcon(Reserve.percent / 100, [UPowerDeviceState.Charging, UPowerDeviceState.FullyCharged, UPowerDeviceState.PendingCharge].includes(UPower.displayDevice.state));
        }
        color: !UPower.onBattery || Reserve.percent > 20 ? root.colour : Colours.palette.error
        fill: 1
    }

    // Backup power: the battery inside a ring of the minutes, and the minutes
    CircularProgress {
        id: ring

        visible: Reserve.on
        anchors.horizontalCenter: parent.horizontalCenter
        width: 26
        height: 26
        strokeWidth: 3
        spacing: 1
        value: visible ? Reserve.part : 0
        fgColour: left.color

        MaterialIcon {
            anchors.centerIn: parent
            text: "battery_android_alert"
            color: left.color
            fontStyle: Tokens.font.icon.size(9).build()
        }
    }

    StyledText {
        id: left

        visible: Reserve.on
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: ring.bottom
        text: Reserve.shortText
        color: Reserve.urgent || Reserve.ending ? Colours.palette.error : Colours.palette.tertiary
        font: Tokens.font.label.small
    }

    MouseArea {
        anchors.fill: parent
        enabled: Reserve.on
        cursorShape: Qt.PointingHandCursor
        onClicked: Reserve.togglePanel(root.QsWindow.window?.screen?.name ?? "", "left")
    }
}
