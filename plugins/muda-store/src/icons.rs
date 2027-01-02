use crate::{
    catalog::{Entry, norm},
    util::{self, fold},
};
use std::{
    collections::{HashMap, HashSet},
    env, fs,
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
    sync::{Arc, LazyLock, Mutex, PoisonError},
};

const SUFFIXES: [&str; 7] = ["-bin", "-git", "-appimage", "-electron", "-nightly", "-beta", "-dev"];
const GENERIC_SEGMENTS: [&str; 12] = ["app", "desktop", "browser", "client", "studio", "launcher", "player", "editor", "desktopeditors", "gui", "qt", "gtk"];
const UMBRELLA_ORGS: [&str; 16] = ["github", "gitlab", "codeberg", "sourceforge", "freedesktop", "gnome", "kde", "mozilla", "google", "microsoft", "apache", "eclipse", "xfce", "lxqt", "mate", "cinnamon"];
const SKIP_EXEC: [&str; 13] = ["env", "sh", "bash", "zsh", "flatpak", "electron", "python", "python3", "java", "gio", "xdg-open", "pkexec", "sudo"];

pub fn jxl_supported() -> bool {
    static JXL: LazyLock<bool> = LazyLock::new(|| Path::new("/usr/lib/qt6/plugins/imageformats/kimg_jxl.so").exists());
    *JXL
}

pub fn valid_icon_ext(path: &Path) -> bool {
    let Some(ext) = path.extension().and_then(|e| e.to_str()) else { return false };
    match ext.to_ascii_lowercase().as_str() {
        "svg" | "svgz" | "png" | "xpm" | "webp" | "ico" => true,
        "jxl" => jxl_supported(),
        _ => false,
    }
}

pub fn compact(text: &str) -> String {
    fold(text).chars().filter(|c| c.is_alphanumeric() || *c == '+').collect()
}

pub fn stems(name: &str) -> Vec<String> {
    let mut cur = fold(name.trim());
    if cur.is_empty() {
        return Vec::new();
    }
    let mut all = vec![cur.clone()];
    while let Some(short) = SUFFIXES.iter().find_map(|end| cur.strip_suffix(end)).filter(|s| !s.is_empty()) {
        cur = short.to_string();
        all.push(cur.clone());
    }
    all
}

fn strip_image_ext(name: &str) -> &str {
    for ext in [".png", ".svg", ".svgz", ".xpm", ".ico", ".webp", ".jxl"] {
        if let Some(stem) = name.strip_suffix(ext) {
            return stem;
        }
    }
    name
}

fn is_prerelease(text: &str) -> bool {
    let low = fold(text);
    ["-insiders", "-nightly", "-beta", "-canary", "-dev"].iter().any(|s| low.contains(s))
}

#[derive(Clone, Default)]
pub struct CatalogIcons {
    primary: HashMap<String, String>,
    secondary: HashMap<String, String>,
}

impl CatalogIcons {
    pub fn build(entries: &[Entry], short: &HashMap<String, String>) -> Self {
        let mut out = Self::default();
        let sys = system();
        for prerelease in [false, true] {
            for e in entries {
                if (is_prerelease(&e.key) || is_prerelease(&e.name)) != prerelease {
                    continue;
                }
                let icon = if e.icon.is_empty() {
                    continue;
                } else if e.icon.starts_with('/') {
                    if e.icon.ends_with(".jxl") && !jxl_supported() {
                        continue;
                    }
                    e.icon.clone()
                } else {
                    let resolved = sys.resolve_value(&e.icon);
                    if resolved.is_empty() { e.icon.clone() } else { resolved }
                };
                let short_name = short.get(&e.key).map(String::as_str).unwrap_or("");
                out.record(&[&e.name, short_name], &e.pkgs, &[&e.key, &e.desktop, &e.flat], &icon);
            }
        }
        out
    }

