import QtQuick

OverlayLoader {
    id: root

    signal selected(region: rect)

    onSelected: open = false
    file: Qt.resolvedUrl("RegionSelectScreens.qml")
}
