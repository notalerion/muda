pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Components
import Caelestia.Config
import Caelestia.Models
import Caelestia.Scheme
import qs.modules.look
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    title: {
        const c = nState.selectedWallpaperCategory;
        return c.slice(0, 1).toUpperCase() + c.slice(1);
    }
    isSubPage: true

    LazyGridView {
        id: grid

        anchors.horizontalCenter: parent?.horizontalCenter
        anchors.top: parent?.top
        width: root.cappedWidth
        implicitHeight: contentHeight

        columns: Config.nexus.wallpapersPerRow
        rowSpacing: Tokens.spacing.medium
        columnSpacing: Tokens.spacing.large
        estimatedItemHeight: Math.max(120, resolvedCellWidth + 34)
        cacheBuffer: 320
        useCustomViewport: true
        viewport: Qt.rect(0, Math.max(0, root.flickable.contentY), width, Math.max(200, root.flickable.height))

        model: ScriptModel {
            values: Wallpapers.model.entries.filter(w => {
                return Wallpapers.categoryFor(w) === root.nState.selectedWallpaperCategory;
            }).sort((a, b) => a.name.localeCompare(b.name))
        }

        delegate: WallItem {
            required property FileSystemEntry modelData

            radius: SettingsKit.active ? Look.radius : Tokens.rounding.largeIncreased
            source: String(modelData?.path ?? "")
            text: modelData?.name ?? ""
            onClicked: {
                Wallpapers.setWallpaper(modelData.path);
                root.nState.closeSubPage();
                root.nState.closeSubPage();
            }
        }

        FrameAnimation {
            running: grid.animating
            onTriggered: grid.step(frameTime)
        }
    }
}
