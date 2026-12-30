import QtQuick

// The installer as the owner of the computer sees it. This is the look only: it shows made-up values and touches nothing.
Item {
    id: root

    property string at: "language"
    readonly property var steps: [
        { id: "language", title: "Choose your language", sub: "The keyboard follows it. You can change it below." },
        { id: "network", title: "Connect to the internet", sub: "Not needed to install. Updates and drivers come later if you skip it." },
        { id: "hardware", title: "Muda knows this PC", sub: "Only what this PC has gets installed. Nothing for other computers." },
        { id: "disk", title: "Where should Muda go?", sub: "Nothing is written before you confirm it on the last page." },
        { id: "storage", title: "You have a second disk", sub: "Muda can keep big things there, so the system disk stays free." },
        { id: "protect", title: "Lock your files?", sub: "A locked disk cannot be read by anybody who takes it out of the PC." },
        { id: "you", title: "Who is using this PC?", sub: "You need the password to sign in and to change the system." },
        { id: "programs", title: "What will you do with it?", sub: "One program for each job, nothing twice. More can come later." },
        { id: "check", title: "Ready to install", sub: "Please read this once. It is the last step before the disk is changed." },
        { id: "work", title: "Installing Muda", sub: "You can leave. The PC restarts by itself when it is ready." }
    ]

    // The answers. Later this is the plan that muda-install gets.
    property bool beside: true
    property int size: 380
    property bool second: false
    property string lock: "all"
    property bool ownPassword: false
    property var choices: ["code"]
    readonly property var parts: [
        { name: "Graphics", what: "AMD Radeon 680M and NVIDIA RTX 3050", how: "Both drivers, the strong card only when needed" },
        { name: "Wi-Fi and Bluetooth", what: "MediaTek MT7922", how: "Works already" },
        { name: "Special keys", what: "M1 to M5 and the Fn row, 19 keys", how: "Volume, fans, light, microphone" },
        { name: "Keyboard light", what: "Four zones", how: "Colors and effects in Settings" },
        { name: "Fans and battery", what: "Quiet, balanced, performance", how: "Charging can stop at 80 %" }
    ]
    property var places: [
        { name: "Projects", text: "Code and work", on: 1 },
        { name: "Games", text: "And other big programs", on: 1 },
        { name: "Virtual machines", text: "Windows programs too", on: 1 },
        { name: "Backups", text: "Copies of the system disk", on: 1 },
        { name: "Extra memory", text: "16 GB, only when the RAM is full", on: 1 }
    ]
    readonly property var moved: root.second ? root.places.filter(p => p.on === 1).map(p => p.name) : []
    readonly property var diskOne: root.beside ? [{ name: "Windows", size: 620, tone: "#5b5b61" }, { name: "Muda", size: root.size, mine: true, tone: "#ffffff" }].concat(root.size < 380 ? [{ name: "Free", size: 380 - root.size, tone: "#333336" }] : []) : [{ name: "Muda", size: 1000, mine: true, tone: "#ffffff" }]

    function place(index: int, on: int): void {
        root.places = root.places.map((p, i) => i === index ? Object.assign({}, p, { on: on }) : p);
    }
    function go(by: int): void {
        const next = root.steps[root.number + by];
        if (next)
            root.at = next.id;
    }

    readonly property int number: root.steps.findIndex(s => s.id === root.at)
    readonly property var step: root.steps[root.number]

    width: 1920
    height: 1080

    Image {
        anchors.fill: parent
        source: "room.jpg"
        fillMode: Image.PreserveAspectCrop
    }
    Rectangle {
        id: box

        anchors.centerIn: parent
        width: 1280
        height: 800
        radius: 40
        color: "#1c1c1d"
        border.color: "#22ffffff"

        // The same picture as in the boot menu, on the same side
        Item {
            id: side

            anchors.right: parent.right
            anchors.rightMargin: 20
            y: 20
            width: 400
            height: parent.height - 40

            Image {
                anchors.fill: parent
                source: "side.png"
                fillMode: Image.PreserveAspectCrop
            }
            Words {
                id: word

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
                    model: root.steps.length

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
            width: side.x - 64 - 52
            height: parent.height - 64 - 48

            Column {
                id: head

                width: parent.width
                spacing: 8

                Words {
                    text: root.step.title
                    font.pixelSize: 34
                    font.weight: 600
                    font.letterSpacing: -.6
                }
                Words {
                    width: parent.width
                    text: root.step.sub
                    color: "#a5a5aa"
                    font.pixelSize: 16
                }
            }
            Loader {
                anchors.top: head.bottom
                anchors.topMargin: 30
                width: parent.width
                sourceComponent: ({ language: language, network: network, hardware: hardware, programs: programs, disk: disk, storage: storage, protect: protect, you: you, check: check, work: work })[root.at]
            }

            // What to do next
            Item {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 46
                visible: root.at !== "work"

                Words {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.number > 0
                    text: "Back"
                    font.pixelSize: 16

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -12
                        onClicked: root.go(-1)
                    }
                }
                Words {
                    anchors.right: next.left
                    anchors.rightMargin: 28
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.at === "network" || root.number === 0
                    text: root.number === 0 ? "Try Muda first" : "Skip"
                    font.pixelSize: 16
                }
                Rectangle {
                    id: next

                    anchors.right: parent.right
                    width: root.at === "check" ? 230 : 132
                    height: 46
                    radius: 10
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

                    Words {
                        anchors.centerIn: parent
                        text: root.at === "check" ? "Hold to install" : "Next"
                        color: "#141415"
                        font.pixelSize: 16
                        font.weight: Font.Medium
                    }
                    MouseArea {
                        anchors.fill: parent
                        pressAndHoldInterval: 3000
                        onClicked: if (root.at !== "check") root.go(1)
                        onPressAndHold: if (root.at === "check") root.go(1)
                    }
                }
            }
        }
    }

    Component {
        id: language

        Column {
            spacing: 10

            Choice { title: "English"; text: "United States"; chosen: true }
            Choice { title: "Español"; text: "España, Latinoamérica" }
            Choice { title: "Português"; text: "Portugal, Brasil" }
            Choice { title: "Deutsch"; text: "Deutschland, Österreich, Schweiz" }
            Words {
                topPadding: 10
                text: "Keyboard:  English (US)      Change"
                color: "#c4c4c8"
            }
        }
    }
    Component {
        id: network

        Column {
            spacing: 10

            Choice {
                title: "Home"
                text: "Secured, strong signal"
                chosen: true

                Field {
                    y: 10
                    label: "Password"
                    value: "example-only"
                    secret: true
                }
            }
            Choice { title: "Library"; text: "Open, asks you to sign in on a page" }
            Choice { title: "Phone"; text: "Secured, weak signal" }
        }
    }
    Component {
        id: hardware

        Column {
            spacing: 10

            Choice {
                title: "ASUS ROG Strix G15 (G513)"
                text: "Laptop, found in the list of devices"
                chosen: true

                Column {
                    y: 10
                    width: parent.width

                    Repeater {
                        model: root.parts

                        Item {
                            id: part

                            required property var modelData

                            width: parent.width
                            height: 54

                            Words {
                                y: 4
                                text: part.modelData.name
                            }
                            Column {
                                x: 210
                                spacing: 2

                                Words {
                                    text: part.modelData.what
                                }
                                Words {
                                    text: part.modelData.how
                                    color: "#8f8f94"
                                    font.pixelSize: 13
                                }
                            }
                        }
                    }
                }
            }
            Words {
                topPadding: 6
                width: parent.width
                text: "A computer that is not in the list works too, with the general drivers. It can be added later with one small file."
                color: "#a5a5aa"
            }
        }
    }
    Component {
        id: programs

        Column {
            id: list

            function flip(id: string): void {
                root.choices = root.choices.includes(id) ? root.choices.filter(c => c !== id) : [...root.choices, id];
            }

            spacing: 10

            Choice {
                title: "Always there"
                text: "LibreWolf (protected browser), Files, Terminal, Photos, Video, Calculator, Kate and Zed"
            }
            Repeater {
                model: [
                    { id: "code", name: "Programming", text: "Java 21 (Adoptium), Rust, Python, Node, Git tools" },
                    { id: "games", name: "Games", text: "Steam, more speed while a game runs" },
                    { id: "office", name: "Office", text: "LibreOffice: texts, tables and slides" },
                    { id: "studio", name: "Pictures and video", text: "GIMP, Kdenlive and OBS Studio" }
                ]

                Choice {
                    required property var modelData

                    title: modelData.name
                    text: modelData.text
                    chosen: root.choices.includes(modelData.id)
                    onPicked: list.flip(modelData.id)
                }
            }
        }
    }
    Component {
        id: disk

        Column {
            spacing: 12

            Choice {
                title: "Beside Windows"
                text: "Windows and all your files stay. You choose at every start."
                chosen: root.beside
                onPicked: root.beside = true

                Column {
                    width: parent.width

                    DiskBar {
                        parts: root.beside ? root.diskOne : [{ name: "Windows", size: 620, tone: "#5b5b61" }, { name: "Free", size: 380, tone: "#333336" }]
                    }
                    Item {
                        width: 1
                        height: 10
                    }
                    Slide {
                        visible: root.beside
                        from: 60
                        to: 380
                        value: root.size
                        onMoved: v => root.size = v
                    }
                }
            }
            Choice {
                title: "Use the whole disk"
                text: "Erases Windows and 412 GB of files."
                chosen: !root.beside
                onPicked: root.beside = false

                DiskBar {
                    parts: [{ name: "Muda", size: 1000, mine: true, tone: "#ffffff" }]
                }
            }
            Words {
                topPadding: 4
                text: "Disk 1:  Samsung 980, 1 TB      Choose another disk"
                color: "#c4c4c8"
            }
        }
    }
    Component {
        id: storage

        Column {
            spacing: 12

            Choice {
                title: "Leave it as it is"
                text: "Disk 2, Crucial P3, 2 TB. Nothing on it is touched."
                chosen: !root.second
                onPicked: {
                    root.second = false;
                    if (root.lock === "second")
                        root.lock = "all";
                }
            }
            Choice {
                title: "Use it for Muda"
                text: "Erases Disk 2. The places share its space, so none can be too small."
                chosen: root.second
                onPicked: root.second = true

                Column {
                    y: 8
                    width: parent.width
                    visible: root.second

                    Repeater {
                        model: root.places

                        Item {
                            id: line

                            required property int index
                            required property var modelData

                            width: parent.width
                            height: 46

                            Words {
                                id: name

                                anchors.verticalCenter: parent.verticalCenter
                                text: line.modelData.name
                            }
                            Words {
                                anchors.left: name.right
                                anchors.leftMargin: 12
                                anchors.baseline: name.baseline
                                text: line.modelData.text
                                color: "#8f8f94"
                                font.pixelSize: 13
                            }
                            Pick {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                options: ["Disk 1", "Disk 2"]
                                at: line.modelData.on
                                onPicked: i => root.place(line.index, i)
                            }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: protect

        Column {
            spacing: 12

            Choice {
                title: root.second ? "Lock both disks" : "Lock the system"
                text: "You type a password when the PC starts. " + (root.second ? "Disk 2 then opens by itself." : "Windows stays as it is.")
                chosen: root.lock === "all"
                onPicked: root.lock = "all"
            }
            Choice {
                visible: root.second
                title: "Lock only Disk 2"
                text: "The PC starts without asking. Your projects open with the password."
                chosen: root.lock === "second"
                onPicked: root.lock = "second"
            }
            Choice {
                title: "Do not lock"
                text: "Starts without asking. Anybody with the disk can read your files."
                chosen: root.lock === "none"
                onPicked: root.lock = "none"
            }
            Item {
                visible: root.lock !== "none"
                width: parent.width
                height: 60

                Words {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Password for the disk"
                }
                Pick {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    options: ["Same as sign-in", "Its own"]
                    at: root.ownPassword ? 1 : 0
                    onPicked: i => root.ownPassword = i === 1
                }
            }
            Words {
                visible: root.lock !== "none"
                width: parent.width
                text: "You also get a recovery key. Without the password and the key, nobody can open the disk, not even you."
                color: "#a5a5aa"
            }
        }
    }
    Component {
        id: you

        Column {
            spacing: 20

            Field { label: "Your name"; value: "Alex" }
            Field { label: "Password"; value: "example-only"; secret: true }
            Field { label: "Password again"; value: "example-only"; secret: true }
            Field { visible: root.lock !== "none" && root.ownPassword; label: "Password for the disk"; value: "another-example"; secret: true }
        }
    }
    Component {
        id: check

        Column {
            spacing: 12

            Choice {
                title: "Will be erased"
                text: [root.beside ? "" : "Disk 1 with Windows and 412 GB of files", root.second ? "Disk 2, Crucial P3, 2 TB, with everything on it" : ""].filter(t => t).join("\n") || "Nothing"
                chosen: !root.beside || root.second
                mark: "!"
            }
            Choice {
                visible: root.beside || !root.second
                title: "Stays as it is"
                text: [root.beside ? "Windows and all your files on it" : "", root.second ? "" : "Disk 2, Crucial P3, 2 TB"].filter(t => t).join("\n")
            }
            Choice {
                title: "Muda"
                text: `${root.beside ? root.size : 1000} GB on Disk 1` + (root.moved.length ? `.  On Disk 2: ${root.moved.join(", ").toLowerCase()}` : "")

                DiskBar {
                    parts: root.diskOne
                }
            }
            Choice {
                title: "Lock"
                text: ({ all: root.second ? "Both disks, with a password at the start" : "The system, with a password at the start", second: "Only Disk 2", none: "None. The files can be read by anybody with the disk" })[root.lock]
            }
        }
    }
    Component {
        id: work

        Column {
            topPadding: 26
            spacing: 18

            Words {
                text: "64 %"
                font.pixelSize: 84
                font.weight: 600
                font.letterSpacing: -2
            }
            Rectangle {
                width: parent.width
                height: 8
                radius: 4
                color: "#26ffffff"

                Rectangle {
                    width: parent.width * .64
                    height: 8
                    radius: 4
                    gradient: Gradient {
                        orientation: Gradient.Horizontal

                        GradientStop {
                            position: 0
                            color: "#8f8f95"
                        }
                        GradientStop {
                            position: 1
                            color: "#ffffff"
                        }
                    }
                }
            }
            Words { text: "Copying the system.  About 3 minutes left" }
            Column {
                topPadding: 26
                spacing: 13

                Repeater {
                    model: ["✓   USB checked", "✓   Disk prepared, Windows untouched", "•   Copying the system", "    Drivers for this PC", "    Your account", "    Start menu"]

                    Words {
                        required property string modelData

                        text: modelData
                        color: modelData[0] === " " ? "#6e6e73" : modelData[0] === "•" ? "#ffffff" : "#b9b9bc"
                        font.pixelSize: 16
                    }
                }
            }
        }
    }
}
