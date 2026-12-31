import QtQuick
import QtCore
import Caelestia
import Caelestia.I18n
import Caelestia.Models
import Caelestia.Multimedia
import qs.utils

QtObject {
    property list<string> cwd
    property list<var> cwdStack
    property list<string> nameFilters
    property int filters
    property bool save
    property string confirmLabel
    property bool showHidden
    property FileSystemEntry selectedPath
    property string search

    readonly property var places: [
        [StandardPaths.HomeLocation, "home", "home", Tr.trCtx("Home", "file location")],
        [StandardPaths.DesktopLocation, "desktop", "desktop_windows", Tr.trCtx("Desktop", "file location")],
        [StandardPaths.DocumentsLocation, "documents", "description", Tr.trCtx("Documents", "file location")],
        [StandardPaths.DownloadLocation, "downloads", "file_download", Tr.trCtx("Downloads", "file location")],
        [StandardPaths.MusicLocation, "music", "music_note", Tr.trCtx("Music", "file location")],
        [StandardPaths.PicturesLocation, "pictures", "image", Tr.trCtx("Pictures", "file location")],
        [StandardPaths.MoviesLocation, "videos", "video_library", Tr.trCtx("Videos", "file location")]
    ].map(([where, folder, icon, label]) => ({ path: Paths.location(where), folder, icon, label }))

    readonly property bool takesOpenFolder: !save && !selectedPath && (filters & FileSystemModel.Dirs) !== 0
    readonly property string openFolder: cwd.join("/") || "/"
    readonly property string answer: save ? `${cwd.join("/")}/${search}` : takesOpenFolder ? openFolder : selectedPath?.path ?? ""

    readonly property bool selectionValid: {
        if (save)
            return search.length > 0;

        if (!selectedPath)
            return takesOpenFolder;

        const files = (filters & FileSystemModel.Files) !== 0;
        const images = (filters & FileSystemModel.Images) !== 0;
        const videos = (filters & FileSystemModel.Videos) !== 0;
        const dirs = (filters & FileSystemModel.Dirs) !== 0;

        if (selectedPath.isDir)
            return dirs || !(files || images || videos);

        if (nameFilters.length > 0 && !nameFilters.some(f => CUtils.matchesGlob(selectedPath.name, f)))
            return false;

        if (files || !(images || videos))
            return true;

        return (images && MediaUtils.isImage(selectedPath.path)) || (videos && MediaUtils.isVideo(selectedPath.path));
    }

    signal accepted(path: string)
    signal rejected

    function cdInto(dir: string): void {
        if (!dir)
            return;

        cwdStack.push([...cwd]);
        cwd.push(dir);
    }

    function cdUp(): void {
        if (cwd.length <= 1)
            return;

        cwdStack.push([...cwd]);
        cwd.pop();
    }

    function cdTo(dir: list<string>): void {
        cwdStack.push([...cwd]);
        cwd = dir;
    }

    function cdBack(): void {
        if (cwdStack.length)
            cwd = cwdStack.pop();
    }

    function select(entry: FileSystemEntry): void {
        if (entry === selectedPath)
            return;

        const old = selectedPath;
        entry?.ref(this);
        selectedPath = entry;
        old?.unref(this);
    }
}
