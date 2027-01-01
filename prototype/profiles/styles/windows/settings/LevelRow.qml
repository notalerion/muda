// SPDX-License-Identifier: GPL-3.0-or-later
// From: pages/PowerPage.qml, the large charge with its picture
import QtQuick
import QtQuick.Effects
import "pages"

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    readonly property string sign: String(root.control?.sign ?? "")

    implicitWidth: 360
    implicitHeight: words.y + words.height + 16

    Label {
        id: amount

        x: 16
        y: 8
        page: root
        text: String(root.control?.headline ?? "")
        font.pixelSize: 48
        font.weight: Font.DemiBold
    }
    Image {
        id: picture

        x: amount.x + amount.width + 20
        anchors.verticalCenter: amount.verticalCenter
        width: 48
        height: 48
        visible: root.sign !== ""
        source: visible ? Qt.resolvedUrl(`../icons/${root.sign}.svg`) : ""
        sourceSize: Qt.size(96, 96)
        layer.enabled: visible
        layer.effect: MultiEffect {
            brightness: 1
            colorization: 1
            colorizationColor: root.kit.fg
        }
    }
    LevelBar {
        id: bar

        x: 16
        y: amount.y + amount.height + 4
        width: root.width - 32
        height: root.control?.bar ?? true ? thick : 0
        visible: height > 0
        thick: 4
        kit: root.kit
        control: root.control
    }
    Label {
        id: words

        x: 16
        y: bar.y + bar.height + 8
        width: root.width - 32
        page: root
        soft: true
        wrapMode: Text.Wrap
        text: [root.control?.detail, root.control?.subtext].filter(Boolean).join("\n")
    }
}
