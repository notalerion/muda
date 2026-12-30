import QtQuick
import QtQuick.Window
import "../installer/ui"

// Pictures of every page: qml6 os/test/ui-shots.qml -- FOLDER
Window {
    id: win

    property int page: 0
    property bool busy: false
    property var pages: []

    width: 1920
    height: 1080
    visible: true

    Main { id: main; anchors.fill: parent; second: true; size: 300; Component.onCompleted: win.pages = [...steps.map(s => s.id), "disks"] }
    Timer {
        interval: 500
        running: true
        repeat: true
        onTriggered: {
            if (later.running || win.busy) return;
            // After all pages the one of "Advanced", with Muda in the free space
            if (win.page >= win.pages.length) return Qt.quit();
            if (win.pages[win.page] === "disks") {
                main.custom = true;
                main.add({ do: "usual", disk: main.disks[0].serial, start: main.disks[0].gaps[0].start, lock: true, id: 1 });
            }
            main.at = win.pages[win.page];
            later.start();
        }
    }
    Timer {
        id: later
        interval: 250
        onTriggered: win.busy = main.grabToImage(r => { const a = Qt.application.arguments; r.saveToFile(`${a[a.length - 1]}/instalador-${String(win.page + 1).padStart(2, "0")}-${main.at}.png`); win.page++; win.busy = false; })
    }
}
