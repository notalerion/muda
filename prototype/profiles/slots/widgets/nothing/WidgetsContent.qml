// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Widgets bento drawer: responsive 2-column (landscape) / 1-column (portrait)
// with stats & uptime subscriptions strictly gated to open lifetime.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/nothing"

Item {
    id: root

    required property var services
    required property GlyphTheme theme
    required property var bus
    property string screenName: ""
    property bool startOpen: false
    property real availableWidth: 1896
    property real availableHeight: 1000

    property bool statsSubscribed: false
    property bool uptimeSubscribed: false
    property real openProgress: 0

    signal closeRequested()
    signal closed()

    readonly property var locale: Qt.locale(String(root.services?.i18n?.locale || "en_US"))
    readonly property bool isPortrait: root.availableHeight > root.availableWidth
    readonly property int boardPadding: 20
    readonly property int columnGap: 14
    readonly property int boardWidth: Math.max(
        320,
        Math.min(720, Math.round(root.availableWidth))
    )
    readonly property bool twoColumns: root.boardWidth >= 620
    readonly property int maxBoardHeight: Math.max(360, Math.round(root.availableHeight))
    readonly property int naturalBoardHeight: Math.round(
        headerBar.implicitHeight + 16 + cardsGrid.implicitHeight + root.boardPadding * 2 + 4
    )
    readonly property int boardHeight: root.isPortrait
        ? Math.min(root.maxBoardHeight, Math.max(580, root.naturalBoardHeight))
        : Math.min(root.maxBoardHeight, Math.max(620, root.naturalBoardHeight))
    readonly property int cardColumnWidth: root.twoColumns
        ? Math.floor((root.boardWidth - root.boardPadding * 2 - root.columnGap) / 2)
        : (root.boardWidth - root.boardPadding * 2)

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function acquireSubscriptions(): void {
        if (!root.statsSubscribed && root.services?.system?.setStatsActive) {
            root.services.system.setStatsActive(true);
            root.statsSubscribed = true;
        }
        if (!root.uptimeSubscribed && root.services?.system?.setUptimeActive) {
            root.services.system.setUptimeActive(true);
            root.uptimeSubscribed = true;
        }
    }

    function releaseSubscriptions(): void {
        if (root.statsSubscribed) {
            root.statsSubscribed = false;
            if (root.services?.system?.setStatsActive)
                root.services.system.setStatsActive(false);
        }
        if (root.uptimeSubscribed) {
            root.uptimeSubscribed = false;
            if (root.services?.system?.setUptimeActive)
                root.services.system.setUptimeActive(false);
        }
    }

    function open(): void {
        closeAnim.stop();
        boardFlick.contentY = 0;
        root.acquireSubscriptions();
        root.openProgress = 0;
        openAnim.start();
    }

    function close(): void {
        openAnim.stop();
        if (!closeAnim.running)
            closeAnim.start();
    }

    implicitWidth: root.boardWidth
    implicitHeight: root.boardHeight
    width: root.boardWidth
    height: root.boardHeight

    Component.onCompleted: {
        if (root.startOpen)
            root.open();
    }
    Component.onDestruction: root.releaseSubscriptions()
    onClosed: root.releaseSubscriptions()

    NumberAnimation {
        id: openAnim

        target: root
        property: "openProgress"
        to: 1
        duration: 180
        easing.type: Easing.OutCubic
    }

    SequentialAnimation {
        id: closeAnim

        NumberAnimation {
            target: root
            property: "openProgress"
            to: 0
            duration: 140
            easing.type: Easing.InCubic
        }
        ScriptAction {
            script: root.closed()
        }
    }

    Rectangle {
        id: boardFrame

        anchors.fill: parent
        transform: Translate {
            x: Math.round((1 - root.openProgress) * -28)
        }
        opacity: root.openProgress
        radius: 28
        color: root.theme.bg
        border {
            width: 1
            color: root.theme.s3
        }
        clip: true

        MouseArea {
            anchors.fill: parent
            onClicked: event => event.accepted = true
        }

        ColumnLayout {
            anchors {
                fill: parent
                margins: root.boardPadding
            }
            spacing: 16

            // Header: DotMark + Date + Doto Clock + Refresh + Close
            RowLayout {
                id: headerBar

                Layout.fillWidth: true
                spacing: 12

                DotMark {
                    Layout.alignment: Qt.AlignVCenter
                    dotColor: root.theme.fg
                    centerColor: root.theme.accent
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    GlyphLabel {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.locale.toString(root.services?.clock?.date ?? new Date(), "dddd · d MMMM")
                        px: 10
                        color: root.theme.grey
                    }

                    GlyphNum {
                        text: {
                            const t = String(root.services?.clock?.timeText ?? "");
                            return t !== "" ? t : Qt.formatTime(new Date(), "HH:mm");
                        }
                        px: 26
                        color: root.theme.fg
                    }
                }

                // Refresh weather pill
                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 32
                    implicitHeight: 32
                    radius: 16
                    color: refreshMa.containsMouse ? root.theme.fg : root.theme.s1
                    border {
                        width: 1
                        color: refreshMa.containsMouse ? root.theme.fg : root.theme.s3
                    }

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "↻"
                        color: refreshMa.containsMouse ? root.theme.ink : root.theme.fg
                        font {
                            family: root.theme.fonts.mono
                            pixelSize: 15
                        }
                    }

                    MouseArea {
                        id: refreshMa

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.services?.weather?.reload)
                                root.services.weather.reload();
                        }
                    }
                }

                // Close pill
                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 32
                    implicitHeight: 32
                    radius: 16
                    color: closeMa.containsMouse ? root.theme.fg : root.theme.s1
                    border {
                        width: 1
                        color: closeMa.containsMouse ? root.theme.fg : root.theme.s3
                    }

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "×"
                        color: closeMa.containsMouse ? root.theme.ink : root.theme.fg
                        font {
                            family: root.theme.fonts.mono
                            pixelSize: 15
                        }
                    }

                    MouseArea {
                        id: closeMa

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeRequested()
                    }
                }
            }

            Flickable {
                id: boardFlick

                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: cardsGrid.implicitHeight
                interactive: contentHeight > height
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                GridLayout {
                    id: cardsGrid

                    width: boardFlick.width
                    columns: root.twoColumns ? 2 : 1
                    columnSpacing: root.columnGap
                    rowSpacing: root.columnGap

                    ColumnLayout {
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: root.cardColumnWidth
                        Layout.fillWidth: true
                        spacing: root.columnGap

                        WeatherWidgetCard {
                            Layout.fillWidth: true
                            services: root.services
                            theme: root.theme
                        }

                        CalendarWidgetCard {
                            Layout.fillWidth: true
                            services: root.services
                            theme: root.theme
                        }
                    }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: root.cardColumnWidth
                        Layout.fillWidth: true
                        spacing: root.columnGap

                        SystemWidgetCard {
                            Layout.fillWidth: true
                            services: root.services
                            theme: root.theme
                        }

                        ActivityWidgetCard {
                            Layout.fillWidth: true
                            services: root.services
                            theme: root.theme
                            bus: root.bus
                            screenName: root.screenName
                        }
                    }
                }
            }
        }
    }
}
