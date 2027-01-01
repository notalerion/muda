// SPDX-License-Identifier: GPL-3.0-or-later
// From: https://github.com/end-4/dots-hyprland (modules/waffle/lock/WaffleLock.qml), GPL-3.0
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces
import "../../../styles/windows"

LockPart {
    id: root

    readonly property string wallpaperSource: {
        const all = root.services.wallpaper;
        const own = all?.forScreen(root.screen?.name ?? "") || all?.current || "";
        return own && (all.stillOf(own) || own);
    }

    readonly property var signs: ({ suspend: "sleep", hibernate: "hibernate", poweroff: "power", reboot: "arrow-counterclockwise", rebootInto: "arrow-sync" })

    view: signIn
    Component.onCompleted: Looks.sync(root.tokens, root.services, root.bus)
    onTokensChanged: Looks.sync(root.tokens, root.services, root.bus)

    Connections {
        target: root.services.profile ?? null

        function onModeChanged(): void {
            Looks.sync(root.tokens, root.services, root.bus);
        }
    }

    SignIn {
        id: signIn

        anchors.fill: parent
        shown: root.committed
        picture: root.wallpaperSource
        family: Looks.font.family.ui
        letters: Looks.text(14)
        accent: Looks.colors.accent
        fieldIdle: Looks.tinted("#B31F1F1F")
        fieldUsed: Looks.tinted("#D91C1C1C")
        highContrast: Looks.contrast
        menuGround: Looks.darkColors.bg1Base
        pace: Motion.off ? 0 : Motion.scale
        tr: root.tr

        clockShown: root.onMain
        time: root.timeOf(root.services.clock.date)
        date: root.locale.toString(root.services.clock.date, root.locale.name.startsWith("es") ? "dddd, d 'de' MMMM" : root.locale.name === "en_US" ? "dddd, MMMM d" : "dddd, d MMMM")
        name: root.services.system.displayName || root.tr("Sign in")
        avatar: root.services.system.avatar
        busy: root.busy
        error: root.error
        keyWords: root.keyWords
        capsLight: root.services.system.capsLock
        others: root.session.canSwitchUser ? [{ name: root.tr("Other user") }] : []
        power: root.session.offers(["suspend", "hibernate", "poweroff", "reboot"]).map(o => ({ sign: root.signs[o.id], text: o.text, run: o.run }))

        onEntered: password => root.sendIn(password)
        onOtherChosen: root.session.switchUser()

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
                visible: root.reserve !== null
                Layout.alignment: Qt.AlignVCenter
                text: root.reserve ? `${root.tr("Backup power")}: ${root.reserve.leftText}` : ""
                color: root.reserve?.urgent || root.reserve?.ending ? "#ff99a4" : "#ffffff"
                font.pixelSize: Looks.text(14)
            }
            IconIndicator {
                visible: Boolean(root.services.power?.hasBattery)
                baseIcon: WIcons.batteryIcon
                icon: WIcons.batteryLevelIcon
            }
        }
        cards: Row {
            spacing: 11

            LockCard {
                visible: root.weather !== null
                title: root.tr("Weather")
                picture: WIcons.weatherPicture("clear_day", false)
                heading: root.weather?.city ?? ""

                Image {
                    id: sky

                    anchors.verticalCenter: parent.verticalCenter
                    width: 44
                    height: 44
                    sourceSize: Qt.size(88, 88)
                    source: WIcons.weatherPicture(root.weather?.icon ?? "", WIcons.isNight)
                }
                WText {
                    id: degrees

                    anchors {
                        left: sky.right
                        leftMargin: 10
                        verticalCenter: parent.verticalCenter
                    }
                    text: root.weather?.number ?? ""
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
                    text: root.weather?.unit ?? ""
                    font.pixelSize: Looks.text(12)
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
                    text: root.weather?.description ?? ""
                    font.pixelSize: Looks.text(14)
                    font.weight: Looks.font.weight.strong
                    color: Looks.darkColors.fg
                }
            }

            LockCard {
                visible: root.song !== null
                title: root.tr("Media")
                glyph: "music-note-2"
                heading: root.song?.title ?? ""

                Image {
                    id: cover

                    anchors.verticalCenter: parent.verticalCenter
                    width: status === Image.Ready ? 48 : 0
                    height: 48
                    sourceSize: Qt.size(96, 96)
                    fillMode: Image.PreserveAspectCrop
                    source: root.song?.cover ?? ""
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
                    text: root.song?.artist ?? ""
                    font.pixelSize: Looks.text(12)
                    color: "#C5FFFFFF"
                }
                Row {
                    id: mediaKeys

                    anchors {
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }

                    SongKey {
                        sign: "previous"
                        hint: root.tr("Previous")
                        onClicked: root.services.media.previous()
                    }
                    SongKey {
                        sign: root.song?.playing ? "pause" : "play"
                        hint: root.tr(root.song?.playing ? "Pause" : "Play")
                        onClicked: root.services.media.playPause()
                    }
                    SongKey {
                        sign: "next"
                        hint: root.tr("Next")
                        onClicked: root.services.media.next()
                    }
                }
            }
        }
    }

    component SongKey: Press {
        implicitWidth: 32
        implicitHeight: 32
        signSize: 16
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
                font.pixelSize: Looks.text(12)
                color: Looks.darkColors.fg
            }
        }
        WText {
            x: 26
            y: 48
            width: card.width - 52
            elide: Text.ElideRight
            text: card.heading
            font.pixelSize: Looks.text(13)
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
