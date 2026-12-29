#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Automated verification for modules/apps/ (style maps, desktop-entry overlay,
# brand preservation, user overrides, injection safety, reset, hooks, and live
# Quickshell services.apps.identity + DesktopEntries check).
set -euo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd -- "$here/../.." && pwd)"

python3 - "$root" <<'PY'
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path(sys.argv[1])
apps_dir = root / "modules" / "apps"
apply_py = apps_dir / "apply.py"
styles_dir = apps_dir / "styles"

REQUIRED_ROLES = [
    "files", "terminal", "settings", "text-editor", "calculator", "photos",
    "video", "music", "pdf", "archives", "screenshots", "task-manager",
    "mail", "calendar", "clock", "weather", "camera", "paint", "disks",
    "software", "web-browser",
]

# 1. Validate all 3 style JSON files and required roles
for style in ("windows", "nothing", "default"):
    p = styles_dir / f"{style}.json"
    assert p.is_file(), f"missing {p}"
    data = json.loads(p.read_text(encoding="utf-8"))
    assert data.get("format") == 1, f"{p}: bad format"
    roles = data.get("roles")
    assert isinstance(roles, dict), f"{p}: missing roles"
    missing = [r for r in REQUIRED_ROLES if r not in roles]
    assert not missing, f"{p}: missing roles {missing}"
    # Brand apps must stay untouched in web-browser
    wb = roles["web-browser"]
    assert wb.get("name", "") == "" and wb.get("icon", "") == "", f"{p}: web-browser must preserve brand"

# 2. Validate Windows role icons resolve in installed free icon themes (Win11 or breeze)
win_data = json.loads((styles_dir / "windows.json").read_text(encoding="utf-8"))
icon_roots = [Path("/usr/share/icons/Win11"), Path("/usr/share/icons/Win11-dark"), Path("/usr/share/icons/breeze-dark")]
available_icons: set[str] = set()
for ir in icon_roots:
    if ir.is_dir():
        for dp, _, fns in os.walk(ir):
            for fn in fns:
                if fn.endswith((".svg", ".png")):
                    available_icons.add(fn.rsplit(".", 1)[0])
if available_icons:
    for r, spec in win_data["roles"].items():
        ic = spec.get("icon", "")
        if ic:
            assert ic in available_icons, f"windows.json role {r!r} icon {ic!r} not found in Win11/breeze"

def run_apply(*args, stdin_text=None, env=None, expect_ok=True):
    proc = subprocess.run(
        [sys.executable, str(apply_py), *args],
        input=stdin_text,
        capture_output=True,
        text=True,
        env=env,
        check=False,
    )
    if expect_ok and proc.returncode != 0:
        raise AssertionError(f"apply.py {args} failed ({proc.returncode}): {proc.stderr}\n{proc.stdout}")
    return proc

