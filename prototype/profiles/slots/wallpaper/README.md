# Wallpaper Engine & `wallpaper` Slot (`WP`)

## 1. What Already Works in Caelestia (Kept as Engine)

1. **Folder discovery & live watching**
   - `shell/plugin/src/Caelestia/Scheme/wallpapers.{hpp,cpp}` (`Wallpapers` singleton, lines 22-35) owns a recursive `models::FileSystemModel` (`Filter::Images | Filter::Videos`) watching `LibConfig::wallpapersDir()` (`~/Pictures/Wallpapers`).
   - `Wallpapers::categoryFor(entry)` (`wallpapers.cpp:104-110`) derives top-level subfolder category names.
   - `models::FileSystemEntry` (`shell/plugin/src/Caelestia/Models/filesystemmodel.hpp:18-68`) exposes `path`, `relativePath`, `name`, `baseName`, `parentDir`, `suffix`, `isImage`, `mimeType`.

2. **Search**
   - `shell/modules/launcher/services/WallpaperSearch.qml` wraps `Searcher` over `Wallpapers.model.entries` (`key: "relativePath"`, fuzzy or substring per `GlobalConfig.launcher.useFuzzy.wallpapers`).

3. **Preview, commit, random & colour extraction**
   - `Wallpapers::setWallpaper(path, commit)` (`wallpapers.cpp:92-98`) and `Wallpapers::setRandom(commit)` (`wallpapers.cpp:81-90`) stage (`commit = false`) or persist (`commit = true`) via `caelestia::wallpaper::set(path, smart)` and watch `caelestia::wallpaper::statePath()`.
   - `Wallpapers::applyState` (`wallpapers.cpp:118-149`) runs `media::analyseForPath(path)` asynchronously, updates `Wallpapers.colours`, and drives `Colours` (`shell/plugin/src/Caelestia/Scheme/colours.cpp`) for Material You dynamic palettes; `Wallpapers::reset()` + `Colours.reset()` revert uncommitted previews.
   - `Wallpapers::defaultWallpaper()` returns the fallback asset (`shell/assets/wallpaper.webp`).

4. **Per-screen windowing, video playback & GPU transitions**
   - `shell/modules/background/Background.qml` (lines 14-60) already creates one `WlrLayer.Background` `StyledWindow` per enabled `ShellScreen`, each hosting its own `WallpaperImpl` (`shell/components/widgets/WallpaperImpl.qml`).
   - `WallpaperImpl.qml` (`property string source: Wallpapers.current`, line 23) already runs per-monitor double-buffered `ShaderEffectSource` shader transitions and `Caelestia.Multimedia.Visual` video playback (auto-paused while locked or covered by a fullscreen window on that monitor).

5. **Plain-shell pickers (when no profile owns `wallpaper`)**
   - Launcher `>wall` `PathView` (`shell/modules/launcher/WallpaperList.qml`) and Nexus Settings page (`shell/modules/nexus/pages/wallandstyle/WallpaperSelect.qml`).

---

## 2. Minimal Additions for `WP`

1. **Per-screen & per-profile state in `Wallpapers` (`wallpapers.{hpp,cpp}`)**
   - Keep all existing `Wallpapers` properties, signals, and invokables intact (`current`, `currentCommitted`, `committed`, `colours`, `model`, `setWallpaper`, `setRandom`, `commit`, `reset`, `defaultWallpaper`, `categoryFor`).
   - Persist versioned state at `$XDG_STATE_HOME/muda/wallpapers.json` (`{ "version": 2, "profiles": { "<profile>": { "global": "<path>", "screens": { "<screenName>": "<path>" } } } }`; `""` / `"default"` shares the plain desktop bucket).
   - Add `activeProfile` (`QString`): switching profiles saves the outgoing profile's committed map and restores the incoming profile's `global` + per-screen wallpapers (falling back to the current/default wallpaper if unset or if a file was deleted from disk, and updating `m_current` so `Colours` follows the profile's primary wallpaper).
   - Add `screenWallpapers` (`QVariantMap`, reactive notify `screenWallpapersChanged`), `wallpaperForScreen(screenName)` (`screens[screenName]` if non-empty and exists, else `current`), `hasScreenWallpaper(screenName)`, `setWallpaperForScreen(screenName, path, commit)`, `clearScreenWallpaper(screenName, commit)`, `setRandomForScreen(screenName, preferPortrait, commit)`, and cached header-only `imageOrientation(path)` (`"portrait"` | `"landscape"` | `"square"` via `QImageReader::size()` + `transformation()`, no pixel decode).

2. **`Background.qml` per-screen binding**
   - Bind `WallpaperImpl.source` in `shell/modules/background/Background.qml` to `Wallpapers.wallpaperForScreen(win.modelData.name)` (tracking `Wallpapers.current` and `Wallpapers.screenWallpapers`), so each monitor transitions independently with the existing shader & video pipeline.

3. **`services.wallpaper` facade & styled pickers (`slots/wallpaper/{default,nothing,windows}/Surface.qml`)**
   - Per-monitor overlay slot (`mustMap: false`, unmapped when closed), opened via `bus.toggle("wallpaper", screenName)` (or IPC/quick action).
   - Supports search, category filter, orientation filter/sorting (surfacing portrait images on rotated `height > width` monitors), target toggle (`All screens` vs `This screen`), random (orientation-aware on rotated screens), live preview on browse (`commit = false`), `Enter`/click to `commit()`, and `Escape` to `reset()` & close.
   - Drawn in each active style: `nothing` (Glyph `Doto` counter + circular filmstrip & 60-dot `GlyphRing`, adapted from `glyph-rice` `wall/Walls.qml`, GPL-3.0), `windows` (Fluent/Waffle Personalization card using `styles/windows`), and `default` (Caelestia dark/light surface card).
