// SPDX-License-Identifier: GPL-3.0-or-later
// Sizes, dates and kinds of files in the words of Windows
import QtQuick

QtObject {
    id: root

    function tr(text: string): string {
        return text;
    }

    function number(n: real): string {
        return Number(n).toLocaleString(Qt.locale(), "f", 0);
    }

    // Windows shows three digits and cuts the rest off: 1.23 MB, 12.3 MB, 123 MB
    function size(n: real): string {
        if (n < 1024)
            return root.tr("%1 bytes").arg(root.number(n));
        let unit = -1;
        while (n >= 1000 && unit < 4) {
            n /= 1024;
            unit++;
        }
        const digits = n >= 100 ? 0 : n >= 10 ? 1 : 2;
        const cut = Math.floor(n * Math.pow(10, digits)) / Math.pow(10, digits);
        return `${cut.toLocaleString(Qt.locale(), "f", digits)} ${["KB", "MB", "GB", "TB", "PB"][unit]}`;
    }

    function wholeSize(n: real): string {
        return n < 1024 ? root.size(n) : root.tr("%1 (%2 bytes)").arg(root.size(n)).arg(root.number(n));
    }

    function amount(files: int, folders: int): string {
        return root.tr("%1 Files, %2 Folders").arg(root.number(files)).arg(root.number(folders));
    }

    function longDate(seconds: real): string {
        if (!seconds)
            return "";
        const d = new Date(seconds * 1000);
        const clock = Qt.locale().timeFormat(Locale.LongFormat).replace(/\s*\(?t+\)?/, "");
        return `${d.toLocaleDateString(Qt.locale(), Locale.LongFormat)}, ${d.toLocaleTimeString(Qt.locale(), clock)}`;
    }

    function shortDate(seconds: real): string {
        if (!seconds)
            return "";
        const d = new Date(seconds * 1000);
        return `${d.toLocaleDateString(Qt.locale(), Locale.ShortFormat)} ${d.toLocaleTimeString(Qt.locale(), Locale.ShortFormat)}`;
    }

    function clock(seconds: real): string {
        return [Math.floor(seconds / 3600), Math.floor(seconds / 60) % 60, Math.floor(seconds) % 60].map(n => String(n).padStart(2, "0")).join(":");
    }

    readonly property var kinds: ({ txt: root.tr("Text Document"), zip: root.tr("Compressed (zipped) Folder"), desktop: root.tr("Shortcut"), exe: root.tr("Application"), lnk: root.tr("Shortcut"), sh: root.tr("Shell Script"), ini: root.tr("Configuration settings"), rtf: root.tr("Rich Text Document") })

    function kind(item: var): string {
        if (item.link)
            return root.tr("Shortcut");
        if (item.kind === "folder")
            return root.tr("File folder");
        if (item.kind === "drive")
            return root.tr("Local Disk");
        return root.kinds[item.ext] ?? (item.ext ? root.tr("%1 File").arg(item.ext.toUpperCase()) : root.tr("File"));
    }

    function kindOfAll(items: var): string {
        if (items.length === 1)
            return root.kind(items[0]) + (items[0].ext && items[0].kind === "file" && !items[0].link ? ` (.${items[0].ext})` : "");
        const first = root.kind(items[0]);
        return items.every(i => root.kind(i) === first) ? root.tr("All of type %1").arg(first) : root.tr("Multiple Types");
    }

    function placeOfAll(items: var): string {
        const first = items[0].folder;
        if (items.length === 1)
            return first;
        return items.every(i => i.folder === first) ? root.tr("All in %1").arg(first) : root.tr("Various folders");
    }

    function details(f: var): var {
        const m = f.media ?? {}, t = m.tags ?? {};
        const [image, video, sound] = ["image/", "video/", "audio/"].map(k => f.mime.startsWith(k));
        const pixels = n => n ? root.tr("%1 pixels").arg(n) : "";
        const rate = m.bits ? `${Math.round(m.bits / 1000)}kbps` : "";
        const channels = { 1: root.tr("1 (mono)"), 2: root.tr("2 (stereo)") };
        const groups = [
            [root.tr("Description"), [root.tr("Title"), t.title], [root.tr("Subject"), t.subject], [root.tr("Comments"), t.comment]],
            image && [root.tr("Image"), [root.tr("Dimensions"), m.width ? `${m.width} x ${m.height}` : ""], [root.tr("Width"), pixels(m.width)], [root.tr("Height"), pixels(m.height)]],
            video && m.width && [root.tr("Video"), [root.tr("Length"), root.clock(m.seconds)], [root.tr("Frame width"), m.width], [root.tr("Frame height"), m.height], [root.tr("Frame rate"), m.frames ? root.tr("%1 frames/second").arg(m.frames) : ""], [root.tr("Total bitrate"), rate]],
            [root.tr("Media"), [root.tr("Contributing artists"), t.artist], [root.tr("Album artist"), t.album_artist], [root.tr("Album"), t.album], [root.tr("Year"), t.date], ["#", t.track], [root.tr("Genre"), t.genre], [root.tr("Length"), sound && m.seconds ? root.clock(m.seconds) : ""]],
            m.rate && [root.tr("Audio"), [root.tr("Bit rate"), sound ? rate : ""], [root.tr("Channels"), channels[m.channels] ?? m.channels], [root.tr("Audio sample rate"), `${(m.rate / 1000).toFixed(3)} kHz`]],
            [root.tr("File"), [root.tr("Name"), f.name], [root.tr("Type"), root.kind(f)], [root.tr("Kind"), f.mime], [root.tr("Folder path"), f.folder], [root.tr("Size"), f.kind === "file" ? root.size(f.bytes) : ""], [root.tr("Date created"), root.shortDate(f.created)], [root.tr("Date modified"), root.shortDate(f.modified)], [root.tr("Attributes"), (f.readonly ? "R" : "") + (f.hidden ? "H" : "") + (f.kind === "folder" ? "D" : "A")], [root.tr("Owner"), f.owner], [root.tr("Group"), f.group]]
        ];
        return groups.filter(Boolean).map(([head, ...rows]) => [head, ...rows.filter(r => r[1])]).filter(g => g.length > 1)
            .reduce((all, [head, ...rows]) => [...all, { head }, ...rows.map(([name, value]) => ({ name, value: String(value) }))], []);
    }
}
