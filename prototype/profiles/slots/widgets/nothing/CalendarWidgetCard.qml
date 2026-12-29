// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Calendar widget card: uppercase month, Doto day header,
// Monday-first grid, month navigation, and single red dot / inverted today marker.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/nothing"

Rectangle {
    id: calCard

    required property var services
    required property GlyphTheme theme

    property int monthOffset: 0

    readonly property var locale: Qt.locale(String(calCard.services?.i18n?.locale || "en_US"))
    readonly property date todayDate: calCard.services?.clock?.date ?? new Date()
    readonly property int todayYear: calCard.todayDate.getFullYear()
    readonly property int todayMonth: calCard.todayDate.getMonth()
    readonly property int todayDay: calCard.todayDate.getDate()
    readonly property date viewMonthDate: new Date(calCard.todayYear, calCard.todayMonth + calCard.monthOffset, 1)
    readonly property int viewYear: calCard.viewMonthDate.getFullYear()
    readonly property int viewMonth: calCard.viewMonthDate.getMonth()
    // Monday-first leading offset (0 = Mon .. 6 = Sun)
    readonly property int leadingDays: (calCard.viewMonthDate.getDay() + 6) % 7
    readonly property int daysInViewMonth: new Date(calCard.viewYear, calCard.viewMonth + 1, 0).getDate()
    readonly property int daysInPrevMonth: new Date(calCard.viewYear, calCard.viewMonth, 0).getDate()

    readonly property var weekdayHeaders: {
        const out = [];
        for (let d = 1; d <= 7; d++) {
            const raw = String(calCard.locale.standaloneDayName(d, Locale.NarrowFormat) || "");
            out.push(raw !== "" ? raw.toUpperCase() : ["M", "T", "W", "T", "F", "S", "S"][d - 1]);
        }
        return out;
    }

    readonly property var dayCells: {
        const cells = [];
        const total = calCard.leadingDays + calCard.daysInViewMonth > 35 ? 42 : 35;
        for (let i = 0; i < total; i++) {
            const dayNum = i - calCard.leadingDays + 1;
            let label = 0;
            let inMonth = true;
            let isToday = false;
            if (dayNum < 1) {
                label = calCard.daysInPrevMonth + dayNum;
                inMonth = false;
            } else if (dayNum > calCard.daysInViewMonth) {
                label = dayNum - calCard.daysInViewMonth;
                inMonth = false;
            } else {
                label = dayNum;
                isToday = (calCard.viewYear === calCard.todayYear
                    && calCard.viewMonth === calCard.todayMonth
                    && dayNum === calCard.todayDay);
            }
            cells.push({ day: label, inMonth: inMonth, isToday: isToday });
        }
        return cells;
    }

    implicitHeight: calCol.implicitHeight + 32
    radius: 24
    color: calCard.theme.s1
    border {
        width: 1
        color: calCard.theme.s3
    }

    ColumnLayout {
        id: calCol

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 16
        }
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                GlyphLabel {
                    text: calCard.locale.toString(calCard.viewMonthDate, "MMMM yyyy")
                    px: 10
                    color: calCard.theme.grey
                }

                GlyphNum {
                    text: String(calCard.todayDay).padStart(2, "0")
                    px: 28
                    color: calCard.theme.fg
                }
            }

            Rectangle {
                visible: calCard.monthOffset !== 0
                Layout.alignment: Qt.AlignVCenter
                radius: 12
                color: todayMa.containsMouse ? calCard.theme.fg : calCard.theme.s2
                border {
                    width: 1
                    color: todayMa.containsMouse ? calCard.theme.fg : calCard.theme.s3
                }
                implicitWidth: todayLbl.implicitWidth + 14
                implicitHeight: 24

                GlyphLabel {
                    id: todayLbl

                    anchors.centerIn: parent
                    text: calCard.services?.i18n ? calCard.services.i18n.tr("today") : "today"
                    px: 9
                    color: todayMa.containsMouse ? calCard.theme.ink : calCard.theme.fg
                }

                MouseArea {
                    id: todayMa

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: calCard.monthOffset = 0
                }
            }

            NavBtn {
                symbol: "‹"
                onClicked: calCard.monthOffset -= 1
            }

            NavBtn {
                symbol: "›"
                onClicked: calCard.monthOffset += 1
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 7
            columnSpacing: 4
            rowSpacing: 4

            Repeater {
                model: calCard.weekdayHeaders

                delegate: Item {
                    id: hdrCell

                    required property string modelData

                    Layout.fillWidth: true
                    implicitHeight: 20

                    GlyphLabel {
                        anchors.centerIn: parent
                        text: hdrCell.modelData
                        px: 9
                        color: calCard.theme.grey
                    }
                }
            }

            Repeater {
                model: calCard.dayCells.length

                delegate: Item {
                    id: cellItem

                    required property int index

                    readonly property var entry: calCard.dayCells[cellItem.index] ?? ({ day: 1, inMonth: false, isToday: false })

                    Layout.fillWidth: true
                    implicitHeight: 28

                    Rectangle {
                        anchors.centerIn: parent
                        width: 28
                        height: 28
                        radius: 14
                        color: cellItem.entry.isToday ? calCard.theme.fg : "transparent"

                        Text {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: cellItem.entry.isToday ? -2 : 0
                            textFormat: Text.PlainText
                            text: String(cellItem.entry.day)
                            color: cellItem.entry.isToday
                                ? calCard.theme.ink
                                : (cellItem.entry.inMonth ? calCard.theme.fg : calCard.theme.mute)
                            font {
                                family: calCard.theme.fonts.mono
                                pixelSize: 11
                                weight: cellItem.entry.isToday ? Font.Bold : Font.Normal
                            }
                        }

                        Rectangle {
                            visible: cellItem.entry.isToday
                            anchors {
                                horizontalCenter: parent.horizontalCenter
                                bottom: parent.bottom
                                bottomMargin: 3
                            }
                            width: 3
                            height: 3
                            radius: 1.5
                            color: calCard.theme.accent
                        }
                    }
                }
            }
        }
    }

    component NavBtn: Rectangle {
        id: navBtn

        required property string symbol
        signal clicked()

        Layout.alignment: Qt.AlignVCenter
        implicitWidth: 26
        implicitHeight: 26
        radius: 13
        color: navMa.containsMouse ? calCard.theme.fg : calCard.theme.s2
        border {
            width: 1
            color: navMa.containsMouse ? calCard.theme.fg : calCard.theme.s3
        }

        Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: navBtn.symbol
            color: navMa.containsMouse ? calCard.theme.ink : calCard.theme.fg
            font {
                family: calCard.theme.fonts.mono
                pixelSize: 14
            }
        }

        MouseArea {
            id: navMa

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: navBtn.clicked()
        }
    }
}
