pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.components.widgets
import qs.services
import qs.utils

Item {
    id: root

    property real playerProgress: {
        const active = Players.active;
        return active?.length ? (active.position % active.length) / active.length : 0;
    }

    readonly property bool playing: Players.active !== null
    readonly property real arcCoverGap: Tokens.spacing.extraSmall

    anchors.top: parent.top
    anchors.bottom: parent.bottom
    implicitWidth: Tokens.sizes.dashboard.mediaWidth

    Behavior on playerProgress {
        Anim {
            type: Anim.StandardLarge
        }
    }

    // Nothing plays: one line, in the middle
    Column {
        anchors.centerIn: parent
        width: parent.width - Tokens.padding.large * 2
        visible: !root.playing
        spacing: Tokens.spacing.medium

        MaterialIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "music_note"
            color: Colours.palette.onSurfaceVariant
            fontStyle: Tokens.font.icon.extraLarge
        }

        StyledText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: Tr.tr("Nothing is playing")
            color: Colours.palette.onSurfaceVariant
            font: Tokens.font.body.medium
        }
    }

    SongBeat {
        song: Players.active
        seen: root.visible
    }

    ServiceRef {
        service: Audio.beatTracker
    }

    CircularProgress {
        id: prog

        visible: root.playing
        anchors.centerIn: cover
        implicitSize: cover.width + root.arcCoverGap + thickness * 2

        fgColour: Colours.palette.primary
        strokeWidth: Tokens.sizes.dashboard.mediaProgressThickness
        startAngle: -90 - sweepAngle / 2
        sweepAngle: Tokens.sizes.dashboard.mediaProgressSweep
        value: root.playerProgress

        wavy: true
        waveFrequency: 8
        waveDuration: 2000
        wavePaused: !Players.active?.isPlaying
    }

    CoverArt {
        id: cover

        visible: root.playing
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: Tokens.padding.medium + root.arcCoverGap + prog.thickness
        implicitHeight: width
    }

    Words {
        id: title

        anchors.top: cover.bottom
        anchors.topMargin: Tokens.spacing.medium

        text: (Players.active?.trackTitle ?? "") || Tr.tr("Unknown title")
        color: Colours.palette.primary
        font: Tokens.font.title.small
    }

    Words {
        id: album

        anchors.top: title.bottom
        anchors.topMargin: Tokens.spacing.small

        text: Players.active?.trackAlbum ?? ""
        color: Colours.palette.onSurfaceVariant
        font: Tokens.font.body.small
    }

    Words {
        id: artist

        anchors.top: album.bottom
        anchors.topMargin: Tokens.spacing.small

        text: Players.active?.trackArtist ?? ""
        color: Colours.palette.secondary
    }

    ButtonRow {
        id: controls

        visible: root.playing
        anchors.top: artist.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: Tokens.spacing.medium
        anchors.margins: Tokens.padding.large

        spacing: Tokens.spacing.extraSmall

        IconButton {
            type: IconButton.Tonal
            icon: "skip_previous"
            isRound: true
            shapeMorph: true
            disabled: !Players.active?.canGoPrevious
            onClicked: Players.active?.previous()
        }

        IconButton {
            fillWidth: true
            icon: Players.active?.isPlaying ? "pause" : "play_arrow"
            isRound: true
            shapeMorph: true
            checked: Players.active?.isPlaying ?? false
            disabled: !Players.active?.canTogglePlaying
            onClicked: Players.active?.togglePlaying()
        }

        IconButton {
            type: IconButton.Tonal
            icon: "skip_next"
            isRound: true
            shapeMorph: true
            disabled: !Players.active?.canGoNext
            onClicked: Players.active?.next()
        }
    }

    AnimatedImage {
        id: bongocat

        visible: root.playing && source.toString() !== ""
        anchors.top: controls.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: Tokens.spacing.small
        anchors.bottomMargin: Tokens.padding.large
        anchors.margins: Tokens.padding.extraLargeIncreased

        playing: Players.active?.isPlaying ?? false
        speed: Audio.beatTracker.bpm / Config.general.mediaGifSpeedAdjustment
        source: Config.paths.mediaGif.trim() !== "" ? Paths.absolutePath(Config.paths.mediaGif) : ""
        asynchronous: true
        fillMode: AnimatedImage.PreserveAspectFit
    }

    component Words: StyledText {
        visible: root.playing
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.implicitWidth - Tokens.padding.extraLargeIncreased
        animate: true
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
    }
}
