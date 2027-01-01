// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces

Item {
    id: root

    property alias locale: present.locale
    readonly property Month present: Month {
        id: present

        now: Looks.services?.clock?.date ?? new Date()
    }

    property int paddingWeeks: 2
    property int weeksPerScroll: 1
    property real targetWeekDiff: 0
    property real weekDiff: root.targetWeekDiff
    readonly property int contentWeekDiff: Math.trunc(root.weekDiff)
    readonly property int base: Days.weekWhereMonthBegins(present.year, present.month, present.first)
    readonly property var focused: root.titleOf(root.contentWeekDiff)
    readonly property var aim: root.titleOf(Math.trunc(root.targetWeekDiff))
    property var marked: new Set()
    // The weeks above and below only show while it scrolls: made when the panel rests, not before its first picture
    property bool whole: false

    property real verticalPadding: 0
    property real buttonSize: 40
    property real buttonSpacing: 2
    property real buttonVerticalSpacing: root.buttonSpacing

    signal picked(day: string)

    function titleOf(diff: int): var {
        return Days.week(root.base + diff + 2, present.first, "")[6];
    }

    function show(year: int, month: int): void {
        root.targetWeekDiff = Days.weekWhereMonthBegins(year, month, present.first) - root.base;
    }

    function turn(by: int): void {
        const at = root.titleOf(Math.trunc(root.targetWeekDiff));
        root.show(at.year, at.month + by);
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

    onTargetWeekDiffChanged: root.whole = true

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
            model: 6 + root.paddingWeeks * 2

            Loader {
                id: week

                required property int index
                readonly property bool shows: week.index >= root.paddingWeeks && week.index < root.paddingWeeks + 6
                readonly property var days: Days.week(root.base + root.contentWeekDiff + week.index - root.paddingWeeks, present.first, present.today)

                Layout.fillWidth: true
                Layout.preferredHeight: root.buttonSize
                active: week.shows || root.whole
                asynchronous: !week.shows && root.targetWeekDiff === 0

                sourceComponent: RowLayout {
                    spacing: root.buttonSpacing

                    Repeater {
                        model: 7

                        WButton {
                            id: button

                            required property int index
                            readonly property var at: week.days[button.index]

                            checked: button.at.now
                            enabled: hovered || checked || button.at.month === root.focused.month
                            implicitWidth: root.buttonSize
                            implicitHeight: root.buttonSize
                            radius: height / 2
                            onClicked: root.picked(button.at.key)

                            contentItem: Item {
                                WText {
                                    anchors.centerIn: parent
                                    text: String(button.at.day)
                                    font.pixelSize: Looks.font.pixelSize.large
                                    color: button.fgColor
                                }

                                Rectangle {
                                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 }
                                    visible: root.marked.has(button.at.key)
                                    width: 4
                                    height: 4
                                    radius: 2
                                    color: button.checked ? button.fgColor : Looks.colors.accent
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