    pub fn record(&mut self, names: &[&str], pkgs: &[String], ids: &[&str], icon: &str) {
        if icon.is_empty() {
            return;
        }
        for name in names.iter().copied().filter(|n| !n.is_empty()) {
            let folded = fold(name);
            if folded.chars().count() >= 2 {
                self.primary.entry(folded).or_insert_with(|| icon.to_string());
            }
            let comp = compact(name);
            if comp.chars().count() >= 2 {
                self.primary.entry(comp).or_insert_with(|| icon.to_string());
            }
        }
        for pkg in pkgs {
            for st in stems(pkg) {
                let comp = compact(&st);
                self.primary.entry(st).or_insert_with(|| icon.to_string());
                if comp.chars().count() >= 3 {
                    self.primary.entry(comp).or_insert_with(|| icon.to_string());
                }
            }
        }
        for raw_id in ids.iter().copied().filter(|i| !i.is_empty()) {
            let nid = norm(raw_id);
            if nid.is_empty() {
                continue;
            }
            self.primary.entry(nid.clone()).or_insert_with(|| icon.to_string());
            let cnid = compact(&nid);
            if cnid.chars().count() >= 3 {
                self.primary.entry(cnid).or_insert_with(|| icon.to_string());
            }
            if nid.contains('.') {
                let parts: Vec<&str> = nid.split('.').collect();
                if let Some(&last) = parts.last() {
                    if last.chars().count() >= 3 && !GENERIC_SEGMENTS.contains(&last) {
                        self.primary.entry(last.to_string()).or_insert_with(|| icon.to_string());
                        let clast = compact(last);
                        if clast.chars().count() >= 3 {
                            self.primary.entry(clast).or_insert_with(|| icon.to_string());
                        }
                    }
                }
                if parts.len() == 3 && parts[1].chars().count() >= 4 && !UMBRELLA_ORGS.contains(&parts[1]) {
                    self.secondary.entry(parts[1].to_string()).or_insert_with(|| icon.to_string());
                    let cbrand = compact(parts[1]);
                    if cbrand.chars().count() >= 4 {
                        self.secondary.entry(cbrand).or_insert_with(|| icon.to_string());
                    }
                }
            }
        }
    }
}

#[derive(Default)]
pub struct SystemIcons {
    desktop_icons: HashMap<String, String>,
    local_icons: HashMap<String, (i32, String)>,
    theme_icons: HashMap<String, (i32, String)>,
    stock_names: HashSet<String>,
}

fn size_rank(label: &str) -> i32 {
    let base = label.to_ascii_lowercase();
    let base = base.split('@').next().unwrap_or(&base);
    if base == "scalable" {
        return 1000;
    }
    let digits: String = base.chars().take_while(char::is_ascii_digit).collect();
    match digits.parse::<i32>().unwrap_or(0) {
        256 => 950,
        512 => 900,
        128 => 850,
        n if n >= 64 => 700 + n.min(100),
        n if n >= 48 => 600,
        n if n >= 32 => 400,
        n if n > 0 => 200,
        _ => 350,
    }
}

impl SystemIcons {
    fn insert_ranked(map: &mut HashMap<String, (i32, String)>, stocks: &mut HashSet<String>, stem_raw: &str, rank: i32, path: String) {
        let low = fold(stem_raw);
        if low.is_empty() || low.ends_with("-symbolic") {
            return;
        }
        stocks.insert(low.clone());
        if map.get(&low).is_none_or(|(old, _)| rank > *old) {
            map.insert(low.clone(), (rank, path.clone()));
        }
        let comp = compact(&low);
        if comp.chars().count() >= 3 && map.get(&comp).is_none_or(|(old, _)| rank > *old) {
            map.insert(comp, (rank, path));
        }
    }

    fn scan_apps_folder(folder: &Path, rank: i32, map: &mut HashMap<String, (i32, String)>, stocks: &mut HashSet<String>) {
        let mut names: Vec<PathBuf> = fs::read_dir(folder).into_iter().flatten().flatten().map(|e| e.path()).collect();
        names.sort();
        for file in names {
            if !file.is_file() || !valid_icon_ext(&file) {
                continue;
            }
            let Some(stem) = file.file_stem().and_then(|s| s.to_str()) else { continue };
            Self::insert_ranked(map, stocks, stem, rank, file.to_string_lossy().into_owned());
        }
    }

