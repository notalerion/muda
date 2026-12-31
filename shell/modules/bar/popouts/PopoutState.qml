import QtQuick

QtObject {
    property string currentName
    property bool hasCurrent
    property string screenName
    property string passwordSsid

    property bool byDrag
    property Item dragged: null

    function carry(over: Item, inside: bool): void {
        if (inside)
            dragged = over;
        else if (dragged === over)
            dragged = null;
    }

    signal detachRequested(mode: string)
}
