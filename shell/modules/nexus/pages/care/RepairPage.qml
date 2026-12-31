// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.modules.nexus
import qs.modules.nexus.common

// Looks step by step, repairs with one click, says what it did
PageBase {
    id: root

    readonly property var care: SettingsKit.services?.care ?? null
    readonly property bool busy: ["looking", "repairing"].includes(root.care?.phase)

    title: root.care?.current?.title ?? Tr.tr("Something is wrong")
    isSubPage: true
    Component.onDestruction: root.care?.leave()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Lead {
            text: root.care?.verdict ?? ""
        }

        Group {
            first: true
            visible: root.care?.phase === "done" && root.care.repairable.length > 0 && !root.care.again

            RowButton {
                icon: "build"
                text: Tr.tr("Repair")
                subtext: root.care?.repairable.map(s => s.title).join(", ") ?? ""
                onClicked: root.care.repair(null)
            }
        }

        Group {
            visible: (root.care?.did.length ?? 0) > 0
            title: Tr.tr("Done")

            Repeater {
                model: root.care?.did ?? []

                InfoRow {
                    required property var modelData

                    icon: modelData.good ? "build_circle" : "error"
                    iconColour: modelData.good ? Colours.palette.success : Colours.palette.error
                    label: modelData.text
                }
            }
        }

        Group {
            title: Tr.tr("What was looked at")

            Repeater {
                model: root.care?.steps ?? []

                InfoRow {
                    id: step

                    required property var modelData

                    icon: ({ good: "check_circle", bad: "error" })[step.modelData.state] ?? "info"
                    iconColour: step.modelData.state === "good" ? Colours.palette.success : step.modelData.state === "bad" ? Colours.palette.error : Colours.palette.onSurfaceVariant
                    label: step.modelData.title
                    subtext: step.modelData.sub
                    // What is only worth knowing can be switched on too, one by one
                    actions: step.modelData.state === "note" && step.modelData.fix !== "" ? [{ text: Tr.tr("Repair"), off: root.busy, run: () => root.care.repair([step.modelData.fix]) }] : []
                }
            }
        }

        Group {
            title: Tr.tr("Go on by hand")

            RowButton {
                icon: "refresh"
                text: Tr.tr("Look again")
                disabled: root.busy
                onClicked: root.care.look(root.care.area)
            }

            NavRow {
                icon: root.care?.current?.icon ?? "settings"
                text: root.care?.area === "slow" ? Tr.tr("Task Manager") : Tr.tr("Settings: %1").arg(root.care?.current?.title ?? "")
                onClicked: {
                    const session = SettingsKit.services.session;
                    if (root.care.area === "slow")
                        session.execApp("taskManager");
                    else
                        root.nState.go(session.resolveSettingsPageIndex(root.care.current.page));
                }
            }
        }
    }
}
