// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at RowTable.qml of the shell's Settings. Rows of an Expander, each one an entry of `table`:
//   { key, title }                        a switch
//   { key, title, unit }                  a number, between the `ranges` of `options`
//   { key, title, choices, otherText }    a choice of [{ text, value }]
//   { key, title, color: true, usual }    a colour; `usual`: may be empty
//   { reset, title }                      a button that resets a group
// `options` is a service with get(key) and set(key, value). `shown` is a function that says whether the row is there
pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.qmlmodels

Repeater {
    id: root

    required property var page
    required property var options
    required property var table
    property bool usable: true

    readonly property var kindByField: ({ unit: "number", choices: "choice", color: "color", reset: "reset" })

    function kindOf(row: var): string {
        const field = Object.keys(root.kindByField).find(name => name in row);
        return field ? root.kindByField[field] : "switch";
    }

    function isShown(row: var): bool {
        return row.shown ? Boolean(row.shown()) : true;
    }

    model: root.table.map(row => Object.assign({ kind: root.kindOf(row) }, row))

    DelegateChooser {
        role: "kind"

        DelegateChoice {
            roleValue: "switch"

            InnerRow {
                id: row

                required property var modelData

                page: root.page
                visible: root.isShown(row.modelData)
                title: row.modelData.title
                enabled: root.usable
                opacity: enabled ? 1 : 0.4

                RowSwitch {
                    page: root.page
                    anchors.rightMargin: 16
                    on: Boolean(root.options?.get(row.modelData.key))
                    onMoved: on => root.options.set(row.modelData.key, on)
                }
            }
        }

        DelegateChoice {
            roleValue: "number"

            InnerSlider {
                required property var modelData
                readonly property var range: root.options?.ranges[modelData.key] ?? [0, 100]

                page: root.page
                visible: root.isShown(modelData)
                title: modelData.title
                unit: modelData.unit
                from: range[0]
                to: range[1]
                value: root.options?.get(modelData.key) ?? 0
                onPicked: value => root.options.set(modelData.key, value)
            }
        }

        DelegateChoice {
            roleValue: "choice"

            InnerCombo {
                required property var modelData

                page: root.page
                visible: root.isShown(modelData)
                title: modelData.title
                choices: modelData.choices
                value: root.options?.get(modelData.key)
                otherText: modelData.otherText?.() ?? ""
                onPicked: value => root.options.set(modelData.key, value)
            }
        }

        DelegateChoice {
            roleValue: "color"

            InnerColor {
                required property var modelData

                page: root.page
                visible: root.isShown(modelData)
                title: modelData.title
                usual: Boolean(modelData.usual)
                value: root.options?.get(modelData.key) ?? ""
                onPicked: value => root.options.set(modelData.key, value)
            }
        }

        DelegateChoice {
            roleValue: "reset"

            InnerRow {
                id: again

                required property var modelData

                page: root.page
                title: again.modelData.title

                PushButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    page: root.page
                    text: root.page.tr("Reset")
                    enabled: Boolean(root.options?.touched(again.modelData.reset))
                    onClicked: root.options.reset(again.modelData.reset)
                }
            }
        }
    }
}
