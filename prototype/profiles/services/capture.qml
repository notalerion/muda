import QtQuick

QtObject {
    id: root

    function screenshot(mode) {}
    function screenshotArea(x, y, w, h, edit, points) {}
    readonly property bool canReadText: false
    readonly property bool textBusy: false
    readonly property bool textFailed: false
    readonly property var textLines: []
    function newTextFile() { return ""; }
    function readText(file, x, y, w, h) {}
    function copyText(text) {}
    function record(region, sound) {}
    function recordArea(x, y, w, h, sound) {}
    function colorPicker() {}
}
