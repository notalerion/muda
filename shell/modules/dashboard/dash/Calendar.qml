pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import M3Shapes
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.components.effects
import qs.pieces
import qs.services
import qs.modules.nexus

CustomMouseArea {
    id: root

    required property ScreenState screenState

    property int shown: root.screenState.dashboardMonthsAway

    readonly property int animDirection: root.screenState.dashboardMonthsAway > root.shown ? -1 : 1
    property real animTranslate
    property real animOpacity: 1

    function onWheel(event: WheelEvent): void {
        if (event.angleDelta.y > 0)
            screenState.dashboardMonthsAway--;
        else if (event.angleDelta.y < 0)
            screenState.dashboardMonthsAway++;
    }

    anchors.left: parent.left
    anchors.right: parent.right
    implicitHeight: inner.implicitHeight + inner.anchors.margins * 2

    acceptedButtons: Qt.MiddleButton
    onClicked: root.screenState.dashboardMonthsAway = 0

    Month {
        id: month

        now: Time.date
        locale: Tr.locale
        shift: root.shown
    }

    Planned {
        id: planned

        calendar: dayPage.calendar
        from: month.days[0].key
        to: month.days[41].key
        live: root.screenState.dashboard
    }

    OtherPlaces {
        id: places

        services: SettingsKit.services
        now: Time.date
        live: root.screenState.dashboard
    }

    DayPage {
        id: dayPage

        z: 1
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        services: SettingsKit.services
        live: root.screenState.dashboard
        onShownChanged: {
            root.screenState.dashboardTyping = dayPage.shown;
            if (dayPage.shown)
                root.screenState.dashboardKeysWanted();
        }
    }

    Component.onDestruction: {
        if (dayPage.shown)
            root.screenState.dashboardTyping = false;
    }

    Anim {
        id: trOutAnim

        running: false
        target: root
        property: "animTranslate"
        to: root.Tokens.padding.extraLarge * root.animDirection
        type: Anim.FastSpatial
    }

    Behavior on shown {
        SequentialAnimation {
            ParallelAnimation {
                ScriptAction {
                    script: Qt.callLater(() => trOutAnim.start())
                }
                Anim {
                    target: root
                    property: "animOpacity"
                    to: 0
                    type: Anim.FastEffects
                }
            }
            ScriptAction {
                script: {
                    trOutAnim.complete();
                    root.animTranslate = root.Tokens.padding.extraLarge * -root.animDirection;
                }
            }
            PropertyAction {}
            ParallelAnimation {
                Anim {
                    target: root
                    property: "animTranslate"
                    to: 0
                    type: Anim.DefaultSpatial
                }
                Anim {
                    target: root
                    property: "animOpacity"
                    to: 1
                    type: Anim.DefaultEffects
                }
            }
        }
    }

    ColumnLayout {
        id: inner

        opacity: dayPage.shown ? 0 : 1
        enabled: !dayPage.shown
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.extraSmall

        RowLayout {
            id: monthNavigationRow

            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall

            IconButton {
                isRound: true
                icon: "chevron_left"
                type: IconButton.Text
                font: Tokens.font.icon.builders.small.weight(Font.Bold).build()
                padding: Tokens.padding.small
                onClicked: root.screenState.dashboardMonthsAway--
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                implicitWidth: monthYearDisplay.implicitWidth + Tokens.padding.large * 2
                implicitHeight: monthYearDisplay.implicitHeight + Tokens.padding.extraSmall * 2

                StateLayer {
                    color: Colours.palette.primary
                    radius: pressed ? Tokens.rounding.small : height / 2
                    disabled: root.screenState.dashboardMonthsAway === 0
                    onClicked: root.screenState.dashboardMonthsAway = 0

                    Behavior on radius {
                        Anim {
                            type: Anim.DefaultEffects
                        }
                    }
                }

                StyledText {
                    id: monthYearDisplay

                    opacity: root.animOpacity
                    transform: Translate {
                        x: root.animTranslate
                    }

                    anchors.centerIn: parent
                    text: `${Tr.locale.standaloneMonthName(month.month)} ${month.year}`
                    color: Colours.palette.primary
                    font: Tokens.font.title.builders.small.capitalisation(Font.Capitalize).build()
                }
            }

            IconButton {
                isRound: true
                icon: "chevron_right"
                type: IconButton.Text
                font: Tokens.font.icon.builders.small.weight(Font.Bold).build()
                padding: Tokens.padding.small
                onClicked: root.screenState.dashboardMonthsAway++
            }
        }

        RowLayout {
            Layout.fillWidth: true
            uniformCellSizes: true
            spacing: grid.spacing

            Repeater {
                model: 7

                StyledText {
                    required property int index
                    readonly property int day: (month.first + index) % 7

                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: Tr.locale.standaloneDayName(day, Locale.ShortFormat).slice(0, 3) // some languages write the whole word
                    font: Tokens.font.body.builders.small.weight(Font.Medium).build()
                    color: (day === 0 || day === 6) ? Colours.palette.tertiary : Colours.palette.onSurface
                }
            }
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: grid.implicitHeight

            opacity: root.animOpacity
            transform: Translate {
                x: root.animTranslate
            }

            Grid {
                id: grid

                anchors.fill: parent
                columns: 7
                spacing: 3

                Repeater {
                    id: cells

                    model: 42

                    Item {
                        id: dayItem

                        required property int index
                        readonly property var at: month.days[dayItem.index]

                        width: (grid.width - 6 * grid.spacing) / 7
                        implicitWidth: implicitHeight
                        implicitHeight: text.implicitHeight + Tokens.padding.small

                        StateLayer {
                            radius: height / 2
                            tab: dayItem.at.now
                            disabled: !dayPage.can
                            onClicked: dayPage.show(dayItem.at.key)
                        }

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            visible: planned.marked.has(dayItem.at.key)
                            width: 4
                            height: 4
                            radius: 2
                            color: Colours.palette.primary
                        }

                        StyledText {
                            id: text

                            anchors.centerIn: parent

                            horizontalAlignment: Text.AlignHCenter
                            text: Tr.locale.toString(dayItem.at.day)
                            color: dayItem.at.weekday % 6 === 0 ? Colours.palette.tertiary : Colours.palette.onSurfaceVariant
                            opacity: dayItem.at.now || dayItem.at.own ? 1 : 0.4
                            font: Tokens.font.body.small
                        }
                    }
                }
            }

            MaterialShape {
                id: todayIndicator

                readonly property Item todayItem: cells.count > 0 ? cells.itemAt(month.days.findIndex(d => d.now)) : null
                property Item today

                onTodayItemChanged: {
                    if (todayItem)
                        today = todayItem;
                }

                x: today ? today.x + (today.width - implicitWidth) / 2 : 0
                y: today ? today.y - Tokens.padding.extraSmall - 1 : 0

                implicitSize: today ? Math.max(today.implicitWidth, today.implicitHeight) + Tokens.padding.extraSmall * 2 : 0
                shape: MaterialShape.Sunny

                clip: true
                color: Colours.palette.primary

                opacity: todayItem ? 1 : 0

                Colouriser {
                    x: -todayIndicator.x
                    y: -todayIndicator.y

                    implicitWidth: grid.width
                    implicitHeight: grid.height

                    source: grid
                    sourceColor: Colours.palette.onSurface
                    colorizationColor: Colours.palette.onPrimary
                }
            }
        }

        Repeater {
            model: places.zones

            RowLayout {
                id: place

                required property string modelData
                readonly property var there: places.at(place.modelData)

                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.small
                Layout.rightMargin: Tokens.padding.small
                spacing: Tokens.spacing.small

                StyledText {
                    Layout.fillWidth: true
                    text: place.there.name
                    elide: Text.ElideRight
                    color: Colours.palette.onSurfaceVariant
                    font: Tokens.font.body.small
                }

                StyledText {
                    visible: text !== ""
                    text: place.there.day
                    color: Colours.palette.tertiary
                    font: Tokens.font.body.small
                }

                StyledText {
                    text: place.there.time
                    color: Colours.palette.onSurface
                    font: Tokens.font.body.builders.small.weight(Font.Medium).build()
                }
            }
        }
    }
}
