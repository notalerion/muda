// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia
import Caelestia.I18n
import qs.components
import qs.modules.look
import qs.modules.nexus
import qs.services

// The window "Report a problem", nothing of it is loaded while it is closed; and for the trail of an error, the panels
// of Caelestia's own look (those of the other styles come from ProfileHost)
Scope {
    id: root

    readonly property var diag: SettingsKit.services?.diagnostics ?? null

    LazyLoader {
        active: root.diag?.asking ?? false

        FloatingWindow {
            id: window

            // Away for a moment while the picture of the screen is taken
            property bool aside: false

            title: Tr.tr("Report a problem")
            color: Look.windowBg
            visible: !window.aside
            implicitWidth: 560
            implicitHeight: 640
            // One size only: such a window floats
            minimumSize: Qt.size(560, 640)
            maximumSize: Qt.size(560, 640)
            onVisibleChanged: {
                if (!visible && !window.aside)
                    root.diag.asking = false;
            }
            Component.onDestruction: {
                root.diag?.discard();
                Qt.callLater(() => CUtils.trimHeap());
            }

            FeedbackView {
                anchors.fill: parent
                diag: root.diag
                screenName: window.screen?.name ?? ""
                onAside: away => window.aside = away
                onDone: root.diag.asking = false
            }
        }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: one

            required property ShellScreen modelData
            readonly property ScreenState state: ShellState.forScreen(one.modelData)

            Connections {
                target: one.state

                function onLauncherChanged(): void {
                    root.diag?.did(one.state.launcher ? "opened" : "closed", "launcher");
                }
                function onSidebarChanged(): void {
                    root.diag?.did(one.state.sidebar ? "opened" : "closed", "notifications");
                }
                function onUtilitiesChanged(): void {
                    root.diag?.did(one.state.utilities ? "opened" : "closed", "utilities");
                }
                function onDashboardChanged(): void {
                    root.diag?.did(one.state.dashboard ? "opened" : "closed", "dashboard");
                }
                function onSessionChanged(): void {
                    root.diag?.did(one.state.session ? "opened" : "closed", "power");
                }
            }
        }
    }
}
