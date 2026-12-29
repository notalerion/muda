pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n

QtObject {
    id: root

    readonly property string locale: Tr.locale.name

    function tr(text) {
        return Tr.tr(String(text ?? ""));
    }
}
