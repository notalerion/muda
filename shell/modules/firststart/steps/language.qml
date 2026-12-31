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
    readonly property var time: page.start.all.timelang
    readonly property string now: String(page.time.locale.LANG ?? "")
    readonly property var found: {
        const list = [...new Set([...page.time.installed, ...page.time.available.filter(id => id.endsWith(".UTF-8"))])].map(id => ({
                    id,
                    name: page.time.languageName(id),
                    here: page.time.installed.includes(id)
                }));
        const shown = find.word === "" ? list.filter(l => l.here || /^(en_US|en_GB|es_ES|es_MX|pt_PT|pt_BR|fr_FR|de_DE|it_IT|nl_NL|pl_PL|ru_RU|uk_UA|tr_TR|ja_JP|ko_KR|zh_CN|ar_EG|hi_IN)\./.test(l.id)) : Find.find(list, find.word, l => `${l.name} ${l.id}`);
        return shown.sort((a, b) => Number(b.id === page.now) - Number(a.id === page.now) || Number(b.here) - Number(a.here) || a.name.localeCompare(b.name));
    }

    LookSearch {
        id: find

        width: parent.width
        hint: Tr.tr("Find a language or country")
    }
    LookList {
        anchors.fill: parent
        anchors.topMargin: find.height + 10
        anchors.bottomMargin: note.visible ? note.height + 8 : 0
        model: page.found

        delegate: LookRow {
            required property var modelData

            width: ListView.view.width
            title: modelData.name
            chosen: modelData.id === page.now
            onClicked: page.time.setLanguage(modelData.id, null)
        }
    }
    LookText {
        id: note

        visible: text !== ""
        anchors.bottom: parent.bottom
        width: parent.width
        soft: true
        text: page.time.error || (page.time.signInAgain ? Tr.tr("Programs use it after you sign in again.") : "")
        color: page.time.error ? Look.bad : Look.subfg
    }
}
