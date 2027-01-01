// SPDX-License-Identifier: GPL-3.0-or-later
// A part that is read from its file when it is asked for and let go after it. `given` is what it has from its first moment.
// From: shell/profiles/ScreenKeyboard.qml. LazyLoader of Quickshell reads the file while it is off, and a Loader that is switched on again has forgotten `given`:
// https://doc.qt.io/qt-6/qml-qtquick-loader.html#setSource-method
import QtQuick

Loader {
    id: root

    required property bool asked
    required property url file
    property var given: ({})
    property bool begun: false
    readonly property bool there: root.begun && root.asked

    onThereChanged: {
        if (root.there)
            root.setSource(root.file, root.given);
        else
            root.source = "";
    }
    Component.onCompleted: root.begun = true
}
