// Adapted from end-4/dots-hyprland (waffle/notificationCenter/CalendarWidget.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.pieces
import "../../../styles/windows"

BodyRectangle {
    id: root

    required property var services
    property bool live: true
    property bool collapsed: false
    property bool force2CharDayOfWeek: true

    // 0 days, 1 months, 2 years: the title zooms out, a choice zooms in again
    property int level: 0
    property int shownYear: calendarView.focused.year
    readonly property int decade: Math.floor(root.shownYear / 10) * 10

    function resetToToday(): void {
        dayPage.rest();
        root.level = 0;
        calendarView.show(calendarView.present.year, calendarView.present.month);
        root.shownYear = calendarView.present.year;
    }

    function step(by: int): void {
        if (root.level === 0)
            calendarView.turn(by);
        else
            root.shownYear += by * (root.level === 1 ? 1 : 10);
    }

    function zoomOut(): void {
        if (root.level === 0)
            root.shownYear = calendarView.focused.year;
        root.level = Math.min(2, root.level + 1);
    }

    function pick(year: int, month: int): void {
        if (root.level === 2) {
            root.shownYear = year;
            root.level = 1;
            return;
        }
        calendarView.show(year, month);
        root.level = 0;
    }

    property var locale: Qt.locale(String(root.services?.i18n?.locale || "en_US"))

    implicitHeight: root.collapsed ? 0 : contentColumn.implicitHeight
    implicitWidth: contentColumn.implicitWidth
    clip: true
    visible: height > 0 || !root.collapsed

    Behavior on implicitHeight {
        Move {
            ms: 250
        }
    }

    Planned {
        id: planned

        readonly property var aim: calendarView.aim

        calendar: dayPage.calendar
        from: Days.key(new Date(planned.aim.year, planned.aim.month - 1, 1, 12))
        to: Days.key(new Date(planned.aim.year, planned.aim.month + 2, 0, 12))
        live: root.live && !root.collapsed
    }

    DayPage {
        id: dayPage

        z: 1
        anchors { fill: parent; margins: 14 }
        services: root.services
        live: root.live && !root.collapsed
    }

    ColumnLayout {
        id: contentColumn

        width: root.width
        opacity: dayPage.shown ? 0 : 1
        enabled: !dayPage.shown
        spacing: 13

        CalendarHeader {
            Layout.topMargin: 14
            Layout.fillWidth: true
        }

        ColumnLayout {
            id: daysPage

            Layout.fillWidth: true
            opacity: root.level === 0 ? 1 : 0
            enabled: root.level === 0
            scale: root.level === 0 ? 1 : 0.85
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            spacing: 8

            Behavior on opacity {
                Fade {}
            }
            Behavior on scale {
                Move {}
            }

            Row {
                Layout.fillWidth: true
                spacing: calendarView.buttonSpacing

                Repeater {
                    model: 7

                    Item {
                        id: dayOfWeekItem

                        required property int index

                        height: 30
                        width: calendarView.buttonSize

                        WText {
                            anchors.centerIn: parent
                            text: {
                                const raw = root.locale.standaloneDayName((calendarView.present.first + dayOfWeekItem.index) % 7, Locale.ShortFormat);
                                return root.force2CharDayOfWeek ? raw.substring(0, 2) : raw;
                            }
                            color: Looks.colors.fg
                            font.weight: Looks.font.weight.strong
                        }
                    }
                }
            }

            CalendarView {
                id: calendarView

                Layout.fillWidth: true
                locale: root.locale
                verticalPadding: 2
                buttonSize: 44
                buttonSpacing: (daysPage.width - 7 * buttonSize) / 6
                buttonVerticalSpacing: 1
                marked: planned.marked
                onPicked: day => dayPage.show(day)
            }
        }
    }

    // Months or years, four by four, over the days
    Grid {
        id: bigCells

        readonly property real cell: 72

        x: (root.width - width) / 2
        y: daysPage.y + (daysPage.height - height) / 2
        columns: 4
        columnSpacing: (daysPage.width - 4 * bigCells.cell) / 3
        rowSpacing: 4
        opacity: root.level > 0 ? 1 : 0
        visible: opacity > 0
        scale: root.level > 0 ? 1 : 1.2

        Behavior on opacity {
            Fade {}
        }
        Behavior on scale {
            Move {}
        }

        Repeater {
            model: root.level === 0 ? 0 : 16

            delegate: WButton {
                id: bigCell

                required property int index
                readonly property int year: root.level === 1 ? root.shownYear + Math.floor(bigCell.index / 12) : root.decade + bigCell.index
                readonly property int month: root.level === 1 ? bigCell.index % 12 : 0
                readonly property bool outside: root.level === 1 ? bigCell.index > 11 : bigCell.index > 9

                implicitWidth: bigCells.cell
                implicitHeight: bigCells.cell
                radius: height / 2
                checked: bigCell.year === calendarView.present.year && (root.level === 2 || bigCell.month === calendarView.present.month)
                onClicked: root.pick(bigCell.year, bigCell.month)

                contentItem: Item {
                    WText {
                        anchors.centerIn: parent
                        text: root.level === 1 ? root.locale.standaloneMonthName(bigCell.month, Locale.ShortFormat) : String(bigCell.year)
                        font.pixelSize: Looks.font.pixelSize.large
                        color: bigCell.fgColor
                        opacity: bigCell.outside && !bigCell.checked ? 0.5 : 1
                    }
                }
            }
        }
    }

    component CalendarHeader: RowLayout {
        Layout.leftMargin: 8
        Layout.rightMargin: 10
        spacing: 11

        WBorderlessButton {
            Layout.fillWidth: true
            implicitHeight: 34
            enabled: root.level < 2
            onClicked: root.zoomOut()

            contentItem: Item {
                WText {
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    horizontalAlignment: Text.AlignLeft
                    verticalAlignment: Text.AlignVCenter
                    text: root.level === 0 ? root.locale.toString(calendarView.focused.date, "MMMM yyyy") : root.level === 1 ? String(root.shownYear) : `${root.decade} - ${root.decade + 9}`
                    font.pixelSize: Looks.font.pixelSize.large
                    font.weight: Looks.font.weight.strong
                }
            }
        }

        ScrollMonthButton {
            scrollDown: false
        }

        ScrollMonthButton {
            scrollDown: true
        }
    }

    component ScrollMonthButton: WBorderlessButton {
        id: scrollMonthButton

        required property bool scrollDown

        Layout.alignment: Qt.AlignVCenter
        implicitWidth: 32
        implicitHeight: 34
        onClicked: root.step(scrollMonthButton.scrollDown ? 1 : -1)

        contentItem: Item {
            FluentIcon {
                anchors.centerIn: parent
                genuine: true
                filled: true
                implicitSize: 8
                color: Looks.colors.subfg
                icon: scrollMonthButton.scrollDown ? "caret-down" : "caret-up"
            }
        }
    }
}
