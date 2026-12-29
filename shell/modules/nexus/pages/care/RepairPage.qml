// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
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

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.bottomMargin: Tokens.spacing.medium
            text: root.care?.verdict ?? ""
            font: Tokens.font.title.medium
            wrapMode: Text.WordWrap
        }

        RowButton {
            visible: root.care?.phase === "done" && root.care.repairable.length > 0 && !root.care.again
            first: true
            last: true
            icon: "build"
            text: Tr.tr("Repair")
            subtext: root.care?.repairable.map(s => s.title).join(", ") ?? ""
            onClicked: root.care.repair(null)
        }

        Repeater {
            model: root.care?.did ?? []

            InfoRow {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.care.did.length - 1
                icon: modelData.good ? "build_circle" : "error"
                iconColour: modelData.good ? Colours.palette.success : Colours.palette.error
                label: modelData.text
                value: ""
            }
        }

        SectionHeader {
            text: Tr.tr("What was looked at")
        }

        Repeater {
            model: root.care?.steps ?? []

            InfoRow {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.care.steps.length - 1
                icon: ({ good: "check_circle", bad: "error" })[modelData.state] ?? "info"
                iconColour: modelData.state === "good" ? Colours.palette.success : modelData.state === "bad" ? Colours.palette.error : Colours.palette.onSurfaceVariant
                label: modelData.title
                subtext: modelData.sub
                value: ""
            }
        }

        SectionHeader {
            text: Tr.tr("Go on by hand")
        }

        RowButton {
            first: true
            icon: "refresh"
            text: Tr.tr("Look again")
            disabled: root.busy
            onClicked: root.care.look(root.care.area)
        }

        Repeater {
            // What only worth knowing can be switched on too, one by one
            model: (root.care?.steps ?? []).filter(s => s.state === "note" && s.fix !== "")

            RowButton {
                required property var modelData

                icon: "build"
                text: Tr.tr("Repair: %1").arg(modelData.title)
                subtext: modelData.sub
                disabled: root.busy
                onClicked: root.care.repair([modelData.fix])
            }
        }

        NavRow {
            last: true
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
