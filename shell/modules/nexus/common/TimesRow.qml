// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at IdleLine.qml of the style nothing. Several times on one line, for a style that draws "TimesRow";
// the others get a ChoiceRow for each. events: [{ key, title, seconds }]
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var events: []

    signal picked(key: string, seconds: int)

    Layout.fillWidth: true
    implicitHeight: kitLoader.implicitHeight

    KitLoader {
        id: kitLoader

        row: root
        name: "TimesRow"
    }
}
