// SPDX-License-Identifier: GPL-3.0-or-later
// Open with > Choose another app: the fitting applications first, then all others.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import "links.js" as Links

Question {
    id: root

    property string path: ""
    readonly property var answer: root.services?.files?.openWith ?? ({})
    property bool ready: root.path !== "" && root.answer.path === root.path
    property string type: root.ready ? String(root.answer.mime ?? "") : ""
    property var suggested: root.ready ? (root.answer.apps ?? []) : []
    property var others: root.ready ? (root.answer.others ?? []) : []
    property string ending: root.endingOf(root.path)
    readonly property string fileTitle: root.ending !== "" ? root.tr("Select an app to open this .%1 file").arg(root.ending) : root.tr("Select an app to open this file")
    property string scheme: ""
    property string link: ""
    readonly property string address: Links.addressOrWholeLink(root.link)
    readonly property string linkTitle: root.scheme === "mailto" ? root.tr("Write an email") : root.tr("Select an app to open this %1 link").arg(root.scheme)
    readonly property string sentenceText: root.scheme !== "" ? root.linkSentence(Links.kind(root.scheme))
        : root.ending !== "" ? root.tr("No program on this computer opens .%1 files.").arg(root.ending) : root.tr("No program on this computer opens this kind of file.")
    property bool choosingMail: false
    property var inBrowser: mail => {}
    readonly property var mails: (root.services?.offers?.mails ?? []).map(m => ({ id: m.id, name: m.name, summary: m.site, icon: "internet-mail" }))
    property string note: ""
    property var open: (app, always) => {
        root.services?.files?.openWithApp(root.path, app, always);
        root.done();
    }

    property var take: app => {
        root.services?.offers?.take(app.key, root.path, "");
        root.done();
    }
    readonly property bool orphan: root.ready && root.suggested.length === 0
    readonly property var offered: root.orphan && root.services?.offers?.type === root.type ? root.services.offers.apps : []
    property bool everyApp: false
    readonly property bool offering: root.offered.length > 0 && !root.everyApp
    readonly property bool linkNobodyOpens: root.scheme !== "" && root.orphan
    readonly property bool listing: !root.offering && !(root.scheme !== "" && (!root.ready || root.orphan))
    readonly property string soughtType: root.orphan ? root.type : ""

    onSoughtTypeChanged: {
        if (root.soughtType !== "")
            root.services?.offers?.look(root.soughtType);
    }
    onOfferedChanged: {
        if (field.text !== "" || root.chosenId !== "")
            root.everyApp = true;
    }
    onOfferingChanged: {
        if (root.listing)
            Qt.callLater(() => field.forceActiveFocus());
    }

    property string chosenId: ""
    readonly property var fitting: root.suggested.filter(root.isSought)
    readonly property var apps: root.fitting.concat(root.others.filter(root.isSought))
    readonly property int chosen: Math.max(0, root.apps.findIndex(app => app.id === root.chosenId))

    signal done()

    function linkSentence(kind: string): string {
        switch (kind) {
        case "mailto":
            return root.tr("No program on this computer opens mail addresses.");
        case "tel":
            return root.tr("No program on this computer opens phone numbers.");
        case "sms":
            return root.tr("No program on this computer opens text messages.");
        case "magnet":
            return root.tr("No program on this computer opens magnet links.");
        case "webcal":
            return root.tr("No program on this computer opens calendars.");
        case "geo":
            return root.tr("No program on this computer opens places on a map.");
        default:
            return root.tr("No program on this computer opens %1 links.").arg(root.scheme);
        }
    }

    function launch(always: bool): void {
        const app = root.apps[root.chosen];
        if (app)
            root.open(app.id, always);
    }

    function enter(event: var): void {
        if (!event.isAutoRepeat)
            root.launch(false);
    }

    function choose(index: int): void {
        root.chosenId = root.apps[Math.max(0, Math.min(root.apps.length - 1, index))]?.id ?? "";
    }

    function endingOf(name: string): string {
        return (/[^/]\.([^./]+)$/.exec(name) ?? ["", ""])[1];
    }

    function bare(text: string): string {
        return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }

    function isSought(app: var): bool {
        return root.bare(`${app.name} ${app.id}`).includes(root.bare(field.text.trim()));
    }

    dialogWidth: root.scheme !== "" ? 480 : 400
    title: root.fileTitle
    onDismissed: root.done()
    Component.onCompleted: {
        if (root.path !== "")
            root.services?.files?.loadOpenWith(root.path);
    }
    readonly property var linkActions: [
        ...(root.address !== "" ? [{ label: Links.kind(root.scheme) === "mailto" ? root.tr("Copy the address") : root.tr("Copy"), run: () => {
                    Quickshell.clipboardText = root.address;
                    root.dismissed();
                } }] : []),
        ...(root.scheme === "mailto" && root.link !== "" ? [{ label: root.tr("In the browser"), run: () => {
                    root.services?.offers?.lookMails();
                    root.choosingMail = true;
                } }] : []),
        { label: root.tr("Close"), run: () => root.dismissed() }
    ]
    actions: root.choosingMail ? [
        { label: root.tr("Back"), run: () => root.choosingMail = false }
    ] : root.linkNobodyOpens ? root.linkActions : root.offering ? [
        { label: root.tr("Show all programs"), run: () => root.everyApp = true }
    ] : [
        { label: root.tr("Always"), enabled: root.apps.length > 0, run: () => root.launch(true) },
        { label: root.tr("Just once"), primary: true, enabled: root.apps.length > 0, run: () => root.launch(false) }
    ]

    Text {
        id: asker

        visible: text !== ""
        width: parent.width
        height: visible ? implicitHeight + 12 : 0
        text: root.note
        textFormat: Text.PlainText
        elide: Text.ElideMiddle
        font.family: root.skin.font
        font.pixelSize: 14
        color: root.skin.soft
    }

    Text {
        id: sentence

        visible: root.orphan
        y: asker.height
        width: parent.width
        height: visible ? implicitHeight + 12 : 0
        text: root.choosingMail ? root.tr("Where do you read your mail? Mail links open there from now on.") : root.sentenceText
            + (root.offering ? ` ${root.tr("These from the Store do:")}` : "")
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font.family: root.skin.font
        font.pixelSize: 14
        color: root.skin.fg
    }

    StoreOffers {
        visible: root.offering || root.choosingMail
        y: sentence.y + sentence.height
        width: parent.width
        height: visible ? implicitHeight : 0
        skin: root.skin
        services: root.services
        apps: root.choosingMail ? root.mails : root.offering ? root.offered : []
        onTaken: app => root.choosingMail ? root.inBrowser(app) : root.take(app)
    }

    Rectangle {
        id: search

        visible: root.listing
        y: sentence.y + sentence.height
        width: parent.width
        height: visible ? 32 : 0
        radius: root.skin.plateRadius
        color: root.skin.field
        border.width: 1
        border.color: field.activeFocus ? root.skin.accent : root.skin.fieldBorder

        TextInput {
            id: field

            anchors.fill: parent
            anchors.leftMargin: 11
            anchors.rightMargin: 11
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            focus: true
            activeFocusOnTab: true
            font.family: root.skin.font
            font.pixelSize: 14
            color: root.skin.fg
            selectByMouse: true
            selectionColor: root.skin.accent
            selectedTextColor: root.skin.accentInk
            Keys.onUpPressed: root.choose(root.chosen - 1)
            Keys.onDownPressed: root.choose(root.chosen + 1)
            Keys.onReturnPressed: event => root.enter(event)
            Keys.onEnterPressed: event => root.enter(event)
            Component.onCompleted: forceActiveFocus()

            HoverHandler {
                cursorShape: Qt.IBeamCursor
            }
        }

        Text {
            visible: field.text === ""
            anchors.fill: field
            verticalAlignment: Text.AlignVCenter
            text: root.tr("Search")
            textFormat: Text.PlainText
            font: field.font
            color: root.skin.soft
        }
    }

    Text {
        visible: root.listing && root.apps.length === 0 && field.text.trim() !== ""
        y: list.y + 16
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: root.tr("No results")
        textFormat: Text.PlainText
        font.family: root.skin.font
        font.pixelSize: 14
        color: root.skin.soft
    }

    ListView {
        id: list

        visible: root.listing
        y: search.y + search.height + 8
        width: parent.width
        height: visible ? Math.min(400, root.height - 300 - asker.height - sentence.height) : 0
        clip: true
        model: root.apps
        currentIndex: root.chosen
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {
            id: bar

            contentItem: Rectangle {
                implicitWidth: bar.active ? 4 : 2
                radius: 2
                color: root.skin.soft
                opacity: bar.active && bar.size < 1 ? 0.5 : 0
            }
        }

        delegate: Item {
            id: row

            required property var modelData
            required property int index
            readonly property string heading: row.index === 0 && root.fitting.length > 0 ? root.tr("Suggested apps")
                : (row.index === root.fitting.length ? root.tr("More options") : "")

            width: list.width
            height: plate.height + (row.heading !== "" ? 32 : 0)

            Text {
                visible: row.heading !== ""
                x: 4
                y: 8
                text: row.heading
                textFormat: Text.PlainText
                font.family: root.skin.font
                font.pixelSize: 14
                font.weight: Font.DemiBold
                color: root.skin.fg
            }

            Rectangle {
                id: plate

                anchors.bottom: parent.bottom
                width: parent.width - 12
                height: 48
                radius: root.skin.plateRadius
                color: root.chosen === row.index ? root.skin.chosen
                    : (mouse.containsMouse ? root.skin.plate : "transparent")

                Rectangle {
                    visible: root.chosen === row.index
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 16
                    radius: 1.5
                    color: root.skin.accent
                }

                Image {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 32
                    height: 32
                    sourceSize: Qt.size(64, 64)
                    source: String(root.services?.apps?.iconFor(row.modelData.icon || row.modelData.id) ?? "")
                    asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                    fillMode: Image.PreserveAspectFit
                }

                Text {
                    x: 56
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 64
                    text: row.modelData.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: root.skin.font
                    font.pixelSize: 14
                    color: root.skin.fg
                }

                MouseArea {
                    id: mouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.choose(row.index)
                    onDoubleClicked: {
                        root.choose(row.index);
                        root.launch(false);
                    }
                }
            }
        }
    }
}
