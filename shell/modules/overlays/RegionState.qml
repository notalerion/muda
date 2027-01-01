import QtQuick
import qs.pieces

QtObject {
    property bool selecting
    property bool empty: true
    property bool selectClients: true
    property bool showCrosshair
    property bool canReadText // the overlay can copy the text of the region
    property bool readText
    property bool canScroll
    property bool scrolls
    property var secondsToWait: []
    property point start
    property point end

    readonly property rect rect: Snip.between(start, end)

    signal cancelled
    signal waitAsked(seconds: int)

    function clear(): void {
        selecting = false;
        empty = true;
    }
}
