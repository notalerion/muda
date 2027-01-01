import QtQuick

OverlayLoader {
    id: root

    property bool annotate
    property rect region
    property bool canReadText
    property var secondsToWait: []
    property var stills: []

    signal saved(path: string)
    signal copied(path: string)
    signal failed
    signal unsupported
    signal textWanted(path: string)
    signal waitAsked(seconds: int)
    signal chosen(region: rect, readText: bool)
    signal longAsked(region: rect)

    onTextWanted: open = false
    onSaved: open = false
    onCopied: open = false
    onFailed: open = false
    onUnsupported: open = false
    onWaitAsked: open = false
    onChosen: open = false
    onLongAsked: open = false
    file: Qt.resolvedUrl("CaptureScreens.qml")
}
