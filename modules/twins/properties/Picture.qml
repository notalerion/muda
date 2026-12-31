// SPDX-License-Identifier: GPL-3.0-or-later
// The first of these icons that there is: names of the icon theme or paths
import QtQuick
import Quickshell

Image {
    property var names: []
    property int size: 16

    width: size
    height: size
    sourceSize: Qt.size(2 * size, 2 * size)
    source: {
        for (const name of names.filter(Boolean)) {
            const found = name.startsWith("/") ? `file://${encodeURI(name)}` : Quickshell.iconPath(name, true);
            if (found)
                return found;
        }
        return "";
    }
}
