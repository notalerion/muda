import QtQuick

QtObject {
    id: root

    property string locale: "en_US"

    function tr(text) {
        return String(text ?? "");
    }
}
