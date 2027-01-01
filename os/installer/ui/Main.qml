import QtQuick

// The installer as the owner of the computer sees it. It knows and changes nothing by itself: os/installer/Live.qml gives it
// what muda-install, NetworkManager and the PC say, os/test/ui-shots.qml made-up values.
Answers {
    id: root

    // The button had no focus while it waited
    onVerdictChanged: if (root.verdict && root.at === "check") Qt.callLater(root.begin)
    onLeave: root.Window.window?.close()

    // Enter goes on, or to the next field while something is missing
    function enter(): void {
        if (!root.wrong && root.at !== "check" && root.at !== "work")
            root.forward();
        else if (root.wrong)
            root.move(true);
    }
    function move(on: bool): void {
        (root.Window.activeFocusItem ?? root).nextItemInFocusChain(on)?.forceActiveFocus();
    }
    function showEnd(): void {
        scroll.contentY = Math.max(0, scroll.contentHeight - scroll.height);
    }

    readonly property bool mayGoBack: (root.number > 0 || root.choosing !== "") && !["work", "ready", "fault"].includes(root.at)

    property bool starting: true
    property Item before: null
    // The chosen answer or the first field of a page has the keyboard
    function begin(): void {
        const stops = [];
        const look = item => {
            if (!item.visible)
                return;
            if (item.activeFocusOnTab)
                stops.push(item);
            for (const child of item.children)
                look(child);
        };
        root.starting = true;
        if (content.item && !["key", "fault", "hardware"].includes(root.at))
            look(content.item);
        (stops.find(s => s.chosen) ?? stops[0] ?? (root.wrong ? root : next)).forceActiveFocus();
        Qt.callLater(() => root.starting = false);
    }

    // How long the last button is held, 0 to 1
    property real held: 0
    property bool holding
    property bool tooShort
    onHoldingChanged: if (root.holding) root.tooShort = false; else if (root.at === "check" && root.held < 1) root.tooShort = true

    NumberAnimation {
        target: root
        property: "held"
        running: root.holding
        from: 0
        to: 1
        duration: 3000
        onFinished: {
            root.install();
            root.go(1);
            root.holding = false;
        }
        onStopped: if (root.at === "check") root.held = 0
    }

    focus: true
    onAtChanged: {
        root.holding = root.tooShort = false;
        root.held = 0;
        if (root.at === "check") {
            root.verdict = null;
            root.verify();
        }
        Qt.callLater(root.begin);
    }
    onChoosingChanged: Qt.callLater(root.begin)
    Component.onCompleted: Qt.callLater(root.begin)
    Window.onActiveFocusItemChanged: {
        // Not when the window itself comes to the front
        if (!root.starting && root.before)
            T.keys = !hand.active;
        root.before = root.Window.activeFocusItem;
        // What has the keyboard is in sight
        const item = root.Window.activeFocusItem;
        for (let up = item; up; up = up.parent) {
            if (up !== content)
                continue;
            const top = item.mapToItem(content, 0, 0).y;
            scroll.contentY = Math.max(0, Math.min(Math.max(scroll.contentY, top + item.height + 20 - scroll.height), top - 30));
        }
    }
    Keys.onReturnPressed: e => e.isAutoRepeat || root.enter()
    Keys.onEnterPressed: e => e.isAutoRepeat || root.enter()
    Keys.onEscapePressed: root.back()
    Keys.onUpPressed: root.move(false)
    Keys.onDownPressed: root.move(true)

    Shortcut {
        sequences: ["Shift+F10", "Ctrl+Alt+T"]
        onActivated: root.terminal(root.at === "work")
    }
    WayBack {
        can: root.mayGoBack
        onBack: root.back()
    }

    width: 1920
    height: 1080

    // Above everything, so that it sees each press; it takes none away
    Item {
        anchors.fill: parent
        z: 1

        PointHandler {
            id: hand

            onActiveChanged: if (active) T.keys = false
        }
    }

    Image {
        anchors.fill: parent
        source: "room.jpg"
        fillMode: Image.PreserveAspectCrop
    }
    Rectangle {
        id: box

        // A narrow screen has no picture at the side; what is still too big gets smaller as a whole
        anchors.centerIn: parent
        width: side.visible ? 1280 : 872
        height: Math.max(720, Math.min(800, root.height - 32))
        scale: Math.min(1, (root.width - 32) / width, (root.height - 32) / height)
        radius: 40
        color: "#1c1c1d"
        border.color: "#22ffffff"

        // The same picture as in the boot menu, on the same side
        Item {
            id: side

            visible: root.width >= 1200
            anchors.right: parent.right
            anchors.rightMargin: 20
            y: 20
            width: 400
            height: parent.height - 40

            Image {
                anchors.fill: parent
                // Its round corners are in the picture: not cropped
                source: "side.png"
            }
            // On the page of the disks the steps lie over it
            Rectangle {
                visible: root.at === "disks"
                anchors.fill: parent
                radius: 24
                color: "#e6161617"

                Words {
                    id: heading

                    x: 24
                    y: 26
                    text: T.tr("What will happen")
                    font.pixelSize: 20
                    font.weight: Font.Medium
                }
                Flickable {
                    x: 24
                    width: parent.width - 48
                    anchors.top: heading.bottom
                    anchors.topMargin: 18
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 112
                    contentHeight: steps.height
                    contentY: Math.max(0, contentHeight - height)
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Todo {
                        id: steps

                        says: root.says.length ? root.says : [{ none: true, text: ["Nothing yet. Choose a part at the left and then a button."] }]
                    }
                }
            }
            Undo {
                app: root
                visible: root.at === "disks" && root.past.length > 0
                x: 24
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 62
            }
            Words {
                id: word

                visible: root.at !== "disks"

                anchors.horizontalCenter: parent.horizontalCenter
                y: 292
                text: "muda"
                font.pixelSize: 84
                font.weight: 640
                font.letterSpacing: -2
                style: Text.Raised
                styleColor: "#55000000"
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 34
                spacing: 6

                Repeater {
                    model: root.steps.length - 2

                    Rectangle {
                        required property int index

                        width: index === root.number ? 34 : 12
                        height: 4
                        radius: 2
                        color: index <= root.number ? "#ffffff" : "#59ffffff"
                    }
                }
            }
        }

        Item {
            id: page

            x: 64
            y: 64
            width: 744
            height: parent.height - 64 - 48

            Column {
                id: head

                width: parent.width
                spacing: 8

                Words {
                    text: T.tr(root.step.title)
                    font.pixelSize: 34
                    font.weight: 600
                    font.letterSpacing: -.6
                }
                Words {
                    width: parent.width
                    text: T.tr(root.step.sub)
                    color: "#a5a5aa"
                    font.pixelSize: 16
                }
            }
            Flickable {
                id: scroll

                anchors.top: head.bottom
                anchors.topMargin: 30
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 62
                width: parent.width
                contentHeight: content.height
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds
                clip: interactive

                Loader {
                    id: content

                    width: parent.width
                    onLoaded: scroll.contentY = 0
                    sourceComponent: ({ language: language, network: network, hardware: hardware, programs: programs, disk: disk, disks: parts, storage: storage, protect: protect, you: you, key: key, check: check, work: work, ready: ready, fault: fault })[root.at]
                }
            }
            // More below
            Rectangle {
                anchors.right: scroll.right
                anchors.rightMargin: -14
                y: scroll.y + scroll.visibleArea.yPosition * scroll.height
                width: 4
                height: scroll.visibleArea.heightRatio * scroll.height
                visible: scroll.interactive
                radius: 2
                color: "#59ffffff"
            }

            // What to do next
            Item {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 46
                visible: root.at !== "work"

                Link {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.mayGoBack
                    text: T.tr("Back")
                    font.pixelSize: 16
                    onClicked: root.back()
                }
                Link {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.at === "language" && !root.choosing
                    text: T.tr("Test this computer")
                    font.pixelSize: 16
                    onClicked: root.testComputer()
                }
                Link {
                    id: aside

                    anchors.right: next.left
                    anchors.rightMargin: 28
                    anchors.verticalCenter: parent.verticalCenter
                    visible: ["language", "network", "fault"].includes(root.at) && !root.choosing
                    text: T.tr(root.at === "language" ? "Try Muda first" : root.at === "fault" ? "Restart" : "Skip")
                    font.pixelSize: 16
                    onClicked: if (root.at === "fault") root.restart(); else if (root.at === "network") root.go(1); else root.leave()
                }
                Words {
                    anchors.right: aside.visible ? aside.left : next.left
                    anchors.rightMargin: 28
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !!root.wrong && !root.wrong.field || root.tooShort
                    text: root.tooShort ? T.tr("Keep it pressed for 3 seconds") : root.wrong?.text ?? ""
                    color: "#c4c4c8"
                    font.pixelSize: 14
                }
                Rectangle {
                    id: next

                    anchors.right: parent.right
                    width: Math.max(root.at === "check" ? 230 : 132, says.implicitWidth + 48)
                    height: 46
                    radius: 10
                    opacity: root.wrong ? .35 : 1
                    gradient: Gradient {
                        orientation: Gradient.Horizontal

                        GradientStop {
                            position: 0
                            color: "#ffffff"
                        }
                        GradientStop {
                            position: 1
                            color: "#c9c9ce"
                        }
                    }

                    // Fills while it is held
                    Rectangle {
                        visible: root.holding
                        width: Math.max(20, parent.width * root.held)
                        height: parent.height
                        radius: 10
                        color: "#8f8f95"
                    }
                    Words {
                        id: says

                        anchors.centerIn: parent
                        text: T.tr(({ check: "Hold to install", ready: "Restart", fault: "Try again" })[root.at] ?? "Next")
                        color: "#141415"
                        font.pixelSize: 16
                        font.weight: Font.Medium
                    }
                    activeFocusOnTab: !root.wrong
                    Keys.onPressed: e => {
                        if (e.isAutoRepeat || ![Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(e.key))
                            return;
                        e.accepted = true;
                        if (root.at === "check")
                            root.holding = true;
                        else
                            root.enter();
                    }
                    Keys.onReleased: e => {
                        if (!e.isAutoRepeat)
                            root.holding = false;
                    }
                    onActiveFocusChanged: if (!activeFocus) root.holding = false

                    Ring {
                        border.color: "#141415"
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !root.wrong
                        onPressed: root.holding = root.at === "check"
                        onReleased: root.holding = false
                        onCanceled: root.holding = false
                        onClicked: if (root.at !== "check" && root.at !== "work") root.forward()
                    }
                }
            }
        }
        // Last for the Tab key
        Link {
            x: 64
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            text: T.tr("Terminal") + (root.at === "work" ? "   " + T.tr("The disks are in use: only look") : "")
            color: "#8f8f94"
            font.pixelSize: 13
            onClicked: root.terminal(root.at === "work")
        }
    }

    Component {
        id: language

        LanguagePage { app: root }
    }
    Component {
        id: network

        NetworkPage { app: root }
    }
    Component {
        id: hardware

        HardwarePage { app: root }
    }
    Component {
        id: programs

        ProgramsPage { app: root }
    }
    Component {
        id: disk

        WholeDiskPage { app: root }
    }
    Component {
        id: parts

        Disks {
            app: root
            width: parent?.width ?? 0
            height: scroll.height
            aside: side.visible
        }
    }
    Component {
        id: storage

        StoragePage { app: root }
    }
    Component {
        id: protect

        ProtectPage { app: root }
    }
    Component {
        id: you

        YouPage { app: root }
    }
    Component {
        id: key

        KeyPage { app: root }
    }
    Component {
        id: check

        ReviewPage { app: root }
    }
    Component {
        id: work

        WorkPage { app: root }
    }
    Component {
        id: ready

        ReadyPage { app: root }
    }
    Component {
        id: fault

        FaultPage { app: root }
    }
}
