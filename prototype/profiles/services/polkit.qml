import QtQuick

QtObject {
    id: root

    readonly property bool active: false
    readonly property string message: ""
    readonly property string prompt: ""
    readonly property bool responseVisible: false
    readonly property string iconName: ""
    readonly property string error: ""
    readonly property string actionId: ""
    readonly property string identity: ""
    readonly property string programPath: ""
    readonly property string programName: ""
    readonly property string programIcon: ""

    function submit(pw) {}
    function cancel() {}
}
