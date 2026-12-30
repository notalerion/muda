// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.I18n

// What the person signed in here may use, as an administrator has set it (modules/accounts/system/accounts-root).
// The time is kept by the system. The programs only here: they are not shown and not started
Singleton {
    id: root

    readonly property string user: String(Quickshell.env("USER") || "")
    // null = everything
    property var programs: null
    property int said: 0

    function allowed(id: string): bool {
        return root.programs === null || root.programs.includes(id.replace(/\.desktop$/, "")) || id === "muda-settings";
    }

    property bool hasPolicy: false

    function read(): void {
        let own = null;
        let anyLimits = false;
        try {
            const parsed = JSON.parse(policy.text());
            anyLimits = Boolean(parsed?.limits && Object.keys(parsed.limits).length > 0);
            own = parsed?.limits?.[root.user]?.programs ?? null;
        } catch (e) {}
        root.programs = own;
        root.hasPolicy = anyLimits;
    }

    FileView {
        id: policy

        path: "/etc/muda/accounts.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.read()
        onLoadFailed: {
            root.programs = null;
            root.hasPolicy = false;
        }
    }

    FileView {
        id: left

        path: root.hasPolicy ? "/run/muda-accounts/left.json" : ""
        printErrors: false
        watchChanges: root.hasPolicy
        onFileChanged: reload()
        onLoaded: {
            let rest = 0;
            try {
                rest = JSON.parse(text())[root.user] ?? 0;
            } catch (e) {}
            const step = [1, 5, 10].find(m => rest > 0 && rest <= m) ?? 0;
            if (step !== 0 && step !== root.said)
                Toaster.toast(Tr.tr("Your time is nearly over"), Tr.tr("Minutes left: %1. Save your work, then you are signed out").arg(rest), "timer", Toast.Warning);
            root.said = step;
        }
    }
}
