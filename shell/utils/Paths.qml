pragma Singleton

import QtQuick
import QtCore
import Quickshell
import Caelestia

Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string pictures: Quickshell.env("XDG_PICTURES_DIR") || `${home}/Pictures`

    readonly property string data: `${Quickshell.env("XDG_DATA_HOME") || `${home}/.local/share`}/caelestia`
    readonly property string state: `${Quickshell.env("XDG_STATE_HOME") || `${home}/.local/state`}/caelestia`
    readonly property string cache: `${Quickshell.env("XDG_CACHE_HOME") || `${home}/.cache`}/caelestia`
    readonly property string config: `${Quickshell.env("XDG_CONFIG_HOME") || `${home}/.config`}/caelestia`

    readonly property string kept: `${Quickshell.env("XDG_STATE_HOME") || `${home}/.local/state`}/muda`
    readonly property string own: Quickshell.env("MUDA_USER_DIR") || `${Quickshell.env("XDG_CONFIG_HOME") || `${home}/.config`}/muda`
    readonly property string modules: Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")
    readonly property string core: `${modules}/../build/plugins/muda-core`
    readonly property string pulse: `${modules}/../build/plugins/muda-pulse`

    function openFolder(path: string): void {
        Quickshell.execDetached([`${modules}/files/open`, path]);
    }

    function showInFolder(path: string): void {
        Quickshell.execDetached([`${modules}/files/open`, "--select", path]);
    }

    function address(path: string): string {
        return path === "" ? "" : `file://${path.split("/").map(encodeURIComponent).join("/")}`;
    }

    function toLocalFile(path: url): string {
        path = Qt.resolvedUrl(path);
        return path.toString() ? CUtils.toLocalFile(path) : "";
    }

    function absolutePath(path: string): string {
        return toLocalFile(path.replace(/~|(\$({?)HOME(}?))+/, home));
    }

    function shortenHome(path: string): string {
        return path.replace(home, "~");
    }

    function location(location: int): string {
        return toLocalFile(StandardPaths.writableLocation(location));
    }
}
