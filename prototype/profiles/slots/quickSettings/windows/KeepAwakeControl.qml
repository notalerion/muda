// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

// For how long the machine stays awake, and what keeps it awake now
ControlPage {
    id: root

    readonly property var power: root.services?.power ?? null
    readonly property var later: root.power?.later ?? null
    readonly property bool awake: Boolean(root.power?.awake)
    readonly property real end: root.power?.awakeUntil ?? 0
    // The time that was chosen here; after that only its end is known
    property int chosen: -1

    Component.onCompleted: root.power?.holdReasons(true)
    Component.onDestruction: root.power?.holdReasons(false)

    title: root.tr("Keep awake")
    settingsText: root.tr("More power settings")
    settingsPage: "power"

    StyledFlickable {
        id: flickable

        Layout.fillHeight: true
        Layout.fillWidth: true
        contentHeight: list.implicitHeight
        contentWidth: width
        clip: true

        ColumnLayout {
            id: list

            width: flickable.width
            spacing: 4

            SectionText {
                text: root.awake && root.end > 0 ? root.tr("Awake until %1").arg(root.services.clock.time(new Date(root.end))) : root.tr("Keep my device awake")
            }

            Repeater {
                model: [
                    { text: root.tr("Off"), minutes: -1 },
                    { text: root.tr("30 minutes"), minutes: 30 },
                    { text: root.tr("1 hour"), minutes: 60 },
                    { text: root.tr("2 hours"), minutes: 120 },
                    { text: root.tr("Until I turn it off"), minutes: 0 }
                ]

                delegate: WChoiceButton {
                    id: choice

                    required property var modelData

                    Layout.fillWidth: true
                    text: choice.modelData.text
                    checked: !root.power?.awakeByHand ? choice.modelData.minutes < 0 && !root.awake : root.end > 0 ? choice.modelData.minutes === root.chosen : choice.modelData.minutes === 0
                    onClicked: {
                        root.chosen = choice.modelData.minutes;
                        root.power.keepAwake(choice.modelData.minutes);
                    }
                }
            }

            SectionText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                visible: Boolean(root.later?.offered || root.later?.on)
                text: root.later?.on ? root.later.status : root.tr("Switch off later")
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: root.later?.offered ? root.later.actions : []

                    delegate: WChoiceButton {
                        required property var modelData

                        Layout.fillWidth: true
                        text: modelData.text
                        checked: modelData.value === root.later.what
                        onClicked: root.later.chooseWhat(modelData.value)
                    }
                }
            }

            Repeater {
                model: root.later?.offered ? root.later.choices() : []

                delegate: WChoiceButton {
                    required property var modelData

                    Layout.fillWidth: true
                    text: modelData.text
                    checked: modelData.value === root.later.chosen
                    onClicked: root.later.choose(modelData.value)
                }
            }

            SectionText {
                text: root.tr("While it is awake")
            }

            Repeater {
                model: [
                    { text: root.tr("Keep the screen on"), key: "screen", on: Boolean(root.power?.awakeScreen) },
                    ...(root.power?.hasLid ? [{ text: root.tr("With the lid closed too"), key: "lid", on: Boolean(root.power?.awakeLid) }] : [])
                ]

                delegate: RowLayout {
                    id: option

                    required property var modelData

                    Layout.fillWidth: true
                    Layout.leftMargin: 12
                    Layout.rightMargin: 12
                    Layout.preferredHeight: 36

                    WText {
                        Layout.fillWidth: true
                        text: option.modelData.text
                        elide: Text.ElideRight
                    }

                    WSwitch {
                        checked: option.modelData.on
                        Accessible.name: option.modelData.text
                        onToggled: root.power.setAwake(option.modelData.key, checked)
                    }
                }
            }

            SectionText {
                visible: reasons.count > 0
                text: root.tr("Also keeping it awake")
            }

            Repeater {
                id: reasons

                model: (root.power?.awakeReasons ?? []).filter(r => r.kind !== "user" && !r.passed)

                delegate: WText {
                    required property var modelData

                    Layout.fillWidth: true
                    Layout.leftMargin: 12
                    Layout.rightMargin: 12
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: [modelData.name || root.tr("Unknown app"), modelData.detail].filter(Boolean).join(" · ")
                }
            }
        }
    }
}
