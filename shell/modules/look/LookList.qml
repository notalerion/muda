// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

ListView {
    clip: true
    spacing: Look.windows ? 4 : 6
    boundsBehavior: Flickable.StopAtBounds
    keyNavigationEnabled: false
}
