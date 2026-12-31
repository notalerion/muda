// New: Save and Send of Check.qml, taken out for the fault page of the installer too; nothing else in the tree chooses a USB stick
import QtQuick

Column {
    id: root

    property string wait
    property string warning
    property string said
    property var sticks: []
    property string asking
    default property alias more: buttons.data

    signal findSticks
    signal save(where: string)
    signal send

    function choose(what: string): void {
        root.asking = root.asking === what ? "" : what;
        if (root.asking === "save")
            root.findSticks();
    }

    spacing: 12

    Words {
        width: parent.width
        visible: text !== ""
        text: root.asking === "send" ? root.warning : root.asking === "save" ? T.tr("The memory of the USB forgets at the restart: another stick keeps the file.") : root.said
        wrapMode: Text.Wrap
    }
    Flow {
        width: parent.width
        visible: root.asking !== ""
        spacing: 10

        Small { visible: root.asking === "send"; strong: true; text: T.tr("Send"); onClicked: { root.asking = ""; root.send(); } }
        Repeater {
            model: root.asking === "save" ? root.sticks : []

            Small {
                required property var modelData

                strong: true
                text: `${modelData.name} (${modelData.size})`
                onClicked: { const path = modelData.path; root.save(path); root.asking = ""; }
            }
        }
        Small { visible: root.asking === "save"; text: T.tr("Look for a stick again"); onClicked: root.findSticks() }
        Small { visible: root.asking === "save"; text: T.tr("Only until the restart"); onClicked: { root.asking = ""; root.save("home"); } }
        Small { text: T.tr("Cancel"); onClicked: root.asking = "" }
    }
    Row {
        id: buttons

        spacing: 10

        Small { text: T.tr("Save…"); why: root.wait; onClicked: root.choose("save") }
        Small { text: T.tr("Send…"); why: root.wait; onClicked: root.choose("send") }
    }
}
