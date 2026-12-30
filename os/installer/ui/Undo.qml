import QtQuick

// Takes back the last step, or all
Row {
    id: root

    required property var app

    spacing: 8

    Small {
        text: T.tr("Undo")
        onClicked: root.app.todo = root.app.todo.slice(0, -1)
    }
    Small {
        text: T.tr("Undo all")
        onClicked: root.app.todo = []
    }
}
