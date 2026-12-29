pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n

QtObject {
    id: root

    // Of the words on the screen: without a catalogue for the system's language they are English, so the weekdays are too
    readonly property string locale: Tr.language !== "" || Qt.locale().name.startsWith("en") ? Tr.locale.name : "en_US"

    function tr(text) {
        return Tr.tr(String(text ?? ""));
    }
}
