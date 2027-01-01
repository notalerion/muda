// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.look

// What happened, what goes with it, and exactly what is sent. Sent only by the button, and only when there is an address
Item {
    id: root

    required property var diag
    property string screenName: ""

    property string kind: "broken"
    property bool recent: true
    property string picture: ""
    property bool showing: false
    // What diagnostics.py wrote down for the choices of now; stale: they changed since
    property string shown: ""
    property int choices: 0
    property int written: -1
    readonly property bool stale: root.written !== root.choices
    property string problem: ""
    property string keptId: ""
    property bool busy: false

    signal aside(away: bool)
    signal done

    function changed(): void {
        root.choices += 1;
        root.problem = "";
        if (root.showing)
            again.restart();
    }

    function fill(then: var): void {
        if (!root.stale) {
            then?.();
            return;
        }
        const turn = root.choices;
        root.diag.draft({ text: text.text, kind: root.kind, recent: root.recent, picture: root.picture !== "" }, said => {
            if (!said.ok) {
                root.written = -1;
                root.busy = false;
                root.problem = Tr.tr("That did not work: %1").arg(said.error ?? "");
                return;
            }
            if (turn !== root.choices) {
                if (then)
                    root.fill(then);
                return;
            }
            root.written = turn;
            root.shown = said.shown;
            then?.();
        });
    }

    // The words that are shown are the words that are kept
    function keep(send: bool): void {
        if (root.busy)
            return;
        again.stop();
        root.busy = true;
        root.fill(() => root.diag.keep(said => {
                root.busy = false;
                if (!said.ok) {
                    root.written = -1;
                    root.problem = Tr.tr("That did not work: %1").arg(said.error ?? "");
                    return;
                }
                root.keptId = said.id;
                if (send)
                    root.diag.send(said.id);
            }));
    }

    onKindChanged: root.changed()
    onRecentChanged: root.changed()
    onPictureChanged: root.changed()
    Keys.onEscapePressed: root.done()
    Component.onCompleted: text.forceActiveFocus()

    Timer {
        id: again

        interval: 400
        onTriggered: {
            if (!root.busy)
                root.fill(null);
        }
    }

    // The window has to be gone from the screen first
    Timer {
        id: shoot

        interval: 500
        onTriggered: root.diag.takePicture(root.screenName, said => {
            root.aside(false);
            if (said.ok)
                root.picture = `file://${said.path}?${Date.now()}`;
            else
                root.problem = Tr.tr("That did not work: %1").arg(said.error ?? "");
        })
    }

    Flickable {
        id: page

        visible: root.keptId === ""
        enabled: !root.busy
        anchors {
            fill: parent
            margins: 28
            topMargin: 44
            bottomMargin: 84
        }
        contentHeight: column.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: column

            width: page.width
            spacing: 10

            LookText {
                width: parent.width
                text: Tr.tr("Report a problem")
                font.family: Look.titleFont
                font.pixelSize: Look.title
                font.weight: Look.nothing ? Font.Black : Font.DemiBold
            }
            Flow {
                width: parent.width
                spacing: 8

                Repeater {
                    model: root.diag?.kinds ?? []

                    LookButton {
                        required property var modelData

                        implicitWidth: Math.max(80, textWidth.width + 28)
                        text: modelData.name
                        primary: root.kind === modelData.id
                        onClicked: root.kind = modelData.id

                        TextMetrics {
                            id: textWidth

                            font.family: Look.smallFont
                            font.pixelSize: Look.text
                            text: modelData.name
                        }
                    }
                }
            }
            Rectangle {
                width: parent.width
                height: 150
                radius: Look.small
                color: Look.field
                border.width: 1
                border.color: text.activeFocus ? (Look.nothing ? Look.fg : Look.accent) : Look.fieldLine

                Flickable {
                    id: paper

                    anchors.fill: parent
                    anchors.margins: 12
                    contentHeight: text.height
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    TextEdit {
                        id: text

                        width: paper.width
                        height: Math.max(implicitHeight, paper.height)
                        textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.Wrap
                        color: Look.fg
                        selectionColor: Look.accent
                        selectedTextColor: Look.accentFg
                        selectByMouse: true
                        font.family: Look.font
                        font.pixelSize: Look.text
                        KeyNavigation.priority: KeyNavigation.BeforeItem
                        KeyNavigation.tab: withRecent
                        onTextChanged: root.changed()
                        onCursorRectangleChanged: {
                            if (cursorRectangle.y < paper.contentY)
                                paper.contentY = cursorRectangle.y;
                            else if (cursorRectangle.y + cursorRectangle.height > paper.contentY + paper.height)
                                paper.contentY = cursorRectangle.y + cursorRectangle.height - paper.height;
                        }

                        LookText {
                            visible: text.text === ""
                            width: parent.width
                            soft: true
                            text: root.kind === "idea" ? Tr.tr("What would you like?") : Tr.tr("What happened, and what did you do just before?")
                        }
                    }
                }
            }
            LookRow {
                id: withRecent

                width: parent.width
                toggle: true
                chosen: root.recent
                title: Tr.tr("Add what Muda noted lately")
                sub: Tr.tr("The last 10 minutes, the last errors of the shell, versions. No names, titles, files or networks")
                onClicked: root.recent = !root.recent
            }
            LookRow {
                width: parent.width
                toggle: true
                chosen: root.picture !== ""
                title: Tr.tr("Add a picture of the screen")
                sub: Tr.tr("It shows everything that is open on this screen now. Look at it below first")
                onClicked: {
                    if (root.picture !== "") {
                        root.picture = "";
                        return;
                    }
                    root.showing = true;
                    root.aside(true);
                    shoot.restart();
                }
            }
            LookButton {
                text: root.showing ? Tr.tr("Hide what is sent") : Tr.tr("Show what is sent")
                onClicked: {
                    root.showing = !root.showing;
                    root.fill(null);
                }
            }
            Sent {
                visible: root.showing
                width: parent.width
                words: root.shown
                picture: root.picture
            }
        }
    }

    LookText {
        anchors {
            left: parent.left
            leftMargin: 28
            right: buttons.left
            rightMargin: 16
            verticalCenter: buttons.verticalCenter
        }
        visible: root.keptId === ""
        soft: root.problem === ""
        color: root.problem !== "" ? Look.bad : Look.subfg
        font.pixelSize: 12
        maximumLineCount: 3
        elide: Text.ElideRight
        text: root.problem || (root.diag?.canSend ? Tr.tr("Send puts it in a public box: anybody could read it. Look at the picture first") : Tr.tr("It stays on this computer: Settings, Diagnostics"))
    }

    Row {
        id: buttons

        anchors {
            right: parent.right
            bottom: parent.bottom
            margins: 24
        }
        spacing: 8

        LookButton {
            visible: root.keptId === ""
            enabled: text.text.trim() !== "" && !root.busy
            primary: !(root.diag?.canSend ?? false)
            text: Tr.tr("Keep")
            onClicked: root.keep(false)
        }
        LookButton {
            visible: root.keptId === "" && (root.diag?.canSend ?? false)
            enabled: text.text.trim() !== "" && !root.busy
            primary: true
            text: Tr.tr("Send")
            onClicked: root.keep(true)
        }
        LookButton {
            visible: root.keptId !== ""
            primary: true
            text: Tr.tr("Close")
            onClicked: root.done()
        }
    }

    Column {
        readonly property var kept: (root.diag?.reports ?? []).find(r => r.id === root.keptId) ?? null

        visible: root.keptId !== ""
        anchors.centerIn: parent
        width: parent.width - 80
        spacing: 10

        LookText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            font.family: Look.titleFont
            font.pixelSize: 22
            text: parent.kept?.state === "sent" ? Tr.tr("Sent. Thank you") : Tr.tr("Kept")
        }
        LookText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            soft: true
            color: root.diag?.failed ? Look.bad : Look.subfg
            text: root.diag?.failed ? root.diag.message : Tr.tr("You find it in Settings, Diagnostics, and can delete it there.")
        }
    }

    component Sent: Rectangle {
        id: sent

        property string words: ""
        property string picture: ""

        height: inside.height + 24
        radius: Look.small
        color: Look.card
        border.width: 1
        border.color: Look.line

        Column {
            id: inside

            x: 12
            y: 12
            width: parent.width - 24
            spacing: 10

            LookText {
                width: parent.width
                font.family: "monospace"
                font.pixelSize: 11
                wrapMode: Text.WrapAnywhere
                text: sent.words
            }
            Image {
                visible: sent.picture !== ""
                width: parent.width
                height: visible && sourceSize.width > 0 ? width * implicitHeight / Math.max(1, implicitWidth) : 0
                fillMode: Image.PreserveAspectFit
                source: sent.picture
                cache: false
                asynchronous: true
            }
        }
    }
}