    fn scan_theme(theme_dir: &Path, bonus: i32, map: &mut HashMap<String, (i32, String)>, stocks: &mut HashSet<String>) {
        if !theme_dir.is_dir() {
            return;
        }
        let mut subs: Vec<PathBuf> = fs::read_dir(theme_dir).into_iter().flatten().flatten().map(|e| e.path()).collect();
        subs.sort();
        for sub in subs {
            let Some(sub_name) = sub.file_name().and_then(|n| n.to_str()) else { continue };
            let low = sub_name.to_ascii_lowercase();
            if low.contains("symbolic") || !sub.is_dir() {
                continue;
            }
            if low == "apps" || low == "apps@2x" {
                let scale_penalty = if low.contains('@') { 10 } else { 0 };
                let mut sizes: Vec<PathBuf> = fs::read_dir(&sub).into_iter().flatten().flatten().map(|e| e.path()).collect();
                sizes.sort();
                for sz in sizes {
                    let Some(sz_name) = sz.file_name().and_then(|n| n.to_str()) else { continue };
                    if sz_name.to_ascii_lowercase().contains("symbolic") || !sz.is_dir() {
                        continue;
                    }
                    Self::scan_apps_folder(&sz, bonus + size_rank(sz_name) - scale_penalty, map, stocks);
                }
            } else {
                let apps = sub.join("apps");
                if apps.is_dir() {
                    let scale_penalty = if low.contains('@') { 10 } else { 0 };
                    Self::scan_apps_folder(&apps, bonus + size_rank(&low) - scale_penalty, map, stocks);
                }
            }
        }
    }

    pub fn scan(desktop_dirs: &[PathBuf], icon_roots: &[PathBuf], pixmap_dirs: &[PathBuf], active_theme: &str) -> Self {
        let mut out = Self::default();
        let active_low = active_theme.to_ascii_lowercase();
        let user_data = util::data();

        for (idx, root) in icon_roots.iter().enumerate() {
            let hicolor = root.join("hicolor");
            let bonus = if root.starts_with(&user_data) { 3000 } else { 2500_i32.saturating_sub((idx as i32) * 100) };
            Self::scan_theme(&hicolor, bonus, &mut out.local_icons, &mut out.stock_names);
            Self::scan_apps_folder(root, 1500_i32.saturating_sub((idx as i32) * 50), &mut out.local_icons, &mut out.stock_names);
        }

        for (idx, pix) in pixmap_dirs.iter().enumerate() {
            if pix.is_dir() {
                Self::scan_apps_folder(pix, 1500_i32.saturating_sub((idx as i32) * 50), &mut out.local_icons, &mut out.stock_names);
            }
        }

        for root in icon_roots {
            if !root.is_dir() {
                continue;
            }
            let is_user = root.starts_with(&user_data);
            let mut themes: Vec<PathBuf> = fs::read_dir(root).into_iter().flatten().flatten().map(|e| e.path()).collect();
            themes.sort();
            for theme_path in themes {
                let Some(name) = theme_path.file_name().and_then(|n| n.to_str()) else { continue };
                if name == "hicolor" || theme_path.is_symlink() || !theme_path.is_dir() {
                    continue;
                }
                let tlow = name.to_ascii_lowercase();
                let bonus = if !active_low.is_empty() && tlow == active_low {
                    4500
                } else if is_user {
                    3200
                } else if ["breeze-dark", "breeze", "adwaita", "win11-dark", "win11"].contains(&tlow.as_str()) {
                    if tlow.ends_with("-dark") { 1700 } else { 1650 }
                } else {
                    1000
                };
                Self::scan_theme(&theme_path, bonus, &mut out.theme_icons, &mut out.stock_names);
            }
        }

        for dir in desktop_dirs {
            if !dir.is_dir() {
                continue;
            }
            let mut files: Vec<PathBuf> = fs::read_dir(dir).into_iter().flatten().flatten().map(|e| e.path()).collect();
            files.sort();
            for file in files {
                if file.extension().and_then(|e| e.to_str()) != Some("desktop") || !file.is_file() {
                    continue;
                }
                let Ok(text) = fs::read_to_string(&file) else { continue };
                let (mut name, mut icon, mut wm_class, mut exec, mut skip) = (String::new(), String::new(), String::new(), String::new(), false);
                for (k, v) in util::part(&text, "Desktop Entry") {
                    match k {
                        "Name" if name.is_empty() => name = v.to_string(),
                        "Icon" if icon.is_empty() => icon = v.to_string(),
                        "StartupWMClass" if wm_class.is_empty() => wm_class = v.to_string(),
                        "Exec" if exec.is_empty() => exec = v.to_string(),
                        "Hidden" if v == "true" => skip = true,
                        "Type" if v != "Application" => skip = true,
                        _ => {}
                    }
                }
                if skip || icon.is_empty() {
                    continue;
                }
                let resolved = out.resolve_value(&icon);
                if resolved.is_empty() {
                    continue;
                }
                let Some(fstem) = file.file_stem().and_then(|s| s.to_str()) else { continue };
                out.insert_desktop_keys(fstem, &name, &wm_class, &exec, &resolved);
            }
        }

        out
    }

