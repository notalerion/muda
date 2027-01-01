// SPDX-License-Identifier: GPL-3.0-or-later
// From: pages/AppsPage.qml and pages/apps/AllApps.qml: a program in a list, with its icon, its words and a heart for a favourite
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Caelestia.Models
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.utils

RowLayout {
    id: root

    required property Program app
    property alias about: words.subtext

    spacing: Tokens.spacing.medium

    IconImage {
        asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
        implicitSize: Math.round(Tokens.font.icon.large.pointSize * 1.8)
        source: Icons.apps.icon(root.app?.icon ?? "") || Icons.appPicture(root.app?.id ?? "")
    }

    RowWords {
        id: words

        text: root.app?.name ?? ""
        subtext: (root.app?.comment || root.app?.genericName) ?? ""
        subLabel.wrapMode: Text.NoWrap
    }

    MaterialIcon {
        visible: Strings.testRegexList(GlobalConfig.launcher.favouriteApps, root.app?.id ?? "")
        text: "favorite"
        fill: 1
        color: Colours.palette.primary
        fontStyle: Tokens.font.icon.small
    }
}
