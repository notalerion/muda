import QtQuick
import QtQuick.Window
import "../installer/ui"

// Pictures of every page: qml6 os/test/ui-shots.qml -- FOLDER
Window {
    id: win

    property int page: 0
    property bool busy: false

    width: 1920
    height: 1080
    visible: true

    Main { id: main; anchors.fill: parent; second: true; size: 300 }
    Timer {
        interval: 500
        running: true
        repeat: true
        onTriggered: {
            if (later.running || win.busy) return;
            if (win.page >= main.steps.length) return Qt.quit();
            main.at = main.steps[win.page].id;
            later.start();
        }
    }
    Timer {
        id: later
        interval: 250
        onTriggered: win.busy = main.grabToImage(r => { const a = Qt.application.arguments; r.saveToFile(`${a[a.length - 1]}/instalador-${String(win.page + 1).padStart(2, "0")}-${main.at}.png`); win.page++; win.busy = false; })
    }
}