    fn insert_desktop_keys(&mut self, fstem: &str, name: &str, wm_class: &str, exec: &str, icon: &str) {
        let mut keys = Vec::new();
        let low_stem = fold(fstem);
        keys.push(low_stem.clone());
        let cstem = compact(&low_stem);
        if cstem.chars().count() >= 3 {
            keys.push(cstem);
        }
        if low_stem.contains('.') {
            let parts: Vec<&str> = low_stem.split('.').collect();
            if let Some(&last) = parts.last() {
                if last.chars().count() >= 3 && !GENERIC_SEGMENTS.contains(&last) {
                    keys.push(last.to_string());
                    keys.push(compact(last));
                }
            }
            if parts.len() == 3 && parts[1].chars().count() >= 4 && !UMBRELLA_ORGS.contains(&parts[1]) {
                keys.push(parts[1].to_string());
                keys.push(compact(parts[1]));
            }
        }
        if !name.is_empty() {
            let lname = fold(name);
            if lname.chars().count() >= 2 {
                keys.push(lname);
            }
            let cname = compact(name);
            if cname.chars().count() >= 3 {
                keys.push(cname);
            }
        }
        if !wm_class.is_empty() {
            let lwm = fold(wm_class);
            if lwm.chars().count() >= 3 && !SKIP_EXEC.contains(&lwm.as_str()) {
                keys.push(lwm);
                keys.push(compact(wm_class));
            }
        }
        if let Some(bin) = exec_binary(exec) {
            let lbin = fold(&bin);
            if lbin.chars().count() >= 3 && !SKIP_EXEC.contains(&lbin.as_str()) {
                keys.push(lbin);
                keys.push(compact(&bin));
            }
        }
        for key in keys {
            if key.chars().count() >= 2 {
                self.desktop_icons.entry(key).or_insert_with(|| icon.to_string());
            }
        }
    }

    pub fn resolve_value(&self, raw: &str) -> String {
        let trimmed = raw.trim();
        if trimmed.is_empty() {
            return String::new();
        }
        if trimmed.starts_with('/') {
            let p = Path::new(trimmed);
            return if p.is_file() && valid_icon_ext(p) { trimmed.to_string() } else { String::new() };
        }
        let folded = fold(trimmed);
        let stripped = strip_image_ext(&folded);
        for key in [stripped.to_string(), compact(stripped)] {
            if key.is_empty() {
                continue;
            }
            if let Some((_, path)) = self.local_icons.get(&key) {
                return path.clone();
            }
            if let Some((_, path)) = self.theme_icons.get(&key) {
                return path.clone();
            }
        }
        if self.stock_names.contains(stripped) {
            return stripped.to_string();
        }
        String::new()
    }

