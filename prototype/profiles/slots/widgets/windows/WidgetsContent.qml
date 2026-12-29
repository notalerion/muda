// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import "../../../styles/windows"

Item {
    id: root

    signal closed

    required property var services
    required property var bus
    property string screenName: ""
    property bool barAtBottom: true
    property real visualMargin: 12
    property bool startOpen: false
    property real openProgress: 0
    property real availableWidth: 1920
    property real availableHeight: 1032

    property bool statsSubscribed: false
    property bool uptimeSubscribed: false
    property bool showWeatherCard: true
    property bool showCalendarCard: true
    property bool showSystemCard: true
    property bool showActivityCard: true

    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : String(text)
    readonly property var locale: Qt.locale(String(root.services?.i18n?.locale || "en_US"))
    readonly property date currentDate: root.services?.clock?.date ?? new Date()
    readonly property string avatarSource: String(root.services?.system?.avatar ?? "")
    readonly property string displayName: String(root.services?.system?.displayName ?? "").trim()
    readonly property string userInitial: {
        const src = root.displayName !== "" ? root.displayName : String(root.services?.system?.user ?? "").trim();
        return (src !== "" && src.toLowerCase() !== "user") ? src.charAt(0).toUpperCase() : "";
    }
    readonly property string greetingText: {
        const h = root.currentDate.getHours();
        const base = (h >= 5 && h < 12)
            ? root.tr("Good morning")
            : ((h >= 12 && h < 17) ? root.tr("Good afternoon") : root.tr("Good evening"));
        if (root.displayName !== "") {
            const first = root.displayName.split(/\s+/)[0];
            if (first !== "")
                return `${base}, ${first}`;
        }
        return base;
    }
    readonly property bool isPortrait: root.availableHeight > root.availableWidth
    readonly property bool twoColumns: root.boardInnerWidth >= 600
    readonly property int boardPadding: 20
    readonly property int columnGap: 14
    readonly property int boardInnerWidth: Math.max(
        340,
        Math.min(684, Math.round(root.availableWidth - root.visualMargin * 2 - 2))
    )
    readonly property int maxAvailInnerHeight: Math.max(
        380,
        Math.round(root.availableHeight - root.visualMargin * 2 - 2)
    )
    readonly property int naturalInnerHeight: Math.round(
        headerBar.implicitHeight + 10 + subHeaderBar.implicitHeight + 12 + cardsGrid.implicitHeight + root.boardPadding * 2
    )
    readonly property int boardInnerHeight: root.isPortrait
        ? Math.min(root.maxAvailInnerHeight, Math.max(640, root.naturalInnerHeight))
        : root.maxAvailInnerHeight
    readonly property int cardColumnWidth: root.twoColumns
        ? Math.floor((root.boardInnerWidth - root.boardPadding * 2 - root.columnGap) / 2)
        : (root.boardInnerWidth - root.boardPadding * 2)
    readonly property bool anyCardVisible: root.showWeatherCard
        || root.showCalendarCard
        || root.showSystemCard
        || root.showActivityCard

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
        root.forceActiveFocus();
    }

    function close(): void {
        openAnim.stop();
        addWidgetsMenu.close();
        settingsMenu.close();
        if (!closeAnim.running)
            closeAnim.start();
    }

    implicitWidth: boardPane.implicitWidth + root.visualMargin * 2
    implicitHeight: boardPane.implicitHeight + root.visualMargin * 2

    focus: true
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            root.close();
            event.accepted = true;
        }
    }

    Component.onCompleted: {
        if (root.startOpen)
            root.open();
    }
    Component.onDestruction: releaseSubscriptions()
    onClosed: releaseSubscriptions()

    PropertyAnimation {
        id: openAnim

        target: root
        property: "openProgress"
        to: 1
        duration: 250
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0, 0, 0, 1, 1, 1]
    }

    SequentialAnimation {
        id: closeAnim

        PropertyAnimation {
            target: root
            property: "openProgress"
            to: 0
            duration: 167
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [1, 0, 1, 1, 1, 1]
        }
        ScriptAction {
            script: root.closed()
        }
    }

    WPane {
        id: boardPane

        anchors {
            left: parent.left
            top: parent.top
            bottom: parent.bottom
            margins: root.visualMargin
        }
        opacity: root.openProgress
        transform: Translate {
            x: -(1 - root.openProgress) * (boardPane.implicitWidth + root.visualMargin)
        }
        radius: Looks.radius.xLarge
        color: Looks.colors.bgPanelFooterBackground
        borderColor: Looks.colors.bg2Border

        contentItem: Item {
            id: boardSurface

            implicitWidth: root.boardInnerWidth
            implicitHeight: root.boardInnerHeight

            MouseArea {
                anchors.fill: parent
                onClicked: event => event.accepted = true
            }

            ColumnLayout {
                anchors {
                    fill: parent
                    margins: root.boardPadding
                }
                spacing: 10

                RowLayout {
                    id: headerBar

                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        spacing: 1

                        WText {
                            text: root.locale.toString(root.currentDate, "MMMM d")
                            color: Looks.colors.subfg
                            font.pixelSize: Looks.font.pixelSize.normal
                        }

                        WText {
                            text: root.greetingText
                            font.pixelSize: 22
                            font.weight: Looks.font.weight.strong
                            color: Looks.colors.fg
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    WPanelIconButton {
                        id: refreshBtn

                        implicitWidth: 32
                        implicitHeight: 32
                        horizontalPadding: 0
                        verticalPadding: 0
                        iconName: "arrow-clockwise"
                        iconSize: 16
                        onClicked: {
                            if (root.services?.weather?.reload)
                                root.services.weather.reload();
                        }

                        WToolTip {
                            text: root.tr("Refresh widgets")
                            visible: refreshBtn.hovered
                        }
                    }

                    WPanelIconButton {
                        id: settingsBtn

                        implicitWidth: 32
                        implicitHeight: 32
                        horizontalPadding: 0
                        verticalPadding: 0
                        iconName: "settings"
                        iconSize: 16
                        onClicked: {
                            if (settingsMenu.visible)
                                settingsMenu.close();
                            else
                                settingsMenu.popup(settingsBtn, 0, settingsBtn.height);
                        }

                        WToolTip {
                            text: root.tr("Widget settings")
                            visible: settingsBtn.hovered && !settingsMenu.visible
                        }
                    }

                    Rectangle {
                        id: avatarBadge

                        Layout.alignment: Qt.AlignVCenter
                        Layout.leftMargin: 2
                        implicitWidth: 32
                        implicitHeight: 32
                        radius: 16
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Looks.dark ? "#2B7CD3" : "#0078D4" }
                            GradientStop { position: 1.0; color: Looks.dark ? "#1B5299" : "#005A9E" }
                        }
                        border {
                            width: 1
                            color: Looks.dark ? "#33FFFFFF" : "#22000000"
                        }

                        Rectangle {
                            id: avatarMask

                            anchors.fill: parent
                            radius: 16
                            visible: false
                            layer.enabled: avatarImg.layer.enabled
                        }

                        Image {
                            id: avatarImg

                            anchors.fill: parent
                            asynchronous: true
                            cache: true
                            visible: root.avatarSource !== "" && status === Image.Ready
                            source: root.visible ? root.avatarSource : ""
                            sourceSize: Qt.size(64, 64)
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                            layer.enabled: root.visible && visible
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: avatarMask
                            }
                        }

                        WText {
                            anchors.centerIn: parent
                            visible: !avatarImg.visible && root.userInitial !== ""
                            text: root.userInitial
                            color: "#FFFFFF"
                            font.pixelSize: 14
                            font.weight: Looks.font.weight.strong
                        }

                        FluentIcon {
                            anchors.centerIn: parent
                            visible: !avatarImg.visible && root.userInitial === ""
                            icon: "person"
                            filled: true
                            implicitSize: 16
                            color: "#FFFFFF"
                        }
                    }
                }

                RowLayout {
                    id: subHeaderBar

                    Layout.fillWidth: true
                    spacing: 8

                    WText {
                        text: root.tr("Widgets")
                        font.pixelSize: Looks.font.pixelSize.large
                        font.weight: Looks.font.weight.strong
                        color: Looks.colors.fg
                    }

                    WPanelIconButton {
                        id: addBtn

                        implicitWidth: 28
                        implicitHeight: 28
                        horizontalPadding: 0
                        verticalPadding: 0
                        iconName: "add"
                        iconSize: 15
                        onClicked: {
                            if (addWidgetsMenu.visible)
                                addWidgetsMenu.close();
                            else
                                addWidgetsMenu.popup(addBtn, 0, addBtn.height);
                        }

                        WToolTip {
                            text: root.tr("Add widgets")
                            visible: addBtn.hovered && !addWidgetsMenu.visible
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }
                }

                StyledFlickable {
                    id: boardFlick

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: root.anyCardVisible ? cardsGrid.implicitHeight : emptyState.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: emptyState

                        visible: !root.anyCardVisible
                        width: boardFlick.width
                        spacing: 10

                        Item {
                            implicitHeight: 36
                        }

                        WText {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.tr("No pinned widgets")
                            color: Looks.colors.subfg
                            font.pixelSize: Looks.font.pixelSize.large
                        }

                        WBorderedButton {
                            Layout.alignment: Qt.AlignHCenter
                            implicitHeight: 32
                            leftPadding: 14
                            rightPadding: 14
                            text: root.tr("Add widgets")
                            onClicked: addWidgetsMenu.popup(addBtn, 0, addBtn.height)
                        }
                    }

                    GridLayout {
                        id: cardsGrid

                        visible: root.anyCardVisible
                        width: boardFlick.width
                        columns: root.twoColumns ? 2 : 1
                        columnSpacing: root.columnGap
                        rowSpacing: root.columnGap

                        ColumnLayout {
                            visible: root.showWeatherCard || root.showCalendarCard
                            Layout.alignment: Qt.AlignTop
                            Layout.preferredWidth: root.cardColumnWidth
                            Layout.fillWidth: true
                            spacing: root.columnGap

                            WeatherWidgetCard {
                                visible: root.showWeatherCard
                                Layout.fillWidth: true
                                services: root.services
                                onHideRequested: root.showWeatherCard = false
                            }

                            CalendarWidgetCard {
                                visible: root.showCalendarCard
                                Layout.fillWidth: true
                                services: root.services
                                onHideRequested: root.showCalendarCard = false
                            }
                        }

                        ColumnLayout {
                            visible: root.showSystemCard || root.showActivityCard
                            Layout.alignment: Qt.AlignTop
                            Layout.preferredWidth: root.cardColumnWidth
                            Layout.fillWidth: true
                            spacing: root.columnGap

                            SystemWidgetCard {
                                visible: root.showSystemCard
                                Layout.fillWidth: true
                                services: root.services
                                onHideRequested: root.showSystemCard = false
                            }

                            ActivityWidgetCard {
                                visible: root.showActivityCard
                                Layout.fillWidth: true
                                services: root.services
                                bus: root.bus
                                screenName: root.screenName
                                onHideRequested: root.showActivityCard = false
                            }
                        }
                    }
                }
            }
        }
    }

    WMenu {
        id: addWidgetsMenu

        downDirection: true
        hasIcons: true

        Action {
            icon.name: root.showWeatherCard ? "checkmark" : "add"
            text: root.tr("Weather")
            onTriggered: root.showWeatherCard = !root.showWeatherCard
        }

        Action {
            icon.name: root.showCalendarCard ? "checkmark" : "add"
            text: root.tr("Calendar")
            onTriggered: root.showCalendarCard = !root.showCalendarCard
        }

        Action {
            icon.name: root.showSystemCard ? "checkmark" : "add"
            text: root.tr("System")
            onTriggered: root.showSystemCard = !root.showSystemCard
        }

        Action {
            icon.name: root.showActivityCard ? "checkmark" : "add"
            text: root.tr("Media & Activity")
            onTriggered: root.showActivityCard = !root.showActivityCard
        }
    }

    WMenu {
        id: settingsMenu

        downDirection: true
        hasIcons: true

        Action {
            icon.name: "arrow-clockwise"
            text: root.tr("Refresh widgets")
            onTriggered: {
                if (root.services?.weather?.reload)
                    root.services.weather.reload();
            }
        }

        Action {
            icon.name: "add"
            text: root.tr("Restore all widgets")
            enabled: !(root.showWeatherCard && root.showCalendarCard && root.showSystemCard && root.showActivityCard)
            onTriggered: {
                root.showWeatherCard = true;
                root.showCalendarCard = true;
                root.showSystemCard = true;
                root.showActivityCard = true;
            }
        }

        Action {
            icon.name: "settings"
            text: root.tr("Open Settings")
            onTriggered: {
                if (root.services?.apps?.launch)
                    root.services.apps.launch("muda-settings");
                root.close();
            }
        }
    }
}