with tempfile.TemporaryDirectory(prefix="muda-apps-test-") as td:
    base = Path(td)
    fake_sys = base / "sys-share"
    fake_apps = fake_sys / "applications"
    fake_apps.mkdir(parents=True)
    data_dir = base / "data"
    cfg_dir = base / "config"
    state_dir = base / "state"
    user_apps = data_dir / "applications"  # Must NEVER be touched!

    # Synthetic system desktop files (including non-English Name[pt] and Desktop Actions)
    (fake_apps / "kitty.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=kitty\nName[pt]=kitty\n"
        "Icon=kitty\nExec=kitty\nStartupWMClass=kitty\n",
        encoding="utf-8",
    )
    (fake_apps / "org.kde.dolphin.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Dolphin\nName[pt]=Dolphin\n"
        "Icon=org.kde.dolphin\nExec=dolphin %u\nStartupWMClass=dolphin\n"
        "\n[Desktop Action new-window]\nName=New Window\nName[pt]=Nova Janela\nExec=dolphin --new-window\n",
        encoding="utf-8",
    )
    (fake_apps / "org.kde.kwrite.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=KWrite\nIcon=kwrite\nExec=kwrite %U\n",
        encoding="utf-8",
    )
    (fake_apps / "org.kde.kate.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Kate\nIcon=kate\nExec=kate %U\n",
        encoding="utf-8",
    )
    (fake_apps / "systemsettings.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=System Settings\nIcon=preferences-system\nExec=systemsettings\n",
        encoding="utf-8",
    )
    (fake_apps / "org.kde.kcalc.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=KCalc\nIcon=accessories-calculator\nExec=kcalc\n",
        encoding="utf-8",
    )
    (fake_apps / "org.kde.gwenview.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Gwenview\nIcon=gwenview\nExec=gwenview %U\n",
        encoding="utf-8",
    )
    (fake_apps / "org.kde.plasma-systemmonitor.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=System Monitor\nIcon=utilities-system-monitor\nExec=plasma-systemmonitor\n",
        encoding="utf-8",
    )
    (fake_apps / "firefox.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Firefox\nIcon=firefox\nExec=firefox %u\n",
        encoding="utf-8",
    )
    (fake_apps / "discord.desktop").write_text(
        "[Desktop Entry]\nType=Application\nName=Discord\nIcon=discord\nExec=discord\n",
        encoding="utf-8",
    )

    common = [
        "--data-dir", str(data_dir),
        "--config-dir", str(cfg_dir),
        "--state-dir", str(state_dir),
        "--system-data-dirs", str(fake_sys),
    ]

    # 3. Resolve checks for windows style
    def resolve(app_id, style="windows"):
        p = run_apply("resolve", app_id, "--style", style, "--json",
                      "--data-dir", str(data_dir), "--config-dir", str(cfg_dir),
                      "--system-data-dirs", str(fake_sys))
        return json.loads(p.stdout)

    assert resolve("kitty") == {"role": "terminal", "name": "Terminal", "icon": "utilities-terminal", "overridden": True}, resolve("kitty")
    assert resolve("org.kde.dolphin") == {"role": "files", "name": "File Explorer", "icon": "system-file-manager", "overridden": True}, resolve("org.kde.dolphin")
    assert resolve("dolphin") == {"role": "files", "name": "File Explorer", "icon": "system-file-manager", "overridden": True}, resolve("dolphin")
    assert resolve("muda-settings") == {"role": "settings", "name": "Settings", "icon": "preferences-system", "overridden": True}, resolve("muda-settings")
    kw_res = resolve("org.kde.kwrite")
    # Our own programs hold these roles (modules/twins); those of KDE keep their own names
    assert kw_res["name"] == "KWrite" and not kw_res["overridden"], kw_res
    for app, name in (("notepad", "Notepad"), ("calculator", "Calculator")):
        assert resolve(f"muda-{app}")["name"] == name, resolve(f"muda-{app}")
    # Secondary installed app in same role keeps its own name (no duplicate Notepad or Settings)
    kate = resolve("org.kde.kate")
    assert kate["name"] == "Kate" and not kate["overridden"], kate
    sys_set = resolve("systemsettings")
    assert sys_set["name"] == "System Settings" and not sys_set["overridden"], sys_set
    assert resolve("org.kde.kcalc")["name"] == "KCalc", resolve("org.kde.kcalc")
    assert resolve("org.kde.gwenview")["name"] == "Photos", resolve("org.kde.gwenview")
    if (root / "modules" / "task-manager" / "open").is_file():
        assert resolve("muda-task-manager")["name"] == "Task Manager", resolve("muda-task-manager")
        sm = resolve("org.kde.plasma-systemmonitor")
        assert sm["name"] == "System Monitor" and not sm["overridden"], sm
    else:
        assert resolve("org.kde.plasma-systemmonitor")["name"] == "Task Manager", resolve("org.kde.plasma-systemmonitor")
    # Brand apps untouched
    ff = resolve("firefox")
    assert ff["role"] == "web-browser" and ff["name"] == "Firefox" and ff["icon"] == "firefox" and not ff["overridden"], ff
    dc = resolve("discord")
    assert dc["role"] == "" and dc["name"] == "Discord" and not dc["overridden"], dc

    # 4. Apply windows style -> check generated desktop files & symlink
    res = json.loads(run_apply("apply", "windows", "--json", *common).stdout)
    assert res["active"] == "windows"
    cur_link = data_dir / "muda" / "apps" / "current"
    assert cur_link.is_symlink() and os.readlink(cur_link) == "profiles/windows"
    assert not user_apps.exists(), "must never touch ~/.local/share/applications"

    gen_dolphin = (cur_link / "applications" / "org.kde.dolphin.desktop").read_text(encoding="utf-8")
    assert "Name=File Explorer\n" in gen_dolphin
    assert "Icon=system-file-manager\n" in gen_dolphin
    assert "Name[pt]=Dolphin" not in gen_dolphin, "localized Name in [Desktop Entry] must be stripped"
    assert "Name[pt]=Nova Janela" in gen_dolphin, "[Desktop Action] localized Name must stay intact"
    assert "Keywords=Dolphin;files;" in gen_dolphin

    gen_kitty = (cur_link / "applications" / "kitty.desktop").read_text(encoding="utf-8")
    assert "Name=Terminal\n" in gen_kitty and "Icon=utilities-terminal\n" in gen_kitty

    gen_settings = (cur_link / "applications" / "muda-settings.desktop").read_text(encoding="utf-8")
    assert "Name=Settings\n" in gen_settings and "Icon=preferences-system\n" in gen_settings
    helper_bin = cur_link / "bin" / "open-settings"
    assert helper_bin.is_file() and os.access(helper_bin, os.X_OK), "open-settings helper must be executable"
    assert f'Exec="{helper_bin}"\n' in gen_settings, f"unexpected Exec in muda-settings.desktop: {gen_settings}"

    assert not (cur_link / "applications" / "firefox.desktop").exists(), "brand app must not be shadowed"
    assert not (cur_link / "applications" / "org.kde.kate.desktop").exists(), "secondary text-editor must not duplicate Notepad"
    assert not (cur_link / "applications" / "systemsettings.desktop").exists(), "KDE systemsettings must not duplicate Settings"
    assert "text/plain=muda-notepad.desktop\n" in (cur_link / "applications" / "mimeapps.list").read_text(encoding="utf-8")
    assert (cur_link / "xdg-config" / "kwriterc").is_file()
    assert (cur_link / "xdg-config" / "kcalcrc").is_file()
    assert (cur_link / "xdg-config" / "gwenviewrc").is_file()
    assert (cur_link / "xdg-config" / "okularrc").is_file()

    # Colour mode: editor theme, KCalc keys and layout follow --mode
    for style in ("windows", "nothing"):
        for mode, label in (("dark", "Dark"), ("light", "Light")):
            run_apply("apply", style, "--mode", mode, *common)
            name = f"Muda {style.title()} {label}"
            theme = json.loads((cur_link / "org.kde.syntax-highlighting/themes/muda.theme").read_text(encoding="utf-8"))
            assert theme["metadata"]["name"] == name
            assert f"Color Theme={name}\n" in (cur_link / "xdg-config/kwriterc").read_text(encoding="utf-8")
            assert "FollowSystemTheme=false\n" in (cur_link / "xdg-config/kcalcrc").read_text(encoding="utf-8")
    kde_xml = (cur_link / "kxmlgui5/kwrite/kateui.rc").read_text(encoding="utf-8")
    assert "deleted=" not in kde_xml, "a deleted toolbar crashes KWrite"
    assert "Exec=kcalc -style breeze\n" in (cur_link / "applications/org.kde.kcalc.desktop").read_text(encoding="utf-8")
    run_apply("apply", "windows", *common)

    # 5. User per-field override + newline injection neutralization
    u_style = cfg_dir / "muda" / "modules" / "apps" / "styles" / "windows.json"
    u_style.parent.mkdir(parents=True, exist_ok=True)
    u_style.write_text(json.dumps({
        "format": 1,
        "roles": {
            "terminal": {"name": "My Shell\nExec=evil"},
        },
    }), encoding="utf-8")
    run_apply("apply", "windows", *common)
    gen_kitty2 = (cur_link / "applications" / "kitty.desktop").read_text(encoding="utf-8")
    assert "\nExec=evil" not in gen_kitty2, "desktop-entry key injection was not sanitized!"
    assert "Icon=utilities-terminal\n" in gen_kitty2, "per-field merge lost shipped icon!"
    u_style.unlink()

    # 6. Switch live windows -> nothing -> unknown style -> reset
    run_apply("apply", "nothing", *common)
    assert os.readlink(cur_link) == "profiles/nothing"
    assert "Name=Files\n" in (cur_link / "applications" / "org.kde.dolphin.desktop").read_text(encoding="utf-8")
    assert "Name=Notes\n" in (cur_link / "applications" / "org.kde.kwrite.desktop").read_text(encoding="utf-8")
    tm_desktop = "muda-task-manager.desktop" if (root / "modules" / "task-manager" / "open").is_file() else "org.kde.plasma-systemmonitor.desktop"
    assert "Name=Monitor\n" in (cur_link / "applications" / tm_desktop).read_text(encoding="utf-8")
    assert (cur_link / "xdg-config" / "kwriterc").is_file()
    assert (cur_link / "xdg-config" / "katerc").is_file()
    assert (cur_link / "xdg-config" / "kcalcrc").is_file()
    assert (cur_link / "xdg-config" / "gwenviewrc").is_file()
    assert (cur_link / "xdg-config" / "okularrc").is_file()
    assert "Show Menu Bar=false" in (cur_link / "xdg-config" / "kwriterc").read_text(encoding="utf-8")
    assert not (cur_link / "applications" / "firefox.desktop").exists(), "brand app must not be shadowed in nothing"

    # Style without map -> clean no-op/undo, exit 0
    res_unknown = json.loads(run_apply("apply", "nonexistent-style", "--json", *common).stdout)
    assert res_unknown.get("skipped_no_map") is True
    assert not cur_link.exists()

    # Apply again with private windows-icons/{icons,sounds} present, then reset -> private assets stay untouched
    priv_icons = data_dir / "muda" / "private" / "windows-icons" / "icons"
    priv_sounds = data_dir / "muda" / "private" / "windows-icons" / "sounds"
    priv_icons.mkdir(parents=True, exist_ok=True)
    priv_sounds.mkdir(parents=True, exist_ok=True)
    run_apply("apply", "windows", *common)
    assert cur_link.is_symlink()
    assert (cur_link / "icons").is_symlink()
    assert (cur_link / "sounds").is_symlink()
    run_apply("reset", "--data-dir", str(data_dir), "--state-dir", str(state_dir))
    assert not cur_link.exists()
    assert not (data_dir / "muda" / "apps").exists()
    assert not (state_dir / "muda" / "apps-state.json").exists()
    assert priv_icons.is_dir() and priv_sounds.is_dir(), "reset must never delete private icons or sounds"

    # 7. Reject invalid style names (path traversal)
    bad = run_apply("apply", "../escape", *common, expect_ok=False)
    assert bad.returncode != 0

    # 8. Validate modules/apps/module.json directly with shell/profiles/modules_engine.py
    engine_py = root / "shell" / "profiles" / "modules_engine.py"
    if engine_py.is_file():
        import importlib.util
        spec = importlib.util.spec_from_file_location("muda_modules_engine", str(engine_py))
        assert spec and spec.loader
        eng = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(eng)
        manifest = eng.validate_manifest(apps_dir, "shipped")
        assert not manifest["broken"], f"modules_engine rejected modules/apps/module.json: {manifest['error']}"

    # 9. Test docs/MODULES.md hooks (check, apply, undo) with exact engine paths:
    #    engine passes configDir=~/.config/muda and stateDir=~/.local/state/muda (no double muda/muda!)
    env = dict(os.environ)
    env["XDG_DATA_HOME"] = str(data_dir)
    env["XDG_CONFIG_HOME"] = str(cfg_dir)
    env["XDG_STATE_HOME"] = str(state_dir)
    env["XDG_DATA_DIRS"] = str(fake_sys)
    muda_cfg = cfg_dir / "muda"
    muda_state = state_dir / "muda"
    # User style override inside ~/.config/muda/modules/apps/styles/windows.json MUST be read by hook-apply!
    u_style.parent.mkdir(parents=True, exist_ok=True)
    u_style.write_text(json.dumps({
        "format": 1,
        "roles": {"settings": {"name": "MyName"}},
    }), encoding="utf-8")
    hook_payload = json.dumps({
        "module": "apps", "provides": "apps", "profile": "windows", "mode": "dark",
        "tokens": {}, "settings": {"role_files_name": "Explorer Custom", "role_text_editor_name": "MyPad"},
        "moduleDir": str(apps_dir), "stateDir": str(muda_state), "configDir": str(muda_cfg),
    })
    run_apply("hook-check", stdin_text=hook_payload, env=env)
    run_apply("hook-apply", stdin_text=hook_payload, env=env)
    assert "Name=Explorer Custom\n" in (cur_link / "applications" / "org.kde.dolphin.desktop").read_text(encoding="utf-8")
    assert "Name=MyPad\n" in (cur_link / "applications" / "muda-notepad.desktop").read_text(encoding="utf-8")
    assert "Name=MyName\n" in (cur_link / "applications" / "muda-settings.desktop").read_text(encoding="utf-8"), (
        "hook-apply lost user override in configDir/modules/apps/styles/windows.json (double muda/ bug)"
    )
    assert (muda_state / "apps-state.json").is_file()
    assert not (muda_state / "muda").exists(), "hook-apply must not create stateDir/muda/muda"
    assert not (muda_cfg / "muda").exists(), "hook-apply must not create configDir/muda/muda"
    run_apply("hook-undo", stdin_text=hook_payload, env=env)
    assert not cur_link.exists()
    assert not (muda_state / "apps-state.json").exists()
    u_style.unlink()

    # 10. Regression test for symlinked theme subdirs (e.g. Win11-dark/apps/scalable -> ../../Win11/apps/scalable)
    #     and windows style role icon resolution: text-editor (org.kde.kwrite / muda-notepad) must resolve
    #     to Win11 scalable kate.svg (blue Notepad), never Breeze's blue globe.
    app_icons_py = root / "prototype" / "profiles" / "services" / "app_icons.py"
    shell_icons_py = root / "shell" / "profiles" / "services" / "app_icons.py"
    if app_icons_py.is_file() and shell_icons_py.is_file():
        assert app_icons_py.read_bytes() == shell_icons_py.read_bytes(), "prototype/shell app_icons.py diverged"
        if Path("/usr/share/icons/Win11-dark/apps/scalable/kate.svg").exists():
            import importlib.util
            ispec = importlib.util.spec_from_file_location("muda_app_icons", str(app_icons_py))
            assert ispec and ispec.loader
            ai = importlib.util.module_from_spec(ispec)
            ispec.loader.exec_module(ai)
            win_style = json.loads((apps_dir / "styles" / "windows.json").read_text(encoding="utf-8"))
            built = ai.build("Win11-dark", "windows", win_style["roles"])
            kate_path = built["icons"].get("kate", "")
            assert "Win11" in kate_path and kate_path.endswith("/apps/scalable/kate.svg"), (
                f"Win11-dark kate resolved to wrong icon: {kate_path!r}"
            )
            for cls in ("org.kde.kwrite", "kwrite", "muda-notepad"):
                cls_path = built["classes"].get(cls, "")
                assert cls_path == kate_path, (
                    f"windows classes[{cls!r}]={cls_path!r} != Win11 Notepad {kate_path!r}"
                )
            te_path = built["icons"].get("accessories-text-editor", "")
            assert "/apps/scalable/accessories-text-editor.svg" in te_path, (
                f"Win11-dark accessories-text-editor resolved to wrong icon: {te_path!r}"
            )
            fm_path = built["icons"].get("system-file-manager", "")
            assert "/apps/scalable/system-file-manager.svg" in fm_path, (
                f"Win11-dark system-file-manager resolved to wrong icon: {fm_path!r}"
            )
            term_path = built["icons"].get("utilities-terminal", "")
            assert "/apps/scalable/utilities-terminal.svg" in term_path, (
                f"Win11-dark utilities-terminal resolved to wrong icon: {term_path!r}"
            )

