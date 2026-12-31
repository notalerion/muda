// SPDX-License-Identifier: GPL-3.0-or-later
// The first of these icons that there is: names of the icon theme or paths. app: the picture of a program, { id, icon }
import QtQuick
import Quickshell
import "../kit"

Image {
    property var names: []
    property var app: null
    property int size: 16

    width: size
    height: size
    sourceSize: Qt.size(2 * size, 2 * size)
    source: {
        if (app)
            return Pictures.program(app.id ?? "", app.icon ?? "") || Pictures.generic;
        for (const name of names.filter(Boolean)) {
            const found = name.startsWith("/") ? `file://${encodeURI(name)}` : Quickshell.iconPath(name, true);
            if (found)
                return found;
        }
        return "";
    }
}