    pub fn resolve(&self, cat: &CatalogIcons, name: &str) -> String {
        for (idx, stem) in stems(name).iter().enumerate() {
            let stripped = idx > 0;
            let comp = compact(stem);
            let mut keys = vec![stem.as_str()];
            if comp.chars().count() >= 3 && comp != *stem {
                keys.push(comp.as_str());
            }
            for &k in &keys {
                if let Some(path) = self.desktop_icons.get(k) {
                    return path.clone();
                }
                if let Some((_, path)) = self.local_icons.get(k) {
                    return path.clone();
                }
            }
            if stem.chars().count() >= 4 || stripped {
                for &k in &keys {
                    if let Some(icon) = cat.primary.get(k) {
                        return icon.clone();
                    }
                }
                for &k in &keys {
                    if let Some(icon) = cat.secondary.get(k) {
                        return icon.clone();
                    }
                }
                for &k in &keys {
                    if let Some((_, path)) = self.theme_icons.get(k) {
                        return path.clone();
                    }
                }
                if self.stock_names.contains(stem) {
                    return stem.clone();
                }
            }
        }
        String::new()
    }
}

fn exec_binary(exec: &str) -> Option<String> {
    let mut tokens = exec.split_whitespace();
    while let Some(tok) = tokens.next() {
        let clean = tok.trim_matches(['"', '\'']);
        if clean.is_empty() || clean == "env" || clean.starts_with('-') || clean.contains('=') {
            continue;
        }
        let base = clean.rsplit('/').next().unwrap_or(clean);
        return (!base.is_empty()).then(|| base.to_string());
    }
    None
}

fn data_shares() -> Vec<PathBuf> {
    let mut all = vec![util::data()];
    if let Some(xdg) = env::var_os("XDG_DATA_DIRS") {
        all.extend(env::split_paths(&xdg).filter(|p| p.is_absolute()));
    }
    all.extend([
        util::data().join("flatpak/exports/share"),
        PathBuf::from("/var/lib/flatpak/exports/share"),
        PathBuf::from("/usr/local/share"),
        PathBuf::from("/usr/share"),
    ]);
    let mut seen = HashSet::new();
    all.retain(|p| seen.insert(p.clone()));
    all
}

fn active_theme_name(app_icons_file: &Path) -> String {
    let Ok(text) = fs::read_to_string(app_icons_file) else { return String::new() };
    let Some(rest) = text.split("\"theme\":").nth(1) else { return String::new() };
    let Some(quoted) = rest.split('"').nth(1) else { return String::new() };
    quoted.trim().to_string()
}

fn dirs_stamp(shares: &[PathBuf], app_icons: &Path) -> i64 {
    let moment = |p: &Path| fs::metadata(p).map_or(0, |m| m.mtime().wrapping_mul(1_000_000_000).wrapping_add(m.mtime_nsec()));
    let mut acc = moment(app_icons);
    for share in shares {
        for sub in ["applications", "icons", "icons/hicolor", "pixmaps"] {
            acc = acc.wrapping_mul(31).wrapping_add(moment(&share.join(sub)));
        }
    }
    acc
}

pub fn system() -> Arc<SystemIcons> {
    static CACHE: Mutex<Option<(i64, Arc<SystemIcons>)>> = Mutex::new(None);
    let shares = data_shares();
    let app_icons = util::cache().parent().map_or_else(|| PathBuf::from("/nonexistent"), |p| p.join("app-icons.json"));
    let now = dirs_stamp(&shares, &app_icons);
    let mut guard = CACHE.lock().unwrap_or_else(PoisonError::into_inner);
    if let Some((stamp, kept)) = guard.as_ref() {
        if *stamp == now {
            return kept.clone();
        }
    }
    let desktop_dirs: Vec<PathBuf> = shares.iter().map(|s| s.join("applications")).collect();
    let icon_roots: Vec<PathBuf> = shares.iter().map(|s| s.join("icons")).collect();
    let pixmap_dirs: Vec<PathBuf> = shares.iter().map(|s| s.join("pixmaps")).collect();
    let built = Arc::new(SystemIcons::scan(&desktop_dirs, &icon_roots, &pixmap_dirs, &active_theme_name(&app_icons)));
    *guard = Some((now, built.clone()));
    built
}

pub fn resolve(cat: &CatalogIcons, name: &str) -> String {
    system().resolve(cat, name)
}

