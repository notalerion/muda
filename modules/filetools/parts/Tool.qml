// SPDX-License-Identifier: GPL-3.0-or-later
// One tool of the window: a file in ../tools, opened by its name
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    property string title: ""
    property size size: Qt.size(600, 480)
    property bool showsFiles: true

    spacing: 16
}
