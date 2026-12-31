import QtQuick

QtObject {
    property string currentName
    property bool hasCurrent
    property string screenName

    signal detachRequested(mode: string)
}
