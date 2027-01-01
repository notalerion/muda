// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at DiagnosticsPage.qml beside it; the list and the switches are services/internet.qml
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var internet: SettingsKit.services?.internet ?? null

    title: root.internet?.title ?? ""
    isSubPage: true
    Component.onCompleted: root.internet?.load()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true

            ToggleRow {
                icon.name: "globe"
                text: root.internet?.quietTitle ?? ""
                checked: Boolean(root.internet?.quiet)
                onToggled: root.internet.setQuiet(checked)
            }

            NoteText {
                text: root.internet?.quietText ?? ""
            }
        }

        Group {
            title: Tr.tr("By itself")

            Repeater {
                model: root.internet?.alone ?? []

                ColumnLayout {
                    id: one

                    required property var modelData

                    spacing: 0

                    RowPlace {
                        row: one
                    }

                    ToggleRow {
                        first: true
                        last: true
                        enabled: Boolean(root.internet?.canChoose(one.modelData.id))
                        text: one.modelData.name
                        checked: Boolean(root.internet?.on[one.modelData.id])
                        onToggled: root.internet.choose(one.modelData.id, checked)
                    }

                    NoteText {
                        Layout.bottomMargin: Tokens.spacing.extraLarge
                        text: root.internet?.about(one.modelData) ?? ""
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        Group {
            title: Tr.tr("Only when you press")

            Repeater {
                model: root.internet?.pressed ?? []

                ColumnLayout {
                    id: other

                    required property var modelData

                    spacing: 0

                    RowPlace {
                        row: other
                    }

                    InfoRow {
                        first: true
                        last: true
                        label: other.modelData.name
                    }

                    NoteText {
                        Layout.bottomMargin: Tokens.spacing.extraLarge
                        text: root.internet?.about(other.modelData) ?? ""
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        NoteText {
            text: root.internet?.restText ?? ""
        }
    }
}
