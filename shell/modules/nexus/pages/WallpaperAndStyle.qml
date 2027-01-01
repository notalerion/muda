pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.components.widgets
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Wallpaper & style")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        ClipRect {
            id: wallWrapper

            Layout.alignment: Qt.AlignHCenter
            implicitWidth: {
                const screen = root.nState.screen;
                return implicitHeight / screen.height * screen.width;
            }
            implicitHeight: {
                const screen = root.nState.screen;
                const cWidth = root.cappedWidth;
                return Math.min(Math.round(cWidth * 0.4), cWidth / screen.width * screen.height);
            }

            color: Colours.tPalette.surfaceContainer
            radius: Tokens.rounding.large

            Loader {
                anchors.centerIn: parent
                opacity: Config.background.wallpaperEnabled ? 0 : 1
                active: opacity > 0

                sourceComponent: ColumnLayout {
                    spacing: Tokens.spacing.extraSmall

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: "hide_image"
                        color: Colours.palette.onSurfaceVariant
                        fontStyle: Tokens.font.icon.extraLarge
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Tr.tr("Wallpaper disabled")
                        color: Colours.palette.onSurfaceVariant
                        font: Tokens.font.body.large
                    }
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.SlowEffects
                    }
                }
            }

            WallpaperImpl {
                anchors.fill: parent
                playing: root.visible && Config.background.wallpaperEnabled
                opacity: Config.background.wallpaperEnabled ? 1 : 0

                Behavior on opacity {
                    Anim {
                        type: Anim.SlowEffects
                    }
                }
            }
        }

        // A style with its own settings look has rows
        ColumnLayout {
            visible: SettingsKit.active
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall / 2

            NavRow {
                first: true
                icon: "wallpaper"
                text: Tr.tr("Wallpapers")
                disabled: !Config.background.wallpaperEnabled
                onClicked: root.nState.openSubPage("wallandstyle/WallpaperSelect.qml")
            }

            NavRow {
                icon: "expand_content"
                text: Tr.tr("Adjust")
                disabled: !Config.background.wallpaperEnabled
                onClicked: SettingsKit.services.widgets.engine.adjusting = true
            }

            NavRow {
                last: true
                icon: "palette"
                text: Tr.tr("Colours")
                onClicked: root.nState.openSubPage("wallandstyle/ColourSelect.qml")
            }
        }

        ButtonRow {
            id: buttons

            // The window beside another is only half as wide
            readonly property real sidePadding: root.cappedWidth < 560 ? Tokens.padding.medium : Tokens.padding.extraLarge

            visible: !SettingsKit.active
            Layout.alignment: Qt.AlignHCenter
            spacing: Tokens.spacing.small

            IconTextButton {
                icon: "wallpaper"
                text: Tr.tr("Wallpapers")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                type: IconTextButton.Tonal
                horizontalPadding: buttons.sidePadding
                verticalPadding: Tokens.padding.medium
                disabled: !Config.background.wallpaperEnabled
                onClicked: root.nState.openSubPage("wallandstyle/WallpaperSelect.qml")
            }

            IconTextButton {
                icon: "crop"
                text: Tr.tr("Adjust")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                type: IconTextButton.Tonal
                horizontalPadding: buttons.sidePadding
                verticalPadding: Tokens.padding.medium
                disabled: !Config.background.wallpaperEnabled
                onClicked: SettingsKit.services.widgets.engine.adjusting = true
            }

            IconTextButton {
                icon: "palette"
                text: Tr.tr("Colours")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                type: IconTextButton.Tonal
                horizontalPadding: buttons.sidePadding
                verticalPadding: Tokens.padding.medium
                onClicked: root.nState.openSubPage("wallandstyle/ColourSelect.qml")
            }
        }

        ToggleRow {
            first: true
            text: Tr.tr("Display wallpaper")
            checked: Config.background.wallpaperEnabled
            onToggled: GlobalConfig.background.wallpaperEnabled = checked
        }

        ToggleRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            visible: !SettingsKit.active
            text: Tr.tr("Icons on the desktop")
            subtext: Tr.tr("Files of the folder Desktop, with a menu of their own")
            checked: SettingsKit.services?.files?.view("").showIcons ?? false
            onToggled: SettingsKit.services.files.setViewOption("showIcons", checked)
        }

        ToggleRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            text: Tr.tr("Transparency")
            // TRANSLATORS: %1/%2 = opacity values from 0 to 1 for the base surface and layered surfaces
            subtext: Tr.tr("Base %1, layers %2").arg(Tokens.transparency.base).arg(Tokens.transparency.layers)
            checked: Tokens.transparency.enabled
            onToggled: GlobalConfig.appearance.transparency.enabled = checked
        }

        ToggleRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            text: Tr.tr("Blur")
            subtext: Tr.tr("Blur shell surfaces")
            disabled: !Tokens.transparency.enabled
            checked: Tokens.transparency.blurEnabled
            onToggled: GlobalConfig.appearance.transparency.blurEnabled = checked
        }

        ToggleRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            last: true
            text: Tr.tr("Dark theme")
            checked: Colours.mode === ColoursImpl.Dark
            onToggled: Colours.setMode(checked ? ColoursImpl.Dark : ColoursImpl.Light)
        }

        Group {
            NavRow {
                icon: "text_fields"
                text: Tr.tr("Fonts")
                subtext: Tr.tr("See, install and remove them")
                onClicked: root.nState.openSubPage("fonts/FontsPage.qml")
            }

            NavRow {
                visible: SettingsKit.pageIndex("accessibility") < 0
                icon: "format_size"
                text: Tr.tr("Text and pointer")
                subtext: Tr.tr("Size of text, letters of programs, colour filters, mouse pointer")
                onClicked: root.nState.openSubPage("wallandstyle/TextPage.qml")
            }
        }
    }
}
