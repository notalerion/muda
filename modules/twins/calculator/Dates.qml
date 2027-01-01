// SPDX-License-Identifier: GPL-3.0-or-later
// Days between two dates. Dates are typed as the language writes them
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"
import "between.js" as Between

FocusScope {
    id: root

    property var ui: null
    property var from: new Date()
    property var to: new Date()
    readonly property var apart: Between.between(from, to)
    readonly property int days: apart.days
    readonly property string inDays: root.days === 1 ? root.ui.tr("1 day") : root.ui.tr("%1 days").arg(root.days)
    readonly property string parts: [["1 year", "%1 years"], ["1 month", "%1 months"], ["1 week", "%1 weeks"], ["1 day", "%1 days"]].map(([one, many], i) => apart.parts[i] === 1 ? root.ui.tr(one) : apart.parts[i] ? root.ui.tr(many).arg(apart.parts[i]) : "").filter(words => words).join(", ")

    component DateField: Column {
        id: field

        property string label: ""
        signal picked(date: var)

        spacing: 6

        Words {
            ui: root.ui
            size: 14
            text: field.label
        }

        InputBox {
            id: input

            readonly property var read: Date.fromLocaleDateString(Qt.locale(), text, "dd/MM/yyyy")

            ui: root.ui
            value: Qt.formatDate(new Date(), "dd/MM/yyyy")
            wrong: isNaN(read)
            onEdited: {
                if (!wrong)
                    field.picked(read);
            }

            Icon {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                name: "date"
                color: root.ui.dim
            }
        }
    }

    Column {
        x: 16
        y: 12
        width: parent.width - 32
        spacing: 24

        Words {
            ui: root.ui
            size: 14
            text: root.ui.tr("Difference between dates")
        }

        DateField {
            label: root.ui.tr("From")
            onPicked: d => root.from = d
        }

        DateField {
            label: root.ui.tr("To")
            onPicked: d => root.to = d
        }

        Column {
            spacing: 6

            Words {
                ui: root.ui
                size: 14
                text: root.ui.tr("Difference")
            }

            Words {
                ui: root.ui
                size: 20
                strong: true
                text: root.days === 0 ? root.ui.tr("Same dates") : root.days < 7 ? root.inDays : root.parts
            }

            Words {
                visible: root.days >= 7
                ui: root.ui
                size: 14
                color: root.ui.dim
                text: root.inDays
            }
        }
    }
}
