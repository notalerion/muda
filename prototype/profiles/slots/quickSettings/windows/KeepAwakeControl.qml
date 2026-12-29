// SPDX-License-Identifier: GPL-3.0-only
// Laid out like VolumeControl.qml (adapted from end-4/dots-hyprland)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

// For how long the machine stays awake, and what keeps it awake now
Item {
    id: root

    required property var services
    required property var bus
    property string screenName: ""

    readonly property var power: root.services?.power ?? null
    readonly property bool awake: Boolean(root.power?.awake)
    readonly property real end: root.power?.awakeUntil ?? 0
    // The time that was chosen here; after that only its end is known
    property int chosen: -1

    signal backRequested()

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    Component.onCompleted: root.power?.holdReasons(true)
    Component.onDestruction: root.power?.holdReasons(false)

    WPanelPageColumn {
        anchors.fill: parent

        BodyRectangle {
            implicitHeight: 400
            implicitWidth: 358

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 4
                spacing: 4

                HeaderRow {
                    Layout.fillWidth: true
                    title: root.tr("Keep awake")
                    onBackRequested: root.backRequested()
                }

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
                            text: root.awake && root.end > 0 ? root.tr("Awake until %1").arg(new Date(root.end).toLocaleTimeString(Qt.locale(), Locale.ShortFormat)) : root.tr("Keep my device awake")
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

                            model: (root.power?.awakeReasons ?? []).filter(r => r.kind !== "user")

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
        }

        WPanelSeparator {}

        FooterRectangle {
            WTextButton {
                anchors {
                    verticalCenter: parent.verticalCenter
                    left: parent.left
                }
                text: root.tr("More power settings")
                onClicked: {
                    root.bus?.close("quickSettings", root.screenName);
                    root.services?.session?.openSettings("power");
                }
            }
        }
    }
}
