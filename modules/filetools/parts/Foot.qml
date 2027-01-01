// SPDX-License-Identifier: GPL-3.0-or-later
// What went wrong on the left, the buttons on the right
import QtQuick
import QtQuick.Layouts

RowLayout {
    id: foot

    property string note: ""
    property string go: ""
    property bool ready: true
    default property alias more: moreRow.data

    signal done()

    Layout.fillWidth: true
    spacing: 8

    Word {
        Layout.fillWidth: true
        text: Desk.error || foot.note
        color: Desk.error ? Style.bad : Style.dim
        wrapMode: Text.Wrap
        maximumLineCount: 2
    }

    Row {
        id: moreRow

        spacing: 8
    }

    Push {
        visible: foot.go !== ""
        main: true
        usable: foot.ready && !Desk.handingOver
        text: foot.go
        onClicked: foot.done()
    }
}
