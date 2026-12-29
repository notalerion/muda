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
                    Qt.resolvedUrl("pages/network/EthernetDetailPage.qml"),
                    Qt.resolvedUrl("pages/network/AddNetworkPage.qml"),
                    Qt.resolvedUrl("pages/network/NetworkDetailPage.qml"),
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
                    Qt.resolvedUrl("pages/bluetooth/BtDeviceInfo.qml"),
                    Qt.resolvedUrl("pages/bluetooth/BluetoothPairing.qml")
                ]
            }
        },
        Component {
            StackPage {
                pageUrls: [
                    Qt.resolvedUrl("pages/AudioPage.qml"),
                    Qt.resolvedUrl("pages/audio/AppVolumes.qml"),
                    Qt.resolvedUrl("pages/audio/DevicePage.qml")
                ]
            }
        },

        // System
        Component {
            PlaceholderComp {}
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
                    Qt.resolvedUrl("pages/apps/StartupApps.qml")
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
                    Qt.resolvedUrl("pages/hardware/VolumePage.qml")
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
                    Qt.resolvedUrl("pages/accounts/AddUserPage.qml")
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
                    Qt.resolvedUrl("pages/privacy/CredentialPage.qml")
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
