// SPDX-License-Identifier: GPL-3.0-or-later
// From: https://github.com/end-4/dots-hyprland (modules/waffle/lock/WaffleLock.qml), GPL-3.0
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import Quickshell
import "../../../styles/windows"

// Lock content part only: the engine always owns WlSessionLock and PAM. What it looks like is in SignIn.qml.
Item {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property alias content: view

    property int focusTries: 0
    readonly property int maxFocusTries: 15

    readonly property string wallpaperSource: {
        const scr = String(root.screen?.name ?? "");
        const svc = root.services?.wallpaper;
        if (svc && scr !== "" && typeof svc.forScreen === "function") {
            const perScreen = String(svc.forScreen(scr) ?? "");
            if (perScreen.length > 0)
                return svc.stillOf?.(perScreen) ?? perScreen;
        }
        const cur = String(svc?.current ?? "");
        if (cur.length > 0)
            return svc.stillOf?.(cur) ?? cur;
        return String(root.tokens?.background ?? "");
    }
    readonly property string avatarSource: {
        const sysAv = String(root.services?.system?.avatar ?? "");
        if (sysAv.length > 0)
            return sysAv;
        return String(root.tokens?.avatar ?? "");
    }
    readonly property string displayName: {
        const tok = String(root.tokens?.displayName ?? "").trim();
        if (tok.length > 0)
            return tok;
        const dn = String(root.services?.system?.displayName ?? "").trim();
        if (dn.length > 0)
            return dn;
        const u = String(root.services?.system?.user ?? "").trim();
        return u.length > 0 ? u : root.tr("Sign in");
    }
    readonly property bool clock24: root.tokens?.clock24 !== undefined
        ? Boolean(root.tokens.clock24)
        : (root.services?.clock?.clock24 !== undefined ? Boolean(root.services.clock.clock24) : true)
    readonly property string localeName: {
        const tok = String(root.tokens?.locale ?? "").trim();
        if (tok.length > 0)
            return tok;
        return String(root.services?.i18n?.locale ?? "").trim();
    }
    readonly property var activeLocale: root.localeName !== "" ? Qt.locale(root.localeName) : Qt.locale()
    readonly property bool authBusy: Boolean(root.services?.session?.busy)
    readonly property string authError: String(root.services?.session?.error ?? "")

    function tr(text: string): string {
        const svc = root.services?.i18n;
        if (svc && typeof svc.tr === "function") {
            const translated = String(svc.tr(text) ?? "");
            if (translated !== "")
                return translated;
        }
        return text;
    }

    readonly property var hostWindow: Window.window
    readonly property var qtApp: Qt.application
    readonly property bool winActive: Window.active
    // Clock on the main screen only; elsewhere the picture. A key or a click brings the password on any of them
    readonly property bool asks: !root.screen || !root.services?.displays?.main || root.services.displays.main === root.screen.name
    readonly property bool canTakeFocus: root.visible
        && root.committed
        && !root.authBusy
        && !view.menuOpen
        && root.hostWindow !== null
        && (root.winActive || root.qtApp?.state !== Qt.ApplicationActive)
    readonly property bool lacksFocus: root.canTakeFocus && !view.hasKeys

    readonly property string formattedTime: {
        const dt = root.services?.clock?.date;
        if (dt) {
            return root.clock24
                ? Qt.formatTime(dt, "HH:mm")
                : `${dt.getHours() % 12 || 12}:${Qt.formatTime(dt, "mm")}`;
        }
        return String(root.services?.clock?.timeText ?? "");
    }

    readonly property string formattedDate: {
        const dt = root.services?.clock?.date;
        if (dt) {
            const fmt = root.activeLocale.name.toLowerCase().startsWith("es")
                ? "dddd, d 'de' MMMM"
                : root.activeLocale.name === "en_US" ? "dddd, MMMM d" : "dddd, d MMMM";
            return root.activeLocale.toString(dt, fmt);
        }
        return String(root.services?.clock?.dateText ?? "");
    }

    function ensureFocus(): void {
        root.focusTries = 0;
        if (root.lacksFocus)
            view.takeFocus();
    }

    Component.onCompleted: {
        Looks.sync(root.tokens, root.services, root.bus);
        root.ensureFocus();
    }
    onTokensChanged: Looks.sync(root.tokens, root.services, root.bus)
    onCanTakeFocusChanged: root.ensureFocus()
    onWinActiveChanged: root.ensureFocus()
    onLacksFocusChanged: root.focusTries = 0

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            Looks.sync(root.tokens, root.services, root.bus);
        }
    }

    Timer {
        interval: 200
        repeat: true
        running: root.lacksFocus && root.focusTries < root.maxFocusTries
        onTriggered: {
            root.focusTries += 1;
            view.takeFocus();
        }
    }

    HoverHandler {
        onHoveredChanged: {
            if (hovered)
                root.ensureFocus();
        }
    }

    SignIn {
        id: view

        anchors.fill: parent
        shown: root.committed
        picture: root.wallpaperSource
        family: Looks.font.family.ui
        accent: Looks.colors.accent
        fieldIdle: Looks.tinted("#B31F1F1F")
        fieldUsed: Looks.tinted("#D91C1C1C")
        menuGround: Looks.darkColors.bg1Base
        pace: Motion.off ? 0 : Motion.scale
        tr: root.tr

        clockShown: root.asks
        time: root.formattedTime
        date: root.formattedDate
        name: root.displayName
        avatar: root.avatarSource
        busy: root.authBusy
        error: root.authError
        others: root.services?.session?.canSwitchUser ? [{ name: root.tr("Other user") }] : []
        power: [
            { can: root.services?.session?.canSuspend, sign: "sleep", text: root.tr("Sleep"), run: () => root.services.session.suspend() },
            { can: root.services?.session?.canHibernate, sign: "hibernate", text: root.tr("Hibernate"), run: () => root.services.session.hibernate() },
            { can: true, sign: "power", text: root.tr("Shut down"), run: () => root.services.session.poweroff() },
            { can: true, sign: "arrow-counterclockwise", text: root.tr("Restart"), run: () => root.services.session.reboot() }
        ].filter(entry => entry.can)

        onEntered: password => root.services.session.authenticate(password)
        onOtherChosen: root.services.session.switchUser()

        signs: IconIndicator {
            baseIcon: "wifi-1"
            icon: WIcons.internetIcon
        }
        clockSigns: RowLayout {
            spacing: 4

            IconIndicator {
                baseIcon: "wifi-1"
                icon: WIcons.internetIcon
            }
            WText {
                readonly property var reserve: root.services?.power?.reserve ?? null

                visible: Boolean(reserve?.on)
                Layout.alignment: Qt.AlignVCenter
                text: visible ? `${root.tr("Backup power")}: ${reserve.leftText}` : ""
                color: reserve?.urgent || reserve?.ending ? "#ff99a4" : "#ffffff"
                font.pixelSize: 14
            }
            IconIndicator {
                visible: Boolean(root.services?.power?.hasBattery)
                baseIcon: WIcons.batteryIcon
                icon: WIcons.batteryLevelIcon
            }
        }
        cards: Row {
            spacing: 11

            LockCard {
                id: weatherCard

                readonly property var parts: /^\s*(-?[\d.,]+)\s*(.*)$/.exec(String(root.services?.weather?.temp ?? "")) ?? []

                visible: parts.length > 0
                title: root.tr("Weather")
                picture: WIcons.weatherPicture("clear_day", false)
                heading: String(root.services?.weather?.city ?? "")

                Image {
                    id: sky

                    anchors.verticalCenter: parent.verticalCenter
                    width: 44
                    height: 44
                    sourceSize: Qt.size(88, 88)
                    source: WIcons.weatherPicture(String(root.services?.weather?.icon ?? ""), WIcons.isNight)
                }
                WText {
                    id: degrees

                    anchors {
                        left: sky.right
                        leftMargin: 10
                        verticalCenter: parent.verticalCenter
                    }
                    text: weatherCard.parts[1] ?? ""
                    font.pixelSize: 26
                    font.weight: Looks.font.weight.strong
                    color: Looks.darkColors.fg
                }
                WText {
                    id: unit

                    anchors {
                        left: degrees.right
                        leftMargin: 1
                        top: degrees.top
                        topMargin: 3
                    }
                    text: weatherCard.parts[2] ?? ""
                    font.pixelSize: 12
                    color: Looks.darkColors.fg
                }
                WText {
                    anchors {
                        left: unit.right
                        leftMargin: 12
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }
                    horizontalAlignment: Text.AlignRight
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    text: String(root.services?.weather?.description ?? "")
                    font.pixelSize: 14
                    font.weight: Looks.font.weight.strong
                    color: Looks.darkColors.fg
                }
            }

            LockCard {
                visible: String(root.services?.media?.title ?? "") !== ""
                title: root.tr("Media")
                glyph: "music-note-2"
                heading: String(root.services?.media?.title ?? "")

                Image {
                    id: cover

                    anchors.verticalCenter: parent.verticalCenter
                    width: status === Image.Ready ? 48 : 0
                    height: 48
                    sourceSize: Qt.size(96, 96)
                    fillMode: Image.PreserveAspectCrop
                    source: String(root.services?.media?.artUrl ?? "")
                }
                WText {
                    anchors {
                        left: cover.right
                        leftMargin: cover.width > 0 ? 10 : 0
                        right: mediaKeys.left
                        rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    elide: Text.ElideRight
                    text: String(root.services?.media?.artist ?? "")
                    font.pixelSize: 12
                    color: "#C5FFFFFF"
                }
                Row {
                    id: mediaKeys

                    anchors {
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }

                    Press {
                        implicitWidth: 32
                        implicitHeight: 32
                        signSize: 16
                        sign: "previous"
                        hint: root.tr("Previous")
                        onClicked: root.services.media.previous()
                    }
                    Press {
                        implicitWidth: 32
                        implicitHeight: 32
                        signSize: 16
                        sign: root.services?.media?.playing ? "pause" : "play"
                        hint: root.tr(root.services?.media?.playing ? "Pause" : "Play")
                        onClicked: root.services.media.playPause()
                    }
                    Press {
                        implicitWidth: 32
                        implicitHeight: 32
                        signSize: 16
                        sign: "next"
                        hint: root.tr("Next")
                        onClicked: root.services.media.next()
                    }
                }
            }
        }
    }

    // 300x146, measured from a capture of 24H2 at 1920 px
    component LockCard: Rectangle {
        id: card

        required property string title
        property string picture: ""
        property string glyph: ""
        property string heading: ""
        default property alias body: cardBody.data

        width: Math.min(300, (root.width - 48) / 2)
        height: 146
        radius: Looks.radius.large
        color: Looks.tinted("#F2373737")

        Row {
            x: 16
            y: 16
            spacing: 6

            Image {
                visible: card.picture !== ""
                width: 16
                height: 16
                sourceSize: Qt.size(32, 32)
                source: card.picture
            }
            FluentIcon {
                visible: card.glyph !== ""
                icon: card.glyph !== "" ? card.glyph : "empty"
                genuine: true
                implicitSize: 16
                color: Looks.darkColors.fg
            }
            WText {
                text: card.title
                font.pixelSize: 12
                color: Looks.darkColors.fg
            }
        }
        WText {
            x: 26
            y: 48
            width: card.width - 52
            elide: Text.ElideRight
            text: card.heading
            font.pixelSize: 13
            font.weight: Looks.font.weight.strong
            color: Looks.darkColors.fg
        }
        Item {
            id: cardBody

            x: 26
            y: 70
            width: card.width - 52
            height: 58
        }
    }

    component IconIndicator: Item {
        id: iconIndicator

        required property string baseIcon
        required property string icon

        implicitWidth: 40
        implicitHeight: 40

        FluentIcon {
            anchors.centerIn: parent
            icon: iconIndicator.baseIcon
            color: Looks.darkColors.inactiveIcon
            implicitSize: 20

            FluentIcon {
                anchors.fill: parent
                icon: iconIndicator.icon
                color: Looks.darkColors.fg
            }
        }
    }
}
