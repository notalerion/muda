// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

GameBox {
    id: root

    required property var panel
    required property var choices
    readonly property var obs: root.choices.obs

    icon: "video"
    title: "OBS"

    SwitchLine {
        choice: root.choices.all.wantsObs
    }

    WText {
        width: parent.width
        visible: text !== ""
        wrapMode: Text.WordWrap
        color: Looks.colors.subfg
        text: root.choices.obsNote
    }

    WBorderedButton {
        width: parent.width
        visible: !root.obs.connected
        text: root.panel.tr("Open OBS")
        onClicked: {
            root.panel.close();
            root.obs.open();
        }
    }

    SwitchLine {
        choice: root.choices.all.stream
    }
    SwitchLine {
        choice: root.choices.all.camera
    }

    Column {
        width: parent.width
        visible: root.obs.scenes.length > 0
        spacing: 2

        WText {
            text: root.panel.tr("Scenes")
            color: Looks.colors.subfg
            bottomPadding: 4
        }
        Repeater {
            model: root.obs.scenes.slice(0, 8)

            WButton {
                id: scene

                required property string modelData

                width: parent.width
                implicitHeight: 32
                text: scene.modelData
                font.pixelSize: Looks.text(14)
                colBackground: scene.modelData === root.obs.scene ? Looks.colors.bg2Hover : "transparent"
                onClicked: root.obs.order("scene", scene.modelData)

                Rectangle {
                    visible: scene.modelData === root.obs.scene
                    y: 8
                    width: 3
                    height: 16
                    radius: 1.5
                    color: Looks.colors.accent
                }
            }
        }
    }

    WBorderedButton {
        width: parent.width
        visible: root.choices.lacksProfile
        text: root.panel.tr("Add a recording profile to OBS")
        onClicked: root.obs.order("setup", "")
    }
    WText {
        width: parent.width
        visible: root.obs.connected && (root.choices.lacksProfile || root.obs.setupResult === "made")
        wrapMode: Text.WordWrap
        color: Looks.colors.subfg
        text: root.obs.setupResult === "made" ? root.panel.tr("Profile Muda added. OBS asks once which screen it may show") : root.panel.tr("Screen, graphics card encoder and separate sound tracks, beside your own profiles")
    }
}
