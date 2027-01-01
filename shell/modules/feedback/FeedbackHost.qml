// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.components
import qs.modules.nexus
import qs.services

// The trail of an error: the panels of Caelestia's own look (those of the other styles come from ProfileHost)
Scope {
    id: root

    readonly property var diag: SettingsKit.services?.diagnostics ?? null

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
