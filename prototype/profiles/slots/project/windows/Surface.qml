// SPDX-License-Identifier: GPL-3.0-or-later
// Win + P: which screens show something, and the question whether it stays.
// From: slots/layouts/windows/Surface.qml and slots/quickSettings/windows/ProjectControl.qml
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

WKeyPanel {
    id: root

    readonly property var displays: root.services.displays
    readonly property var looks: ({
            first: { text: root.tr("PC screen only"), icon: "laptop" },
            duplicate: { text: root.tr("Duplicate"), icon: "project" },
            extend: { text: root.tr("Extend"), icon: "project" },
            second: { text: root.tr("Second screen only"), icon: "desktop" }
        })

    slot: "project"
    side: "right"

    function openSettings(): void {
        root.dismiss();
        root.services.session.openSettings("display");
    }

    card: WScreensCard {
        title: root.displays.trying ? root.tr("Keep these display settings?") : root.tr("Project")
        leadsOn: !root.displays.trying
        onSettingsAsked: root.openSettings()
        Keys.onPressed: event => event.accepted = root.displays.pressed(event, root.screen.name)

        foot: Row {
            anchors.centerIn: parent
            visible: root.displays.trying
            spacing: 8

            Repeater {
                model: [{ keep: true, text: root.tr("Keep changes") }, { keep: false, text: root.tr("Revert") }]

                WBorderedButton {
                    id: answer

                    required property var modelData

                    implicitWidth: 160
                    implicitHeight: 32
                    focusPolicy: Qt.NoFocus
                    checked: root.displays.keepLit === answer.modelData.keep
                    text: answer.modelData.text
                    horizontalAlignment: Text.AlignHCenter
                    onClicked: answer.modelData.keep ? root.displays.keepMode() : root.displays.dropMode()
                }
            }
        }

        WText {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            visible: root.displays.trying || root.displays.outputs.length < 2
            wrapMode: Text.Wrap
            text: root.displays.trying ? (root.displays.modeLeft === 1 ? root.tr("Reverting to previous display settings in 1 second.") : root.tr("Reverting to previous display settings in %1 seconds.").arg(root.displays.modeLeft)) : root.tr("Only one screen is connected")
            color: Looks.colors.subfg
        }

        Repeater {
            model: root.displays.trying || root.displays.outputs.length < 2 ? [] : root.displays.modes

            WChoiceButton {
                id: choice

                required property string modelData
                required property int index

                Layout.fillWidth: true
                implicitHeight: 48
                focusPolicy: Qt.NoFocus
                checked: root.displays.choice === choice.index
                text: root.looks[choice.modelData].text
                icon.name: root.looks[choice.modelData].icon
                onClicked: root.displays.tryMode(choice.modelData)
            }
        }

        WPanelSeparator {
            visible: fetch.visible
        }

        WChoiceButton {
            id: fetch

            Layout.fillWidth: true
            implicitHeight: 48
            visible: !root.displays.trying && root.displays.elsewhere.offers(root.screen.name)
            focusPolicy: Qt.NoFocus
            checked: root.displays.fetchLit
            text: root.displays.elsewhere.fetched ? root.tr("Put them back") : root.tr("Bring all windows here")
            icon.name: root.displays.elsewhere.fetched ? "arrow-counterclockwise" : "desktop"
            onClicked: root.displays.fetch(root.screen.name)
        }
    }
}
