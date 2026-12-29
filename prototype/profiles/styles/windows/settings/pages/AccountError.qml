// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// What went wrong, or which service is missing; nothing otherwise
ErrorLabel {
    readonly property var accounts: page?.services?.accounts ?? null

    width: page?.width ?? 0
    bottomPadding: 12
    text: accounts?.error ? page.tr(accounts.error) : accounts?.state === "missing" ? page.tr("Accounts cannot be changed here: the package accountsservice is missing or does not run.") : ""
}
