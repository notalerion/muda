// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

WidgetCardFrame {
    id: calCard

    readonly property var locale: Qt.locale(String(calCard.services?.i18n?.locale || "en_US"))
    readonly property int innerGridWidth: Math.max(238, Math.floor(calCard.width - 36))
    readonly property int cellSize: Math.max(30, Math.min(38, Math.floor((calCard.innerGridWidth - 12) / 7)))
    readonly property int colSpacing: Math.max(2, Math.floor((calCard.innerGridWidth - 7 * calCard.cellSize) / 6))

    canResizeCard: false
    title: calCard.locale.toString(monthGrid.focusedDate, "MMMM yyyy")

    headerAction: Row {
        spacing: 4

        WBorderlessButton {
            implicitWidth: 28
            implicitHeight: 28
            horizontalPadding: 0
            verticalPadding: 0
            onClicked: monthGrid.scrollMonthsAndSnap(-1)

            contentItem: Item {
                FluentIcon {
                    anchors.centerIn: parent
                    icon: "caret-up"
                    filled: true
                    implicitSize: 14
                    color: Looks.colors.subfg
                }
            }
        }

        WBorderlessButton {
            implicitWidth: 28
            implicitHeight: 28
            horizontalPadding: 0
            verticalPadding: 0
            onClicked: monthGrid.scrollMonthsAndSnap(1)

            contentItem: Item {
                FluentIcon {
                    anchors.centerIn: parent
                    icon: "caret-down"
                    filled: true
                    implicitSize: 14
                    color: Looks.colors.subfg
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        clip: true

        RowLayout {
            Layout.fillWidth: true
            spacing: calCard.colSpacing

            Repeater {
                model: 7

                delegate: Item {
                    id: dowCell

                    required property int index

                    readonly property date sampleDate: DateUtils.getIthDayDateOfSameWeek(
                        monthGrid.todayDate,
                        dowCell.index,
                        calCard.locale?.firstDayOfWeek ?? 1
                    )

                    implicitWidth: calCard.cellSize
                    implicitHeight: 26

                    WText {
                        anchors.centerIn: parent
                        text: calCard.locale.toString(dowCell.sampleDate, "ddd").substring(0, 2)
                        font.pixelSize: Looks.font.pixelSize.normal
                        font.weight: Looks.font.weight.strong
                        color: Looks.colors.fg
                    }
                }
            }
        }

        CalendarView {
            id: monthGrid

            Layout.fillWidth: true
            locale: calCard.locale
            todayDate: calCard.services?.clock?.date ?? new Date()
            buttonSize: calCard.cellSize
            buttonSpacing: calCard.colSpacing
            buttonVerticalSpacing: 2
            verticalPadding: 2

            delegate: WButton {
                id: dayBtn

                required property var model

                checked: Boolean(dayBtn.model.today)
                enabled: hovered || checked || dayBtn.model.month === monthGrid.focusedMonth
                implicitWidth: calCard.cellSize
                implicitHeight: calCard.cellSize
                horizontalPadding: 0
                verticalPadding: 0
                radius: Math.round(calCard.cellSize / 2)

                contentItem: Item {
                    WText {
                        anchors.centerIn: parent
                        text: String(dayBtn.model.day)
                        color: dayBtn.fgColor
                        font.pixelSize: Looks.font.pixelSize.normal
                        font.weight: dayBtn.checked ? Looks.font.weight.strong : Looks.font.weight.regular
                    }
                }
            }
        }
    }
}
