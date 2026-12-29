// SPDX-License-Identifier: GPL-3.0-or-later
import Quickshell.Services.Polkit

// Isolated in its own file so shell/profiles/Services.qml loads cleanly
// even if Quickshell was built without Quickshell.Services.Polkit.
PolkitAgent {}
