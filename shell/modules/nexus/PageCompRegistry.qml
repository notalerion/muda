pragma Singleton

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

QtObject {
    id: root

    readonly property list<Component> pageComps: [
        // Appearance
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/WallpaperAndStyle.qml"),
                    Qt.resolvedUrl("pages/wallandstyle/WallpaperSelect.qml"),
                    Qt.resolvedUrl("pages/wallandstyle/WallpaperCategory.qml"),
                    Qt.resolvedUrl("pages/wallandstyle/ColourSelect.qml"),
                    Qt.resolvedUrl("pages/fonts/FontsPage.qml"),
                    Qt.resolvedUrl("pages/fonts/FontPage.qml")
                ]
            }
        },

        // Connectivity
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/NetworkPage.qml"),
                    Qt.resolvedUrl("pages/network/ConnectionPage.qml"),
                    Qt.resolvedUrl("pages/network/AddNetworkPage.qml"),
                    Qt.resolvedUrl("pages/network/DialUpPage.qml"),
                    Qt.resolvedUrl("pages/network/AddVpnPage.qml"),
                    Qt.resolvedUrl("pages/network/AllNetworksPage.qml"),
                    Qt.resolvedUrl("pages/network/SavedNetworksPage.qml")
                ]
            }
        },
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/BluetoothPage.qml"),
                    Qt.resolvedUrl("pages/bluetooth/BtDeviceInfo.qml")
                ]
            }
        },
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/AudioPage.qml"),
                    Qt.resolvedUrl("pages/audio/AppVolumes.qml"),
                    Qt.resolvedUrl("pages/audio/DevicePage.qml"),
                    Qt.resolvedUrl("pages/audio/EqualiserPage.qml")
                ]
            }
        },

        // System
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/UpdatesPage.qml"),
                    Qt.resolvedUrl("pages/updates/WaysBackPage.qml"),
                    Qt.resolvedUrl("pages/updates/FilesPage.qml"),
                    Qt.resolvedUrl("pages/updates/HistoryPage.qml")
                ]
            }
        },
        Component {
            PlaceholderComp {}
        },

        // Shell
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/PanelsPage.qml"),
                    Qt.resolvedUrl("pages/panels/DashboardPanel.qml"),
                    Qt.resolvedUrl("pages/panels/TaskbarPanel.qml"),
                    Qt.resolvedUrl("pages/panels/LauncherPanel.qml"),
                    Qt.resolvedUrl("pages/panels/SidebarPanel.qml"),
                    Qt.resolvedUrl("pages/panels/UtilitiesPanel.qml"),
                    Qt.resolvedUrl("pages/panels/OsdPanel.qml"),
                    Qt.resolvedUrl("pages/panels/taskbar/BarWorkspaces.qml"),
                    Qt.resolvedUrl("pages/panels/taskbar/BarActiveWindow.qml"),
                    Qt.resolvedUrl("pages/panels/taskbar/BarTray.qml"),
                    Qt.resolvedUrl("pages/panels/taskbar/BarStatusIcons.qml"),
                    Qt.resolvedUrl("pages/panels/taskbar/BarClock.qml")
                ]
            }
        },
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/AppsPage.qml"),
                    Qt.resolvedUrl("pages/apps/AllApps.qml"),
                    Qt.resolvedUrl("pages/apps/AppInfo.qml"),
                    Qt.resolvedUrl("pages/apps/StartupApps.qml"),
                    Qt.resolvedUrl("pages/apps/TerminalPage.qml")
                ]
            }
        },
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/ServicesPage.qml"),
                    Qt.resolvedUrl("pages/services/NotificationsPage.qml"),
                    Qt.resolvedUrl("pages/services/KnownPage.qml")
                ]
            }
        },
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/LanguageAndRegion.qml"),
                    Qt.resolvedUrl("pages/language/DateTimePage.qml")
                ]
            }
        },

        // About
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/AboutPage.qml")
                ]
            }
        },

        // Styles
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/StylesPage.qml")
                ]
            }
        },

        // Shared desk
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/SharedDeskPage.qml")
                ]
            }
        },

        // Devices of the computer
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/HardwarePage.qml"),
                    Qt.resolvedUrl("pages/hardware/PrintersPage.qml"),
                    Qt.resolvedUrl("pages/hardware/InputPage.qml"),
                    Qt.resolvedUrl("pages/hardware/DeviceTreePage.qml"),
                    Qt.resolvedUrl("pages/hardware/StoragePage.qml"),
                    Qt.resolvedUrl("pages/hardware/ControllersPage.qml"),
                    Qt.resolvedUrl("pages/hardware/DisksPage.qml"),
                    Qt.resolvedUrl("pages/hardware/VolumePage.qml"),
                    Qt.resolvedUrl("pages/hardware/SpecialKeysPage.qml"),
                    Qt.resolvedUrl("pages/hardware/MachinePage.qml"),
                    Qt.resolvedUrl("pages/hardware/LightsPage.qml")
                ]
            }
        },

        // Accounts
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/AccountsPage.qml"),
                    Qt.resolvedUrl("pages/accounts/PicturePage.qml"),
                    Qt.resolvedUrl("pages/accounts/PasswordPage.qml"),
                    Qt.resolvedUrl("pages/accounts/UserPage.qml"),
                    Qt.resolvedUrl("pages/accounts/AddUserPage.qml"),
                    Qt.resolvedUrl("pages/accounts/LimitsPage.qml"),
                    Qt.resolvedUrl("pages/accounts/MoveInPage.qml")
                ]
            }
        },

        // Privacy
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/PrivacyPage.qml"),
                    Qt.resolvedUrl("pages/privacy/AppAccessPage.qml"),
                    Qt.resolvedUrl("pages/privacy/CredentialsPage.qml"),
                    Qt.resolvedUrl("pages/privacy/CredentialPage.qml"),
                    Qt.resolvedUrl("pages/privacy/DiagnosticsPage.qml")
                ]
            }
        },

        // Power
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/PowerPage.qml")
                ]
            }
        },

        // Security
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/SecurityPage.qml"),
                    Qt.resolvedUrl("pages/security/TunnelsPage.qml"),
                    Qt.resolvedUrl("pages/security/SecurityAppsPage.qml"),
                    Qt.resolvedUrl("pages/security/CheckPage.qml")
                ]
            }
        },

        // Something is wrong, cleaning, backup
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/CarePage.qml"),
                    Qt.resolvedUrl("pages/care/RepairPage.qml"),
                    Qt.resolvedUrl("pages/care/BackupPage.qml"),
                    Qt.resolvedUrl("pages/care/PlacePage.qml"),
                    Qt.resolvedUrl("pages/care/CopyPage.qml"),
                    Qt.resolvedUrl("pages/care/VersionsPage.qml"),
                    Qt.resolvedUrl("pages/hardware/StoragePage.qml")
                ]
            }
        },

        // Phones and near devices
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/NearPage.qml"),
                    Qt.resolvedUrl("pages/near/PhonePage.qml")
                ]
            }
        },

        // Open again and sets, games, swipes and corners
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/AgainPage.qml")
                ]
            }
        },
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/GamesPage.qml")
                ]
            }
        },
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/TouchPage.qml")
                ]
            }
        },
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/DisplayPage.qml")
                ]
            }
        }
    ]

    readonly property Component placeholderComp: Component {
        PlaceholderComp {}
    }

    component PlaceholderComp: Item {
        property NexusState nState // To avoid the warning from non-existent property

        ColumnLayout {
            anchors.centerIn: parent
            spacing: Tokens.padding.extraSmall

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: "handyman"
                color: Colours.palette.outlineVariant
                fontStyle: Tokens.font.icon.extraLarge
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: Tr.tr("Page under construction")
                color: Colours.palette.outlineVariant
                font: Tokens.font.title.large
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: Tr.tr("This page will be available in a future update.")
                color: Colours.palette.outlineVariant
                font: Tokens.font.body.large
            }
        }
    }
}
