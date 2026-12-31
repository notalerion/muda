// SPDX-License-Identifier: GPL-3.0-or-later
// Days between two dates. Dates are typed as the language writes them
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

FocusScope {
    id: root

    property var ui: null
    property var from: new Date()
    property var to: new Date()
    readonly property int days: Math.abs(Math.round((Date.UTC(to.getFullYear(), to.getMonth(), to.getDate()) - Date.UTC(from.getFullYear(), from.getMonth(), from.getDate())) / 86400000))
    readonly property string parts: {
        const a = root.from < root.to ? root.from : root.to, b = root.from < root.to ? root.to : root.from;
        let months = (b.getFullYear() - a.getFullYear()) * 12 + b.getMonth() - a.getMonth();
        const at = n => {
            const last = new Date(a.getFullYear(), a.getMonth() + n + 1, 0).getDate();
            return Date.UTC(a.getFullYear(), a.getMonth() + n, Math.min(a.getDate(), last));
        };
        const end = Date.UTC(b.getFullYear(), b.getMonth(), b.getDate());
        if (at(months) > end)
            months--;
        const rest = Math.round((end - at(months)) / 86400000);
        return [[Math.floor(months / 12), root.ui.tr("%1 years")], [months % 12, root.ui.tr("%1 months")], [Math.floor(rest / 7), root.ui.tr("%1 weeks")], [rest % 7, root.ui.tr("%1 days")]].filter(p => p[0]).map(p => p[1].arg(p[0])).join(", ");
    }

    component DateField: Column {
        id: field

        property string label: ""
        property var date: new Date()
        signal picked(date: var)

        spacing: 6

        Words {
            ui: root.ui
            size: 14
            text: field.label
        }

        Rectangle {
            width: 200
            height: 32
            radius: 4
            color: root.ui.control
            border.color: input.acceptable ? root.ui.stroke : "#c42b1c"

            TextInput {
                id: input

                readonly property var read: Date.fromLocaleDateString(Qt.locale(), text, "dd/MM/yyyy")
                readonly property bool acceptable: !isNaN(read)

                anchors.fill: parent
                anchors.margins: 8
                verticalAlignment: TextInput.AlignVCenter
                color: root.ui.text
                selectionColor: root.ui.accentColor
                font.family: root.ui.font
                font.pixelSize: 14
                text: Qt.formatDate(field.date, "dd/MM/yyyy")
                onTextEdited: {
                    if (acceptable)
                        field.picked(read);
                }

                HoverHandler {
                    cursorShape: Qt.IBeamCursor
                }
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
            date: new Date()
            onPicked: d => root.from = d
        }

        DateField {
            label: root.ui.tr("To")
            date: new Date()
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
                text: root.days === 0 ? root.ui.tr("Same dates") : root.days < 7 ? root.ui.tr("%1 days").arg(root.days) : root.parts
            }

            Words {
                visible: root.days >= 7
                ui: root.ui
                size: 14
                color: root.ui.dim
                text: root.ui.tr("%1 days").arg(root.days)
            }
        }
    }
}
