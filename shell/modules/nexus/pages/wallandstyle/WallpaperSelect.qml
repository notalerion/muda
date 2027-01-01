pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.pieces
import qs.components
import qs.components.controls
import qs.modules.look
import qs.modules.nexus
import qs.modules.nexus.common
import qs.services

PageBase {
    id: root

    title: Tr.tr("Wallpapers")
    isSubPage: true

    readonly property var service: SettingsKit.services?.wallpaper ?? null
    readonly property var groups: [...new Set((root.service?.brought ?? []).map(w => w.category))]

    function browse(): void {
        FilePick.picture(Tr.tr("Select a wallpaper"), true, path => {
            Wallpapers.setWallpaper(path);
            root?.nState.closeSubPage();
        });
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.small

        // A style with its own settings look has rows
        ColumnLayout {
            visible: SettingsKit.active
            Layout.fillWidth: true
            Layout.bottomMargin: Tokens.spacing.medium
            spacing: Tokens.spacing.extraSmall / 2

            RowButton {
                first: true
                icon: "photo_library"
                text: Tr.tr("Browse")
                onClicked: root.browse()
            }

            RowButton {
                last: true
                icon: "shuffle"
                text: Tr.tr("Random")
                onClicked: {
                    Wallpapers.setRandom();
                    root.nState.closeSubPage();
                }
            }
        }

        ButtonRow {
            visible: !SettingsKit.active
            Layout.bottomMargin: Tokens.spacing.medium
            Layout.alignment: Qt.AlignHCenter
            spacing: Tokens.spacing.small

            IconTextButton {
                icon: "photo_library"
                text: Tr.tr("Browse")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                horizontalPadding: Tokens.padding.extraLarge
                verticalPadding: Tokens.padding.medium
                onClicked: root.browse()
            }

            IconTextButton {
                icon: "shuffle"
                text: Tr.tr("Random")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                horizontalPadding: Tokens.padding.extraLarge
                verticalPadding: Tokens.padding.medium
                type: IconTextButton.Tonal
                onClicked: {
                    Wallpapers.setRandom(); // TODO: add random
                    root.nState.closeSubPage();
                }
            }
        }

        WallItem {
            imgHeight: Math.round(width * 0.3)
            radius: SettingsKit.active ? Look.radius : Tokens.rounding.extraLarge
            source: Wallpapers.stylePicture()
            text: Tr.tr("Featured wallpaper")
            fillLabel: false
            onClicked: {
                Wallpapers.setWallpaper(Wallpapers.stylePicture());
                root.nState.closeSubPage();
            }
        }

        SectionHeader {
            visible: SettingsKit.active && (localWalls.count > 0 || root.groups.length === 0)
            text: Tr.tr("Local wallpapers")
        }

        StyledText {
            visible: !SettingsKit.active && (localWalls.count > 0 || root.groups.length === 0)
            Layout.topMargin: Tokens.spacing.large
            text: Tr.tr("Local wallpapers")
            font: Tokens.font.title.small
        }

        LazyGridView {
            id: localWalls

            Layout.fillWidth: true
            implicitHeight: contentHeight
            visible: count > 0

            columns: Config.nexus.wallpapersPerRow
            rowSpacing: Tokens.spacing.medium
            columnSpacing: Tokens.spacing.large
            estimatedItemHeight: Math.max(120, resolvedCellWidth + 34)
            cacheBuffer: 320
            useCustomViewport: true
            viewport: Qt.rect(0, Math.max(0, root.flickable.contentY) - y, width, Math.max(200, root.flickable.height))

            model: KeyedRows {
                objectProp: "id"
                rows: {
                    const first = {};
                    const list = [];
                    for (const w of root.service?.own ?? []) {
                        if (w.category === "")
                            list.push(w);
                        else if (!(first[w.category]?.name.localeCompare(w.name) <= 0))
                            first[w.category] = w;
                    }
                    return [...Object.values(first), ...list].sort((a, b) => (a.category === "") - (b.category === "") || a.name.localeCompare(b.name));
                }
            }

            delegate: WallItem {
                required property var modelData
                readonly property string category: modelData?.category ?? ""

                radius: SettingsKit.active ? Look.radius : Tokens.rounding.largeIncreased
                source: modelData?.path ?? ""
                text: category ? category.slice(0, 1).toUpperCase() + category.slice(1) : modelData?.name ?? ""
                onClicked: {
                    if (category) {
                        root.nState.selectedWallpaperCategory = category;
                        root.nState.openSubPage("wallandstyle/WallpaperCategory.qml");
                    } else {
                        Wallpapers.setWallpaper(modelData.path);
                        root.nState.closeSubPage();
                    }
                }
            }

            FrameAnimation {
                running: localWalls.animating
                onTriggered: localWalls.step(frameTime)
            }
        }

        Loader {
            Layout.fillWidth: true

            asynchronous: true
            active: localWalls.count === 0 && root.groups.length === 0
            visible: active

            sourceComponent: StyledRect {
                color: Colours.tPalette.surfaceContainer
                radius: SettingsKit.active ? Look.radius : Tokens.rounding.extraLarge
                implicitHeight: noWallsLayout.implicitHeight + Tokens.padding.extraExtraLarge * 2

                ColumnLayout {
                    id: noWallsLayout

                    anchors.centerIn: parent
                    spacing: Tokens.spacing.extraSmall

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: "hide_image"
                        color: Colours.palette.onSurfaceVariant
                        fontStyle: Tokens.font.icon.extraLarge
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Tr.tr("No local wallpapers found")
                        color: Colours.palette.onSurfaceVariant
                        font: Tokens.font.title.small
                    }
                }
            }
        }

        RowButton {
            Layout.topMargin: Tokens.spacing.large
            visible: (root.service?.offered.length ?? 0) > 0
            first: true
            last: true
            icon: "download"
            text: root.service?.coming.length > 0 ? Tr.tr("Downloading…") : Tr.tr("Download all")
            subtext: root.service?.trouble ? Tr.tr("The wallpaper could not be downloaded") : Tr.tr("A click downloads one and puts it on. All of them: %1 MB").arg(Math.ceil((root.service?.offeredSize ?? 0) / 1e6))
            disabled: root.service?.coming.length > 0
            onClicked: root.service.fetchAll()
        }

        Repeater {
            model: root.groups

            ColumnLayout {
                id: group

                required property string modelData

                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.large
                spacing: Tokens.spacing.medium

                StyledText {
                    text: Tr.tr(group.modelData)
                    font: Tokens.font.title.small
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: Config.nexus.wallpapersPerRow
                    uniformCellWidths: true
                    rowSpacing: Tokens.spacing.medium
                    columnSpacing: Tokens.spacing.large

                    Repeater {
                        model: root.service.brought.filter(w => w.category === group.modelData)

                        WallItem {
                            required property var modelData

                            radius: SettingsKit.active ? Look.radius : Tokens.rounding.largeIncreased
                            source: root.service.thumbOf(modelData.path)
                            text: root.service.coming.includes(modelData.path) ? Tr.tr("Downloading…") : `${modelData.offered ? "↓ " : ""}${Tr.tr(modelData.name)}`
                            onClicked: root.service.setWallpaper(modelData.path)
                        }
                    }
                }
            }
        }
    }
}
