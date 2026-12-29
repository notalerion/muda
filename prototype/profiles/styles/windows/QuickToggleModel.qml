// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

QtObject {
    property var services: Looks.services
    property var bus: Looks.bus
    property string screenName: ""

    required property string name
    property string statusText: ""
    property string tooltipText: ""
    property string icon: "dismiss"

    property bool hasStatusText: true
    property bool available: true
    property bool toggled: false

    required property var mainAction
    property bool hasMenu: false
    property var altAction: null

    default property list<QtObject> data
}
