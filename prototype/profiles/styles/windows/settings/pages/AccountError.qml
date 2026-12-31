// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// What went wrong, or which service is missing; nothing otherwise
ErrorLabel {
    width: page?.width ?? 0
    gap: 12
    text: page?.services?.accounts?.trouble ?? ""
}
