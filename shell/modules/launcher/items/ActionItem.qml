import QtQuick

LauncherRow {
    id: root

    required property var modelData
    required property var list

    onStarted: root.modelData?.onClicked(root.list)
    name.text: root.modelData?.name ?? ""
    desc: root.modelData?.desc ?? ""

    RowSign {
        text: root.modelData?.icon ?? ""
    }
}
