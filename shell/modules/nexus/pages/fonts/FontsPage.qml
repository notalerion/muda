// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common
import qs.pieces

PageBase {
    id: root

    readonly property var fonts: SettingsKit.services?.fonts ?? null
    property bool own: false
    property int shown: 30
    readonly property int columns: root.cappedWidth < 620 ? 1 : SettingsKit.numberValue("fontColumns", 1)
    readonly property bool tiles: root.columns > 1
    readonly property var found: Find.find((root.fonts?.list ?? []).filter(f => !root.own || f.own), search.text, f => f.family)

    onFoundChanged: root.shown = 30

    title: Tr.tr("Fonts")
    isSubPage: true
    Component.onCompleted: {
        if (!root.fonts)
            return;
        root.fonts.message = "";
        root.fonts.error = "";
        root.fonts.load();
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true

            RowButton {
                icon: "add"
                text: root.fonts?.busy ? Tr.tr("One moment...") : drop.containsDrag ? Tr.tr("Let go to install") : Tr.tr("Install a font")
                subtext: Tr.tr("Choose a file, or drop files here. Only for you, no password needed")
                disabled: Boolean(root.fonts?.busy)
                onClicked: root.fonts.choose()

                DropArea {
                    id: drop

                    anchors.fill: parent
                    keys: ["text/uri-list"]
                    onDropped: event => {
                        event.accept();
                        root.fonts?.install(event.urls);
                    }
                }
            }

            ToggleRow {
                icon.name: "person"
                text: Tr.tr("Only those I installed")
                checked: root.own
                onToggled: root.own = checked
            }

            NoteText {
                bad: Boolean(root.fonts?.error)
                text: root.fonts?.error || root.fonts?.message || ""
            }
        }

        SearchRow {
            id: search

            label: Tr.tr("Search")
            placeholderText: Tr.tr("Search %1 fonts").arg(root.fonts?.list.length ?? 0)
        }

        NoteText {
            text: root.found.length > 0 ? "" : root.fonts?.ready ? Tr.tr("No font found") : Tr.tr("One moment...")
        }

        NoteText {
            text: root.fonts?.standIns ?? ""
        }

        Group {
            first: true

            Repeater {
                model: root.found.slice(0, root.shown)

                ConnectedRect {
                    id: row

                    required property var modelData

                    useKitChrome: root.tiles
                    width: Math.floor(((parent?.width ?? 0) - (root.columns - 1) * (parent?.spacing ?? 0)) / root.columns)
                    implicitHeight: words.implicitHeight + Tokens.padding.medium * 2

                    StateLayer {
                        color: SettingsKit.colorValue("fg", Colours.palette.onSurface)
                        onClicked: {
                            root.fonts.show(row.modelData.family);
                            root.nState.openSubPage("fonts/FontPage.qml");
                        }
                    }

                    ColumnLayout {
                        id: words

                        anchors.left: parent.left
                        anchors.right: root.tiles ? parent.right : mark.left
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Tokens.padding.largeIncreased
                        anchors.rightMargin: Tokens.spacing.medium
                        spacing: 0

                        FontSample {
                            Layout.fillWidth: true
                            // Some fonts are three lines high
                            Layout.preferredHeight: root.tiles ? 72 : Math.min(implicitHeight, font.pointSize * 2.4)
                            wrapMode: root.tiles ? Text.Wrap : Text.NoWrap
                            maximumLineCount: root.tiles ? 2 : 1
                            verticalAlignment: Text.AlignVCenter
                            family: row.modelData.family
                            file: row.modelData.file
                            font.pointSize: Tokens.font.title.medium.pointSize
                            text: Tr.tr("The quick brown fox jumps over the lazy dog")
                        }

                        NoteText {
                            topPadding: 0
                            bottomPadding: 0
                            leftPadding: 0
                            text: [row.modelData.family, row.modelData.faces > 1 ? Tr.tr("%1 styles").arg(row.modelData.faces) : "", row.modelData.own ? Tr.tr("Installed by me") : ""].filter(Boolean).join(" • ")
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                        }
                    }

                    MaterialIcon {
                        id: mark

                        visible: !root.tiles

                        anchors.right: parent.right
                        anchors.rightMargin: Tokens.padding.largeIncreased
                        anchors.verticalCenter: parent.verticalCenter
                        text: "chevron_right"
                        color: SettingsKit.colorValue("subfg", Colours.palette.onSurfaceVariant)
                        fontStyle: Tokens.font.icon.medium
                    }
                }
            }

            RowButton {
                visible: root.found.length > root.shown
                icon: "expand_more"
                text: Tr.tr("Show more")
                onClicked: root.shown += 60
            }
        }
    }
}
