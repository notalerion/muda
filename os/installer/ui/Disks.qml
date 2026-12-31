import QtQuick
import "steps.js" as Steps

// Every disk with its parts, for who wants to say it all. Nothing is written here: each button adds a step to the list
Item {
    id: root

    required property var app
    // The steps are to be seen at the side; else they come below the disks
    property bool aside: true
    // Of the chosen part or free space: serial of the disk and where it starts
    property string disk
    property real start: -1
    // The button that asks something now: new, format, resize, name, use, table or ""
    property string doing
    property string fs: "btrfs"
    property real size
    property string hint

    readonly property var on: root.app.now.find(d => d.serial === root.disk) ?? null
    readonly property var part: root.on?.partitions.find(p => p.start === root.start) ?? null
    readonly property var hole: root.on && !root.part ? root.on.gaps.find(g => g.start === root.start) ?? null : null
    // What "muda-install room" says of the chosen part; null while it looks
    property var room: null
    readonly property var limits: root.doing === "new" ? [64 * Steps.MIB, root.hole?.size ?? 0] : root.doing === "resize" && root.room ? [root.room.why ? root.part.size : root.room.min, root.room.max] : [0, 0]

    // At first the biggest free space, else the first part
    Component.onCompleted: {
        const all = root.app.now.reduce((list, d) => list.concat(root.rows(d).map(p => ({ disk: d.serial, start: p.start, size: p.free ? p.size : 0 }))), []);
        const best = all.reduce((a, b) => b.size > a.size ? b : a, all[0] ?? null);
        if (best && root.app.usable.length < 2)
            root.choose(best.disk, best.start);
    }

    function rows(disk: var): var {
        return [...disk.partitions, ...disk.gaps.map(g => Object.assign({ free: true }, g))].sort((a, b) => a.start - b.start);
    }
    function choose(serial: string, start: real): void {
        root.disk = serial;
        root.start = start;
        root.doing = "";
        root.hint = "";
    }
    function add(step: var): void {
        root.app.add(Object.assign({ disk: root.disk }, root.part ? { part: root.part.part } : {}, step), why => {
            if (!why)
                root.doing = "";
            root.hint = T.tr(why);
            root.hold();
        });
    }
    // The button that was used may be gone: the keyboard goes to the first one that is there
    function hold(): void {
        const keys = T.keys;
        Qt.callLater(() => {
            if (root.doing === "")
                own.children[0]?.forceActiveFocus();
            T.keys = keys;
        });
    }
    // Why a button cannot be used now, or ""
    function why(what: string): string {
        if (!root.on)
            return "Choose a part or a free space first";
        if (root.app.asking)
            return "One moment";
        if (root.on.why)
            return root.on.why;
        if (what === "table")
            return "";
        if (!root.on.gpt)
            return "Its partition table is of an old kind or damaged. “Whole disk” makes a new one";
        if (what === "new")
            return "";
        if (what === "usual")
            return root.app.now.some(d => d.partitions.some(p => p.use === "/")) ? "Muda has its place already. Undo it first" : root.hole.size < 60e9 ? "Muda needs at least 60 GB" : "";
        if (!root.part)
            return "";
        if (what === "resize")
            return root.part.fresh ? "It is new: delete it and make it as big as you like" : root.part.cannot.resize;
        if (what === "lock")
            return !root.part.fresh ? "Only a new or formatted part can be locked" : root.part.lock ? "" : ["/efi", "/boot"].includes(root.part.use) ? "EFI and /boot stay open: the PC starts from them" : ["btrfs", "ext4", "swap"].includes(root.part.fs) ? "" : "Only btrfs, ext4 and swap can be locked";
        if (root.part.cannot?.[what])
            return root.part.cannot[what];
        if (what === "use" && !root.part.fresh && root.part.windows)
            return "Windows is on it. Make it smaller, or format it";
        return "";
    }
    function press(what: string): void {
        root.hint = "";
        if (what === "usual") {
            root.add({ do: what, start: root.start, });
            return;
        }
        if (what === "delete" || what === "lock") {
            root.add({ do: what });
            return;
        }
        root.doing = what;
        if (what === "resize") {
            const start = root.start;
            root.room = null;
            root.app.measure(root.on, root.part, told => {
                if (root.doing === "resize" && root.start === start)
                    root.room = told;
            });
        }
        root.size = what === "new" ? root.limits[1] : root.part?.size ?? 0;
        if (what === "name")
            title.value = root.part.label;
        Qt.callLater(root.ready);
    }
    function ready(): void {
        const first = root.doing === "name" ? title.input : root.doing === "new" ? amount.input : cancel;
        first.forceActiveFocus();
    }
    // Why the answer cannot be taken
    readonly property string wrong: root.doing === "resize" && !root.room ? T.tr("Looking how small it can get. This takes up to a minute") : root.doing === "new" || root.doing === "resize" ? (root.size < root.limits[0] ? T.tr("At least %1", root.app.human(root.limits[0])) : root.size > root.limits[1] ? T.tr("At most %1", root.app.human(root.limits[1])) : root.doing === "resize" && root.size === root.part?.size ? T.tr("Move the slider or type a size") : "") : ""

    function take(): void {
        if (root.wrong)
            return;
        const size = Math.min(Steps.whole(root.limits[1]), Math.max(Math.ceil(root.limits[0] / Steps.MIB), Math.round(root.size / Steps.MIB)) * Steps.MIB), what = root.doing;
        if (what === "new") {
            root.add({ do: "new", start: root.start, size: size, fs: root.fs });
        } else if (what === "resize")
            root.add({ do: what, size: size });
        else if (what === "format")
            root.add({ do: what, fs: root.fs });
        else if (what === "name")
            root.add({ do: what, name: title.value.trim() });
        else if (what === "table")
            root.add({ do: what }), root.start = Steps.MIB;
    }
    function use(id: string): void {
        const fits = Steps.fits[id] ?? (id ? ["btrfs", "ext4"] : null);
        if (fits && !fits.map(f => f === "fat32" ? "vfat" : f).includes(root.part.fs))
            root.hint = T.tr("%1 needs %2. Format it first", T.tr(Steps.uses[id]), fits.map(f => Steps.kinds[f]).join(T.tr(" or ")));
        else if (["/", "/boot"].includes(id) && !root.part.fresh)
            root.hint = T.tr("What is in it now would mix with Muda. Format it first");
        else if (["/efi", "/boot"].includes(id) && root.part.lock)
            root.hint = T.tr("EFI and /boot stay open: the PC starts from them");
        else
            root.add({ do: "use", use: id });
    }

    Keys.onEscapePressed: event => {
        event.accepted = root.doing !== "";
        if (event.accepted) {
            root.doing = root.hint = "";
            root.hold();
        }
    }

    Flickable {
        id: list

        width: parent.width
        height: parent.height - tools.height - 14
        contentHeight: disks.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: disks

            width: parent.width
            spacing: 18

            Repeater {
                model: root.app.now

                Column {
                    id: one

                    required property var modelData
                    readonly property var parts: root.rows(modelData)
                    readonly property int chosen: root.disk === modelData.serial ? parts.findIndex(p => p.start === root.start) : -1

                    width: parent.width
                    spacing: 2

                    Words {
                        text: root.app.called(one.modelData) + (one.modelData.why ? "   " + T.tr(one.modelData.why) : "")
                        font.weight: Font.Medium
                    }
                    DiskBar {
                        named: false
                        bottomPadding: 6
                        at: one.chosen
                        parts: one.parts.map(p => ({ name: "", size: p.size, tone: p.free ? "#333336" : "#5b5b61", mine: Boolean(p.use) }))
                        onPicked: i => root.choose(one.modelData.serial, one.parts[i].start)
                    }
                    Repeater {
                        model: one.parts

                        Rectangle {
                            id: row

                            required property int index
                            required property var modelData
                            readonly property bool chosen: index === one.chosen

                            function pick(event: var): void {
                                event.accepted = !row.chosen;
                                root.choose(one.modelData.serial, row.modelData.start);
                            }

                            width: parent.width
                            height: 32
                            radius: 8
                            color: chosen ? "#1fffffff" : area.containsMouse ? "#12ffffff" : "transparent"
                            border.color: chosen ? "#d9ffffff" : "transparent"
                            activeFocusOnTab: true
                            Keys.onSpacePressed: e => row.pick(e)
                            Keys.onReturnPressed: e => row.pick(e)
                            Keys.onEnterPressed: e => row.pick(e)
                            onActiveFocusChanged: {
                                if (!activeFocus)
                                    return;
                                const y = row.mapToItem(disks, 0, 0).y;
                                list.contentY = Math.max(0, Math.min(Math.max(list.contentY, y + 36 - list.height), y - 70));
                            }

                            Ring {
                                anchors.margins: 2
                            }
                            MouseArea {
                                id: area

                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.choose(one.modelData.serial, row.modelData.start)
                            }
                            Row {
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter

                                Repeater {
                                    // Name and what is on it, size, free, kind, use
                                    model: row.modelData.free ? [T.tr("Free space"), "", root.app.human(row.modelData.size), "", "", ""] : [row.modelData.label || T.tr(row.modelData.what), row.modelData.label ? T.tr(row.modelData.what) : "", root.app.human(row.modelData.size), row.modelData.used === null || row.modelData.used === undefined ? "" : T.tr("%1 free", root.app.human(row.modelData.size - row.modelData.used)), Steps.names[row.modelData.fs] ?? "", row.modelData.use ? T.tr(Steps.uses[row.modelData.use]) + (row.modelData.lock ? ", " + T.tr("locked") : "") : ""]

                                    Words {
                                        required property int index
                                        required property string modelData

                                        width: [150, 150, 80, 120, 70, 138][index]
                                        text: modelData
                                        elide: Text.ElideRight
                                        wrapMode: Text.NoWrap
                                        color: index === 0 && !row.modelData.free || index === 5 ? "#f4f4f5" : "#a5a5aa"
                                        font.pixelSize: 14
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Words {
                visible: !root.aside && root.app.past.length > 0
                text: T.tr("What will happen")
                font.weight: Font.Medium
            }
            Todo {
                visible: !root.aside && root.app.past.length > 0
                says: root.app.says
            }
            Undo {
                app: root.app
                visible: !root.aside && root.app.past.length > 0
            }
        }
    }
    // More below
    Rectangle {
        anchors.right: list.right
        anchors.rightMargin: -14
        y: list.visibleArea.yPosition * list.height
        width: 4
        height: list.visibleArea.heightRatio * list.height
        visible: list.contentHeight > list.height
        radius: 2
        color: "#59ffffff"
    }

    Column {
        id: tools

        anchors.bottom: parent.bottom
        width: parent.width
        spacing: 8

        // One question at a time, in the place of the buttons
        Column {
            visible: root.doing !== ""
            width: parent.width
            spacing: 10

            Words {
                width: parent.width
                text: root.doing === "table" ? T.tr("%1 gets a new table. Everything on it is lost.", root.app.called(root.on)) + " " + root.app.content(root.on)
                    : root.doing === "format" ? T.tr("Everything in this part is lost. Format it with:")
                    : root.doing === "use" ? T.tr("What is this part used for?")
                    : root.doing === "resize" ? (root.room ? (root.room.why ? T.tr(root.room.why) + ". " : "") + T.tr("What is in it stays. From %1 to %2:", root.app.human(root.limits[0]), root.app.human(root.limits[1])) + " " : "") + T.tr(Steps.danger(root.part)) + "." : ""
                visible: text !== ""
                font.pixelSize: 14
            }
            Row {
                visible: root.doing === "new" || root.doing === "resize" && !!root.room
                width: parent.width
                spacing: 18

                Field {
                    id: amount

                    width: 130
                    label: T.tr("Size in GB")
                    value: input.activeFocus ? value : String(Number((root.size / 1e9).toFixed(1)))
                    onTyped: t => root.size = Math.round(Number(t.replace(",", ".")) * 1e9) || 0
                }
                Slide {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 10
                    width: parent.width - 148
                    visible: root.limits[1] > root.limits[0]
                    from: root.limits[0]
                    to: root.limits[1]
                    step: to > 20e9 ? 1e9 : 1e8
                    value: Math.max(from, Math.min(to, root.size))
                    onMoved: v => {
                        root.size = v;
                        amount.value = String(Number((v / 1e9).toFixed(1)));
                    }
                }
            }
            Field {
                id: title

                visible: root.doing === "name"
                width: 357
                label: T.tr("Name")
            }
            Pick {
                visible: root.doing === "new" || root.doing === "format"
                options: Object.values(Steps.kinds)
                at: Object.keys(Steps.kinds).indexOf(root.fs)
                onPicked: i => root.fs = Object.keys(Steps.kinds)[i]
            }
            Flow {
                visible: root.doing === "use"
                width: parent.width
                spacing: 8

                Repeater {
                    model: Object.keys(Steps.uses)

                    Small {
                        required property string modelData

                        text: T.tr(Steps.uses[modelData])
                        onClicked: root.use(modelData)
                    }
                }
            }
            Row {
                spacing: 8

                Small {
                    id: cancel

                    text: T.tr("Cancel")
                    onClicked: {
                        root.doing = root.hint = "";
                        root.hold();
                    }
                }
                Small {
                    visible: root.doing !== "use"
                    text: T.tr("Add to the list")
                    why: root.wrong
                    onClicked: root.take()
                }
                Words {
                    height: 32
                    verticalAlignment: Text.AlignVCenter
                    text: root.wrong || root.hint
                    color: "#c4c4c8"
                    font.pixelSize: 14
                }
            }
        }
        // Left what counts for the chosen part or free space, right what counts for its disk
        Item {
            id: buttons

            property string reason
            readonly property bool one: own.width + 24 + whole.width <= width

            visible: root.doing === ""
            width: parent.width
            height: one ? 34 : 76

            component Group: Row {
                id: group

                property var names: []

                spacing: 6

                Repeater {
                    model: group.names

                    Small {
                        required property var modelData
                        readonly property string id: modelData[0]

                        text: T.tr(id === "lock" && root.part?.lock ? "Unlock" : modelData[1])
                        strong: id === "usual"
                        why: ["refresh", "gparted"].includes(id) ? "" : root.why(id)
                        onAskedChanged: buttons.reason = asked ? why : ""
                        onWhyChanged: if (asked) buttons.reason = why
                        onClicked: id === "refresh" ? root.app.refresh() : id === "gparted" ? root.app.gparted() : root.press(id)
                    }
                }
            }

            Group {
                id: own

                names: root.hole ? [["usual", "Put Muda here"], ["new", "New"]] : root.part ? [["delete", "Delete"], ["format", "Format"], ["resize", "Resize"], ["name", "Name"], ["use", "Use for…"], ["lock", "Lock"]] : []
            }
            Group {
                id: whole

                x: buttons.one ? parent.width - width : 0
                y: buttons.one ? 0 : 42
                names: [["table", "Whole disk"], ["refresh", "Refresh"], ["gparted", "GParted"]]
            }
        }
        Words {
            visible: root.doing === ""
            width: parent.width
            height: 18
            text: root.hint || T.tr(buttons.reason)
            color: "#a5a5aa"
            font.pixelSize: 14
        }
    }
}
