// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/screenshot/{nothing/Aim,windows/WRegionSelectionPanel}.qml, where each had its own
// The screen as it stands still under a panel that marks a part of it: taken now, or the one of services.capture.stills
// that was taken before the panel came. What it shows at first it keeps
import QtQuick
import Quickshell
import Quickshell.Wayland

Item {
    id: root

    required property ShellScreen screen
    required property var stills

    property string file: ""
    property bool takesNow: false
    readonly property bool hasContent: root.file !== "" ? before.status === Image.Ready : now.hasContent
    readonly property size sourceSize: root.file !== "" ? before.sourceSize : now.sourceSize

    Component.onCompleted: {
        root.file = root.stills.find(s => s.name === root.screen.name)?.file ?? "";
        root.takesNow = root.file === "";
    }

    ScreencopyView {
        id: now

        anchors.fill: parent
        captureSource: root.takesNow ? root.screen : null
        live: false
    }

    Image {
        id: before

        anchors.fill: parent
        cache: false
        source: root.file !== "" ? `file://${root.file}` : ""
    }
}
