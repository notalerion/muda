// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.firststart
import qs.modules.look
import qs.pieces

Item {
    id: page

    required property FirstStart start
    readonly property var layouts: page.start.all.layouts
    readonly property var found: {
        const used = l => page.layouts.chosen.some(c => c.layout === l.layout && c.variant === l.variant);
        const free = page.layouts.all.filter(l => !used(l));
        return find.word === "" ? free.filter(l => l.variant === "") : Find.find(free, find.word, l => `${l.name} ${l.layout}`);
    }

    Column {
        id: top

        width: parent.width
        spacing: 6

        Repeater {
            model: page.layouts.list

            LookRow {
                id: used

                required property var modelData
                required property int index

                width: parent.width
                title: modelData.name
                sub: index === 0 ? Tr.tr("In use after signing in") : ""
                chosen: index === 0
                onClicked: page.layouts.first(used.index)

                LookButton {
                    visible: page.layouts.list.length > 1
                    text: Tr.tr("Remove")
                    plain: true
                    onClicked: page.layouts.remove(used.index)
                }
            }
        }
        LookField {
            width: parent.width
            hint: Tr.tr("Write here to try it: ñ ç ß @ # €")
        }
        LookSearch {
            id: find

            width: parent.width
            hint: Tr.tr("Add another layout")
        }
    }
    LookList {
        anchors.fill: parent
        anchors.topMargin: top.height + 10
        model: page.found

        delegate: LookRow {
            required property var modelData

            width: ListView.view.width
            marks: false
            title: modelData.name
            onClicked: page.layouts.add(modelData.layout, modelData.variant)
        }
    }
}
