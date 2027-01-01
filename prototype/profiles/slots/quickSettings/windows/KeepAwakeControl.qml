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
    property var span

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

            Choices {
                model: [
                    { text: root.tr("Off"), value: -1 },
                    { text: root.tr("30 minutes"), value: 30 },
                    { text: root.tr("1 hour"), value: 60 },
                    { text: root.tr("2 hours"), value: 120 },
                    { text: root.tr("Until I turn it off"), value: 0 }
                ]
                chosen: root.power?.awakeByHand ? (root.end > 0 ? root.span : 0) : root.awake ? undefined : -1
                onPicked: minutes => {
                    root.span = minutes;
                    root.power.keepAwake(minutes);
                }
            }

            SectionText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: root.later?.on ? root.later.status : root.tr("Switch off later")
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Choices {
                    model: root.later?.actions ?? []
                    chosen: root.later?.what
                    onPicked: value => root.later.chooseWhat(value)
                }
            }

            Choices {
                model: root.later?.choices() ?? []
                chosen: root.later?.chosen
                onPicked: value => root.later.choose(value)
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

                delegate: PanelNote {
                    required property var modelData

                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                    text: [modelData.name || root.tr("Unknown app"), modelData.detail].filter(Boolean).join(" · ")
                }
            }
        }
    }
}
