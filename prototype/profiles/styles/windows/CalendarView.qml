// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property Component delegate: Text {
        required property var model

        text: String(model.day)
    }

    property int paddingWeeks: 2
    property var locale: Qt.locale()

    property int weeksPerScroll: 1
    property real targetWeekDiff: 0
    property real weekDiff: root.targetWeekDiff
    property int contentWeekDiff: Math.trunc(root.weekDiff)
    property bool scrolling: false
    // The weeks above and below only show while it scrolls: made when the panel rests, not before its first picture
    property bool whole: false

    readonly property int millisPerWeek: 7 * 24 * 60 * 60 * 1000
    readonly property int totalWeeks: 6 + (root.paddingWeeks * 2)
    readonly property int focusedWeekIndex: 2
    readonly property int focusDayOfWeekIndex: 6

    property date todayDate: Looks.services?.clock?.date ?? new Date()
    property date dateInFirstWeek: {
        const currentDate = root.todayDate;
        const firstDayThisMonth = new Date(currentDate.getFullYear(), currentDate.getMonth(), 1);
        return new Date(firstDayThisMonth.getTime() - (root.paddingWeeks * root.millisPerWeek) + root.contentWeekDiff * root.millisPerWeek);
    }
    property date focusedDate: {
        const addedTime = (root.paddingWeeks + root.focusedWeekIndex) * root.millisPerWeek;
        const dateInTargetWeek = new Date(root.dateInFirstWeek.getTime() + addedTime);
        const firstDay = root.locale?.firstDayOfWeek ?? 1;
        return DateUtils.getIthDayDateOfSameWeek(dateInTargetWeek, root.focusDayOfWeekIndex, firstDay);
    }
    property int focusedMonth: root.focusedDate.getMonth() + 1

    property real verticalPadding: 0
    property real buttonSize: 40
    property real buttonSpacing: 2
    property real buttonVerticalSpacing: root.buttonSpacing

    function scrollMonthsAndSnap(x: int): void {
        const focusedDate = root.focusedDate;
        const targetDate = new Date(focusedDate.getFullYear(), focusedDate.getMonth() + x, 1);
        const currentFirstShownDate = new Date(root.dateInFirstWeek.getTime() + (root.paddingWeeks * root.millisPerWeek));
        const diffMillis = targetDate.getTime() - currentFirstShownDate.getTime();
        const diffWeeks = Math.round(diffMillis / root.millisPerWeek);
        root.targetWeekDiff += diffWeeks;
    }

    implicitHeight: (6 * root.buttonSize) + (5 * root.buttonVerticalSpacing) + (2 * root.verticalPadding)
    implicitWidth: weeksColumn.implicitWidth
    clip: true

    Behavior on weekDiff {
        Move {
            ms: 250
            curve: Motion.scroll
        }
    }

    Timer {
        id: scrollAnimationCheckTimer

        interval: 30
        onTriggered: root.scrolling = false
    }

    onTargetWeekDiffChanged: root.whole = true
    onWeekDiffChanged: {
        root.scrolling = true;
        scrollAnimationCheckTimer.restart();
    }

    Timer {
        interval: 700
        running: !root.whole
        onTriggered: root.whole = true
    }

    MouseArea {
        anchors.fill: parent
        onWheel: wheel => {
            root.targetWeekDiff += wheel.angleDelta.y / 120 * -root.weeksPerScroll;
        }
    }

    ColumnLayout {
        id: weeksColumn

        anchors {
            left: parent.left
            right: parent.right
        }
        y: {
            const spacePerExtraRow = root.buttonSize + root.buttonVerticalSpacing;
            const origin = -(spacePerExtraRow * root.paddingWeeks);
            const diff = root.weekDiff * spacePerExtraRow;
            return origin + (-diff % spacePerExtraRow) + root.verticalPadding;
        }
        spacing: root.buttonVerticalSpacing

        Repeater {
            model: root.totalWeeks

            Loader {
                id: week

                required property int index
                readonly property bool shows: week.index >= root.paddingWeeks && week.index < root.paddingWeeks + 6

                Layout.fillWidth: true
                Layout.preferredHeight: root.buttonSize
                active: week.shows || root.whole
                asynchronous: !week.shows && !root.scrolling

                sourceComponent: WeekRow {
                    locale: root.locale
                    todayDate: root.todayDate
                    date: new Date(root.dateInFirstWeek.getTime() + (week.index * root.millisPerWeek))
                    spacing: root.buttonSpacing
                    delegate: root.delegate
                }
            }
        }
    }
}
