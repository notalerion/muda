import QtQuick
import QtQuick.Layouts
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import Caelestia.Services
import qs.components

BlobPopup {
    icon: "more_vert"
    iconColour: Colours.palette.onSurface
    padding: Tokens.padding.large
    topMovement: Tokens.padding.medium
    openRadius: Tokens.rounding.medium
    openGrowth: 0

    Item {
        anchors.fill: parent
        implicitWidth: Math.max(layout.implicitWidth, placeholder.implicitWidth)
        implicitHeight: Math.max(layout.implicitHeight, placeholder.implicitHeight)
        state: Lyrics.loading || !Lyrics.hasLyrics ? "" : "hasLyrics"

        states: State {
            name: "hasLyrics"

            PropertyChanges {
                layout.opacity: 1
                placeholder.opacity: 0
            }
        }

        transitions: [
            Transition {
                from: "hasLyrics"

                SequentialAnimation {
                    Anim {
                        target: layout
                        property: "opacity"
                        type: Anim.FastEffects
                    }
                    Anim {
                        target: placeholder
                        property: "opacity"
                        type: Anim.DefaultEffects
                    }
                }
            },
            Transition {
                to: "hasLyrics"

                SequentialAnimation {
                    Anim {
                        target: placeholder
                        property: "opacity"
                        type: Anim.FastEffects
                    }
                    Anim {
                        target: layout
                        property: "opacity"
                        type: Anim.DefaultEffects
                    }
                }
            }
        ]

        Behavior on implicitWidth {
            Anim {}
        }

        Behavior on implicitHeight {
            Anim {}
        }

        ColumnLayout {
            id: layout

            anchors.centerIn: parent
            spacing: Tokens.spacing.extraSmall
            opacity: 0

            StyledText {
                // TRANSLATORS: %1 = lyrics backend name, e.g. LRCLIB
                text: Tr.tr("Backend: %1").arg(CUtils.enumToString(Lyrics, "backend"))
                color: Colours.palette.onSurfaceVariant
                animate: true
            }

            StyledText {
                Layout.maximumWidth: Tokens.sizes.dashboard.mediaTabWidth / 2
                // TRANSLATORS: %1/%2/%3 = matched track title, artist and album
                text: Tr.tr("Selected candidate: %1 | %2 | %3").arg(Lyrics.selectedCandidate.title).arg(Lyrics.selectedCandidate.artist).arg(Lyrics.selectedCandidate.album)
                color: Colours.palette.onSurfaceVariant
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                animate: true
            }

            StyledText {
                // TRANSLATORS: %1 = lyric timing offset; ms is the millisecond unit, leave untranslated
                text: Tr.tr("Offset: %1 ms").arg(Lyrics.offset)
                color: Colours.palette.onSurfaceVariant
                animate: true
            }
        }

        Item {
            id: placeholder

            anchors.centerIn: parent
            implicitWidth: placeholderText.implicitWidth
            implicitHeight: placeholderText.implicitHeight

            StyledText {
                id: placeholderText

                text: Lyrics.loading ? Tr.tr("Loading...") : Lyrics.state === Lyrics.Failed ? Tr.tr("Could not ask for lyrics") : Tr.tr("No lyrics found")
                color: Colours.palette.onSurfaceVariant
                font: Tokens.font.body.medium
                animate: true
            }
        }
    }
}
