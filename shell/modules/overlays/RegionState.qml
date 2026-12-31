import QtQuick
import qs.pieces

QtObject {
    property bool selecting
    property bool empty: true
    property bool selectClients: true
    property bool showCrosshair
    property bool canReadText // the overlay can copy the text of the region
    property bool readText
    property point start
    property point end

    readonly property rect rect: Snip.between(start, end)

    signal cancelled

    function clear(): void {
        selecting = false;
        empty = true;
    }
}
