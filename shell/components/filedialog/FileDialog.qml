import QtQuick
import QtCore
import Quickshell
import Caelestia.I18n
import qs.components
import qs.utils

Scope {
    id: root

    property bool open: false
    property string title: Tr.tr("Select a file")
    property list<string> initialDir: Paths.location(StandardPaths.HomeLocation).split("/")
    property string initialName
    property list<string> nameFilters
    property int filters
    property bool save
    property string confirmLabel: save ? Tr.trCtx("Save", "button") : Tr.trCtx("Select", "button")
    readonly property alias item: window.item

    signal accepted(path: string)
    signal rejected

    onAccepted: root.open = false
    onRejected: root.open = false

    OpenedPart {
        id: window

        asked: root.open
        file: Qt.resolvedUrl("FileDialogWindow.qml")
        given: ({ loader: root })
    }
}