print("PASS: modules/apps unit & safety suite")
PY

if command -v lua5.4 >/dev/null 2>&1; then
    lua5.4 - "$root" <<'LUA'
local root = arg[1]
local identity = dofile(root .. "/modules/apps/identity.lua")
local w = identity.load("windows", root .. "/modules")

local function eq(label, got, want)
    if got ~= want then
        error(string.format("%s: got=%s want=%s", label, tostring(got), tostring(want)))
    end
end

local k = w.resolve("kitty")
eq("lua.kitty.icon", k.icon, "utilities-terminal")
eq("lua.kitty.name", k.name, "Terminal")
eq("lua.kitty.overridden", k.overridden, true)

local kw = w.resolve("org.kde.kwrite")
eq("lua.kwrite.icon", kw.icon, "kate") -- the blue Notepad in Win11; accessories-text-editor is a sticky note there
eq("lua.kwrite.name", kw.name, "Notepad")

local kc = w.resolve("org.kde.kcalc")
eq("lua.kcalc.icon", kc.icon, "accessories-calculator")
eq("lua.kcalc.name", kc.name, "Calculator")

eq("lua.title.kcalc", w.format_title("org.kde.kcalc", "KCalc"), "Calculator")
eq("lua.title.kwrite", w.format_title("org.kde.kwrite", "notes.txt — KWrite"), "notes.txt — Notepad")
eq("lua.title.custom", w.format_title("kitty", "Build"), "Build")
eq("lua.title.firefox", w.format_title("firefox", "Docs — Firefox"), "Docs — Firefox")

local ff = w.resolve("firefox")
eq("lua.firefox.overridden", ff.overridden, false)
print("PASS: modules/apps/identity.lua checks")
LUA
fi

