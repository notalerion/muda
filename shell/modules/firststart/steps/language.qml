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
    readonly property var every: page.time.named(page.time.everyId.filter(id => page.here(id) || id.endsWith(".UTF-8")))
    readonly property var found: {
        const shown = find.word === "" ? page.every.filter(l => page.here(l.value) || /^(en_US|en_GB|es_ES|es_MX|pt_PT|pt_BR|fr_FR|de_DE|it_IT|nl_NL|pl_PL|ru_RU|uk_UA|tr_TR|ja_JP|ko_KR|zh_CN|ar_EG|hi_IN)\./.test(l.value)) : Find.find(page.every, find.word, l => `${l.text} ${l.value}`);
        const rank = l => l.value === page.now ? 2 : Number(page.here(l.value));
        return [...shown].sort((a, b) => rank(b) - rank(a));
    }

    function here(id: string): bool {
        return page.time.installed.includes(id);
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
            title: modelData.text
            chosen: modelData.value === page.now
            onClicked: page.time.speak(modelData.value)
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