pub fn resolve_stock(name: &str) -> String {
    system().resolve_value(name)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicU32, Ordering};

    struct TempDir(PathBuf);

    impl TempDir {
        fn new() -> Self {
            static NEXT: AtomicU32 = AtomicU32::new(0);
            let dir = env::temp_dir().join(format!("muda-store-icons-test-{}-{}", std::process::id(), NEXT.fetch_add(1, Ordering::Relaxed)));
            let _ = fs::remove_dir_all(&dir);
            fs::create_dir_all(&dir).unwrap();
            Self(dir)
        }
    }

    impl Drop for TempDir {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    #[test]
    fn package_stems_strip_variant_suffixes_in_order() {
        assert_eq!(stems("ladybird-bin"), vec!["ladybird-bin", "ladybird"]);
        assert_eq!(stems("liner-bin"), vec!["liner-bin", "liner"]);
        assert_eq!(stems("neovim-nightly-bin"), vec!["neovim-nightly-bin", "neovim-nightly", "neovim"]);
        assert_eq!(stems("foo-appimage"), vec!["foo-appimage", "foo"]);
        assert_eq!(stems("foo-beta"), vec!["foo-beta", "foo"]);
        assert_eq!(stems("foo-dev"), vec!["foo-dev", "foo"]);
        assert_eq!(stems("foo-git"), vec!["foo-git", "foo"]);
    }

    #[test]
    fn resolves_from_desktop_hicolor_catalog_and_stock_themes() {
        let tmp = TempDir::new();
        let apps = tmp.0.join("applications");
        let icons = tmp.0.join("icons");
        let pixmaps = tmp.0.join("pixmaps");
        let hicolor_16 = icons.join("hicolor/16x16/apps");
        let hicolor_256 = icons.join("hicolor/256x256/apps");
        let theme_apps = icons.join("Win11-dark/apps/scalable");
        let theme_sym = icons.join("Win11-dark/apps/22");
        for d in [&apps, &pixmaps, &hicolor_16, &hicolor_256, &theme_apps, &theme_sym] {
            fs::create_dir_all(d).unwrap();
        }

        fs::write(hicolor_16.join("liner.png"), b"png16").unwrap();
        let liner_256 = hicolor_256.join("liner.png");
        fs::write(&liner_256, b"png256").unwrap();
        fs::write(apps.join("liner.desktop"), "[Desktop Entry]\nType=Application\nName=Liner\nIcon=liner\nExec=/opt/Liner/liner %U\n").unwrap();

        let ladybird_pix = pixmaps.join("ladybird.svg");
        fs::write(&ladybird_pix, b"<svg/>").unwrap();

        let octopi_svg = theme_apps.join("octopi.svg");
        fs::write(&octopi_svg, b"<svg/>").unwrap();
        fs::write(theme_sym.join("octopi-symbolic.svg"), b"<svg/>").unwrap();

        let sys = SystemIcons::scan(std::slice::from_ref(&apps), std::slice::from_ref(&icons), std::slice::from_ref(&pixmaps), "Win11-dark");

        let mut cat = CatalogIcons::default();
        cat.record(&["Zen"], &[], &["app.zen_browser.zen"], "/flatpak/icons/app.zen_browser.zen.png");
        cat.record(&["Brave"], &[], &["com.brave.Browser"], "/flatpak/icons/com.brave.Browser.png");
        cat.record(&["AirApp"], &[], &["ms.air.Air"], "/flatpak/icons/ms.air.Air.png");

        assert_eq!(sys.resolve(&cat, "liner-bin"), liner_256.to_string_lossy());
        assert_eq!(sys.resolve(&cat, "ladybird-bin"), ladybird_pix.to_string_lossy());
        assert_eq!(sys.resolve(&cat, "ladybird-nightly"), ladybird_pix.to_string_lossy());
        assert_eq!(sys.resolve(&cat, "zen-browser-bin"), "/flatpak/icons/app.zen_browser.zen.png");
        assert_eq!(sys.resolve(&cat, "brave-git"), "/flatpak/icons/com.brave.Browser.png");
        assert_eq!(sys.resolve(&cat, "octopi"), octopi_svg.to_string_lossy());
        assert_eq!(sys.resolve(&cat, "air"), "");
    }
}
