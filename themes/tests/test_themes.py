# SPDX-License-Identifier: GPL-3.0-or-later
"""Unit tests for themes/apply.py (all isolated in temporary directories)."""

from __future__ import annotations

import json
import os
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest import mock

THEMES_DIR = Path(__file__).resolve().parent.parent
if str(THEMES_DIR) not in sys.path:
    sys.path.insert(0, str(THEMES_DIR))

import apply as theme_apply  # noqa: E402


def make_fake_installed(root: Path) -> theme_apply.SearchPaths:
    gtk_dir = root / "share" / "themes"
    icon_dir = root / "share" / "icons"
    kv_dir = root / "share" / "Kvantum"
    qt_styles = root / "lib" / "qt6" / "plugins" / "styles"

    fluent_dark = gtk_dir / "Fluent-round-Dark"
    (fluent_dark / "gtk-3.0").mkdir(parents=True)
    (fluent_dark / "gtk-4.0" / "assets").mkdir(parents=True)
    (fluent_dark / "gtk-4.0" / "gtk.css").write_text("/* fluent dark */\n", encoding="utf-8")
    (fluent_dark / "gtk-4.0" / "gtk-dark.css").write_text("/* fluent dark2 */\n", encoding="utf-8")

    (gtk_dir / "Adwaita-dark" / "gtk-3.0").mkdir(parents=True)
    (gtk_dir / "Adwaita" / "gtk-3.0").mkdir(parents=True)

    for name in ("Win11-dark", "Win11", "breeze-dark", "breeze", "Adwaita"):
        d = icon_dir / name
        d.mkdir(parents=True)
        (d / "index.theme").write_text(f"[Icon Theme]\nName={name}\n", encoding="utf-8")
    for cur in ("Qogir-Dark", "breeze_cursors", "Breeze_Light", "Adwaita"):
        (icon_dir / cur / "cursors").mkdir(parents=True, exist_ok=True)

    (kv_dir / "Fluent-round").mkdir(parents=True)
    (kv_dir / "Fluent-round" / "Fluent-roundDark.kvconfig").write_text("[%General]\n", encoding="utf-8")
    (kv_dir / "Fluent-round" / "Fluent-round.kvconfig").write_text("[%General]\n", encoding="utf-8")

    qt_styles.mkdir(parents=True)
    (qt_styles / "libkvantum.so").write_bytes(b"")
    (qt_styles / "breeze6.so").write_bytes(b"")

    return theme_apply.SearchPaths(
        gtk_dirs=(gtk_dir,),
        icon_dirs=(icon_dir,),
        kvantum_dirs=(kv_dir,),
        qt_style_dirs=(qt_styles,),
        installed_fonts={"Selawik", "Inter", "Geist Mono", "JetBrainsMono Nerd Font", "DejaVu Sans"},
    )


class TestThemes(unittest.TestCase):
    def test_profile_resolution_default_delegates_to_reset_and_qtengine_used(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            paths = make_fake_installed(root)
            cfg = root / "config"
            state = root / "state"

            # default.json should not exist; apply("default") delegates to reset()
            listing = theme_apply.list_profiles(search_paths=paths)
            self.assertNotIn("default", listing)
            self.assertIn("windows", listing)
            self.assertIn("nothing", listing)

            qt_path = cfg / "qtengine" / "config.json"
            qt_path.parent.mkdir(parents=True)
            orig_qt = {
                "misc": {"menusHaveIcons": True},
                "theme": {
                    "colorScheme": "~/.config/qtengine/caelestia.colors",
                    "iconTheme": "Papirus-Dark",
                    "style": "Darkly",
                    "font": {"family": "Sans Serif", "size": 12, "weight": -1},
                },
            }
            qt_path.write_text(json.dumps(orig_qt, indent=2) + "\n", encoding="utf-8")

            theme_apply.apply_profile("windows", config_dir=cfg, state_dir=state, search_paths=paths, live=False)
            self.assertFalse((cfg / "qt5ct").exists())
            self.assertFalse((cfg / "qt6ct").exists())

            qt_after = json.loads(qt_path.read_text(encoding="utf-8"))
            self.assertEqual(qt_after["theme"]["style"], "kvantum")
            self.assertEqual(qt_after["theme"]["iconTheme"], "Win11-dark")
            self.assertEqual(qt_after["theme"]["font"]["family"], "Selawik")
            self.assertEqual(qt_after["theme"]["font"]["weight"], -1)

            cael_cfg = json.loads((cfg / "caelestia" / "config.json").read_text(encoding="utf-8"))
            self.assertFalse(cael_cfg["theme"]["targets"]["gtk"])
            self.assertFalse(cael_cfg["theme"]["targets"]["qt"])

            # apply("default") must do what reset does
            res = theme_apply.apply_profile("default", config_dir=cfg, state_dir=state, search_paths=paths, live=False)
            self.assertTrue(res["restored"])
            self.assertEqual(res["active"], "default")
            self.assertEqual(json.loads(qt_path.read_text(encoding="utf-8")), orig_qt)
            self.assertFalse((cfg / "caelestia" / "config.json").exists())

    def test_1_write_ahead_backup_survives_crash_mid_apply(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            paths = make_fake_installed(root)
            cfg = root / "config"
            state = root / "state"

            gtk3 = cfg / "gtk-3.0" / "settings.ini"
            gtk3.parent.mkdir(parents=True)
            gtk3.write_text("[Settings]\ngtk-theme-name=Mine\n", encoding="utf-8")

            # Simulate crash/SIGKILL right after INI files are written, before JSON files run.
            with mock.patch.object(theme_apply, "execute_json_op", side_effect=RuntimeError("simulated kill")):
                with self.assertRaises(RuntimeError):
                    theme_apply.apply_profile(
                        "windows", config_dir=cfg, state_dir=state, search_paths=paths, live=False
                    )

            # gtk3 was already mutated to Fluent-round-Dark, yet backup was persisted beforehand!
            self.assertEqual(theme_apply.read_ini_keys(gtk3.read_text(encoding="utf-8"))["Settings"]["gtk-theme-name"], "Fluent-round-Dark")
            self.assertTrue((state / theme_apply.BACKUP_FILENAME).is_file())

            # Next apply("nothing") then reset() must still restore original "Mine"
            theme_apply.apply_profile("nothing", config_dir=cfg, state_dir=state, search_paths=paths, live=False)
            theme_apply.reset_profile(config_dir=cfg, state_dir=state, live=False)
            self.assertEqual(theme_apply.read_ini_keys(gtk3.read_text(encoding="utf-8"))["Settings"]["gtk-theme-name"], "Mine")

    def test_1b_concurrent_apply_is_serialized_by_lock(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            paths = make_fake_installed(root)
            cfg = root / "config"
            state = root / "state"

            gtk3 = cfg / "gtk-3.0" / "settings.ini"
            gtk3.parent.mkdir(parents=True)
            gtk3.write_text("[Settings]\ngtk-theme-name=Mine\n", encoding="utf-8")

            orig_exec = theme_apply.execute_text_op
            entered = threading.Event()

            def slow_exec(*args, **kwargs):
                entered.set()
                time.sleep(0.05)
                return orig_exec(*args, **kwargs)

            errors: list[Exception] = []

            def worker(profile: str) -> None:
                try:
                    theme_apply.apply_profile(
                        profile, config_dir=cfg, state_dir=state, search_paths=paths, live=False
                    )
                except Exception as exc:  # pragma: no cover
                    errors.append(exc)

            with mock.patch.object(theme_apply, "execute_text_op", side_effect=slow_exec):
                t1 = threading.Thread(target=worker, args=("windows",))
                t2 = threading.Thread(target=worker, args=("nothing",))
                t1.start()
                entered.wait(timeout=2.0)
                t2.start()
                t1.join(timeout=5.0)
                t2.join(timeout=5.0)

            self.assertEqual(errors, [])
            theme_apply.reset_profile(config_dir=cfg, state_dir=state, live=False)
            self.assertEqual(theme_apply.read_ini_keys(gtk3.read_text(encoding="utf-8"))["Settings"]["gtk-theme-name"], "Mine")

    def test_2_out_of_band_user_edits_adopted_as_new_old_across_switch_and_reset(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            paths = make_fake_installed(root)
            cfg = root / "config"
            state = root / "state"

            # INI, JSON, CSS, and gsettings baselines
            gtk3 = cfg / "gtk-3.0" / "settings.ini"
            gtk3.parent.mkdir(parents=True)
            gtk3.write_text("[Settings]\ngtk-theme-name=Mine\n", encoding="utf-8")

            qt_path = cfg / "qtengine" / "config.json"
            qt_path.parent.mkdir(parents=True)
            qt_path.write_text(json.dumps({"theme": {"style": "Darkly"}}) + "\n", encoding="utf-8")

            gtk3_css = cfg / "gtk-3.0" / "gtk.css"
            gtk3_css.write_text("@define-color orig #111;\n", encoding="utf-8")

            kde = cfg / "kdeglobals"
            kde.write_text("[Icons]\nTheme=OrigIcons\n", encoding="utf-8")

            gsettings_store = {
                ("org.gnome.desktop.interface", "gtk-theme"): "'Mine'",
                ("org.gnome.desktop.interface", "icon-theme"): "'OrigIcons'",
                ("org.gnome.desktop.interface", "cursor-theme"): "'OrigCur'",
                ("org.gnome.desktop.interface", "cursor-size"): "24",
                ("org.gnome.desktop.interface", "font-name"): "'OrigSans 10'",
                ("org.gnome.desktop.interface", "monospace-font-name"): "'OrigMono 10'",
                ("org.gnome.desktop.interface", "color-scheme"): "'prefer-dark'",
                ("org.gnome.desktop.wm.preferences", "button-layout"): "'appmenu:close'",
            }

            def fake_run(argv, timeout=3.0):
                if argv[0] == "gsettings" and argv[1] == "get":
                    val = gsettings_store.get((argv[2], argv[3]), "")
                    return (0, val) if val != "" else (1, "missing")
                if argv[0] == "gsettings" and argv[1] == "set":
                    gsettings_store[(argv[2], argv[3])] = argv[4]
                    return 0, ""
                return 0, "ok"

            fake_env = {"DBUS_SESSION_BUS_ADDRESS": "unix:path=/tmp/fake-bus"}
            with mock.patch.dict(os.environ, fake_env, clear=False), mock.patch(
                "shutil.which", side_effect=lambda cmd: f"/usr/bin/{cmd}"
            ):
                theme_apply.apply_profile(
                    "windows", config_dir=cfg, state_dir=state, search_paths=paths, live=True, run_cmd=fake_run
                )

                # User edits INI, JSON, CSS, gsettings, and an app appends [Recent] to kdeglobals
                gtk3.write_text(
                    gtk3.read_text(encoding="utf-8").replace("Fluent-round-Dark", "UserPick"), encoding="utf-8"
                )
                qt_data = json.loads(qt_path.read_text(encoding="utf-8"))
                qt_data["theme"]["style"] = "UserQtStyle"
                qt_path.write_text(json.dumps(qt_data) + "\n", encoding="utf-8")
                gtk3_css.write_text("/* user gtk3 css */\n", encoding="utf-8")
                kde.write_text(kde.read_text(encoding="utf-8") + "\n[Recent]\nFile1=/tmp/a\n", encoding="utf-8")
                gsettings_store[("org.gnome.desktop.interface", "gtk-theme")] = "'UserGsTheme'"

                # Switch windows -> nothing must adopt user edits as the new baseline
                theme_apply.apply_profile(
                    "nothing", config_dir=cfg, state_dir=state, search_paths=paths, live=True, run_cmd=fake_run
                )
                self.assertEqual(theme_apply.read_ini_keys(gtk3.read_text(encoding="utf-8"))["Settings"]["gtk-theme-name"], "Adwaita-dark")

                # Reset must restore the user's picks, NOT the stale initial "Mine" / "Darkly"
                theme_apply.reset_profile(config_dir=cfg, state_dir=state, live=True, run_cmd=fake_run)
                self.assertEqual(theme_apply.read_ini_keys(gtk3.read_text(encoding="utf-8"))["Settings"]["gtk-theme-name"], "UserPick")
                self.assertEqual(json.loads(qt_path.read_text(encoding="utf-8"))["theme"]["style"], "UserQtStyle")
                self.assertEqual(gtk3_css.read_text(encoding="utf-8"), "/* user gtk3 css */\n")
                self.assertEqual(theme_apply.read_ini_keys(kde.read_text(encoding="utf-8"))["Recent"]["File1"], "/tmp/a")
                self.assertEqual(gsettings_store[("org.gnome.desktop.interface", "gtk-theme")], "'UserGsTheme'")

    def test_3_user_json_preserves_key_order_and_non_ascii_utf8(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            paths = make_fake_installed(root)
            cfg = root / "config"
            state = root / "state"

            cael_path = cfg / "caelestia" / "config.json"
            cael_path.parent.mkdir(parents=True)
            cael_path.write_text(
                '{\n  "zebra": "España",\n  "alpha": "niño"\n}\n',
                encoding="utf-8",
            )

            theme_apply.apply_profile("windows", config_dir=cfg, state_dir=state, search_paths=paths, live=False)
            mid_text = cael_path.read_text(encoding="utf-8")
            self.assertIn("España", mid_text)
            self.assertIn("niño", mid_text)
            self.assertNotIn("\\u00f1", mid_text)
            self.assertLess(mid_text.index('"zebra"'), mid_text.index('"alpha"'))

            theme_apply.reset_profile(config_dir=cfg, state_dir=state, live=False)
            end_text = cael_path.read_text(encoding="utf-8")
            self.assertIn("España", end_text)
            self.assertIn("niño", end_text)
            self.assertNotIn("\\u00f1", end_text)
            self.assertLess(end_text.index('"zebra"'), end_text.index('"alpha"'))
            self.assertEqual(list(json.loads(end_text).keys()), ["zebra", "alpha"])

    def test_4_gtk3_and_gtk4_css_handled_as_real_files_and_restored(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            paths = make_fake_installed(root)
            cfg = root / "config"
            state = root / "state"

            # Pre-existing caelestia @define-color CSS in gtk-3.0/gtk.css
            gtk3_css = cfg / "gtk-3.0" / "gtk.css"
            gtk3_css.parent.mkdir(parents=True)
            orig_gtk3_css = "@define-color accent_bg_color #aabbcc;\n"
            gtk3_css.write_text(orig_gtk3_css, encoding="utf-8")

            installed_gtk4_css = root / "share" / "themes" / "Fluent-round-Dark" / "gtk-4.0" / "gtk.css"
            orig_installed = installed_gtk4_css.read_text(encoding="utf-8")

            theme_apply.apply_profile("windows", config_dir=cfg, state_dir=state, search_paths=paths, live=False)

            # gtk-3.0/gtk.css holds only our window buttons, so Caelestia colors do not tint Fluent
            extra = (theme_apply.DEFAULT_PROFILES_DIR / "windows-gtk.css").read_text(encoding="utf-8")
            self.assertEqual(gtk3_css.read_text(encoding="utf-8"), theme_apply.MANAGED_CSS_HEADER + extra)
            self.assertFalse(gtk3_css.is_symlink())

            # gtk-4.0/gtk.css is a real @import file, never a symlink, no assets link
            gtk4_css = cfg / "gtk-4.0" / "gtk.css"
            self.assertTrue(gtk4_css.is_file() and not gtk4_css.is_symlink())
            self.assertFalse((cfg / "gtk-4.0" / "assets").exists())
            self.assertIn(installed_gtk4_css.resolve().as_uri(), gtk4_css.read_text(encoding="utf-8"))
            self.assertTrue(gtk4_css.read_text(encoding="utf-8").endswith(extra))

            # Reset restores original gtk-3.0/gtk.css and removes created gtk-4.0/gtk.css
            theme_apply.reset_profile(config_dir=cfg, state_dir=state, live=False)
            self.assertEqual(gtk3_css.read_text(encoding="utf-8"), orig_gtk3_css)
            self.assertFalse(gtk4_css.exists())
            self.assertEqual(installed_gtk4_css.read_text(encoding="utf-8"), orig_installed)

    def test_no_live_then_live_apply_then_reset_restores_gsettings(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            paths = make_fake_installed(root)
            cfg = root / "config"
            state = root / "state"

            gsettings_store = {
                ("org.gnome.desktop.interface", "gtk-theme"): "'UserGtk'",
                ("org.gnome.desktop.interface", "icon-theme"): "'UserIcons'",
                ("org.gnome.desktop.interface", "cursor-theme"): "'UserCursor'",
                ("org.gnome.desktop.interface", "cursor-size"): "28",
                ("org.gnome.desktop.interface", "font-name"): "'UserSans 11'",
                ("org.gnome.desktop.interface", "monospace-font-name"): "'UserMono 10'",
                ("org.gnome.desktop.interface", "color-scheme"): "'prefer-dark'",
                ("org.gnome.desktop.wm.preferences", "button-layout"): "'appmenu:close'",
            }
            hypr_calls: list[list[str]] = []

            def fake_run(argv, timeout=3.0):
                if argv[0] == "gsettings" and argv[1] == "get":
                    val = gsettings_store.get((argv[2], argv[3]), "")
                    return (0, val) if val != "" else (1, "missing")
                if argv[0] == "gsettings" and argv[1] == "set":
                    gsettings_store[(argv[2], argv[3])] = argv[4]
                    return 0, ""
                if argv[0] == "hyprctl":
                    hypr_calls.append(list(argv))
                    return 0, "ok"
                return 1, "unknown"

            theme_apply.apply_profile(
                "windows", config_dir=cfg, state_dir=state, search_paths=paths, live=False, run_cmd=fake_run
            )

            fake_env = {
                "DBUS_SESSION_BUS_ADDRESS": "unix:path=/tmp/fake-bus",
                "HYPRLAND_INSTANCE_SIGNATURE": "fake-sig",
            }
            with mock.patch.dict(os.environ, fake_env, clear=False), mock.patch(
                "shutil.which", side_effect=lambda cmd: f"/usr/bin/{cmd}"
            ):
                theme_apply.apply_profile(
                    "windows", config_dir=cfg, state_dir=state, search_paths=paths, live=True, run_cmd=fake_run
                )
                self.assertEqual(gsettings_store[("org.gnome.desktop.interface", "gtk-theme")], "Fluent-round-Dark")
                self.assertEqual(hypr_calls[-1], ["hyprctl", "setcursor", "Qogir-Dark", "24"])

                theme_apply.reset_profile(config_dir=cfg, state_dir=state, live=True, run_cmd=fake_run)
                self.assertEqual(gsettings_store[("org.gnome.desktop.interface", "gtk-theme")], "'UserGtk'")
                self.assertEqual(gsettings_store[("org.gnome.desktop.interface", "cursor-theme")], "'UserCursor'")
                self.assertEqual(hypr_calls[-1], ["hyprctl", "setcursor", "UserCursor", "28"])

    def test_uninstalled_themes_leave_user_values_untouched(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cfg = root / "config"
            state = root / "state"

            empty_paths = theme_apply.SearchPaths(
                gtk_dirs=(root / "empty_gtk",),
                icon_dirs=(root / "empty_icons",),
                kvantum_dirs=(root / "empty_kv",),
                qt_style_dirs=(root / "empty_qt",),
                installed_fonts=set(),
            )

            gtk3 = cfg / "gtk-3.0" / "settings.ini"
            gtk3.parent.mkdir(parents=True)
            gtk3.write_text(
                "[Settings]\n"
                "gtk-theme-name=UserTheme\n"
                "gtk-icon-theme-name=UserIcons\n"
                "gtk-cursor-theme-name=UserCursor\n"
                "gtk-font-name=UserFont 11\n",
                encoding="utf-8",
            )

            res = theme_apply.apply_profile(
                "windows", config_dir=cfg, state_dir=state, search_paths=empty_paths, live=False
            )
            self.assertIsNone(res["resolved"]["gtk_theme"])
            self.assertIsNone(res["resolved"]["cursor_theme"])
            after = theme_apply.read_ini_keys(gtk3.read_text(encoding="utf-8"))
            self.assertEqual(after["Settings"]["gtk-theme-name"], "UserTheme")
            self.assertEqual(after["Settings"]["gtk-cursor-theme-name"], "UserCursor")

    def test_hierarchical_ini_subgroup_does_not_capture_parent_keys(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            paths = make_fake_installed(root)
            cfg = root / "config"
            state = root / "state"

            kde = cfg / "kdeglobals"
            kde.parent.mkdir(parents=True)
            kde.write_text(
                "[General]\nColorScheme=MyCustom\n\n[General][Sub]\nfont=SubFont,9,-1,5,400,0,0,0,0,0\nkeep=1\n",
                encoding="utf-8",
            )

            theme_apply.apply_profile("windows", config_dir=cfg, state_dir=state, search_paths=paths, live=False)
            text = kde.read_text(encoding="utf-8")
            parsed = theme_apply.read_ini_keys(text)
            self.assertTrue(parsed["General"]["font"].startswith("Selawik,9,-1,5,50,"))
            self.assertEqual(parsed["General][Sub"]["font"], "SubFont,9,-1,5,400,0,0,0,0,0")
            self.assertLess(text.index("font=Selawik"), text.index("[General][Sub]"))

    def test_symlinked_config_dir_and_corrupt_backup_guarded(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            paths = make_fake_installed(root)
            cfg = root / "config"
            state = root / "state"
            dotfiles_gtk3 = root / "dotfiles" / "gtk-3.0"
            dotfiles_gtk3.mkdir(parents=True)
            dot_ini = dotfiles_gtk3 / "settings.ini"
            dot_ini.write_text("[Settings]\ngtk-theme-name=DotfilesTheme\n", encoding="utf-8")

            cfg.mkdir(parents=True)
            os.symlink(dotfiles_gtk3, cfg / "gtk-3.0")

            res = theme_apply.apply_profile("windows", config_dir=cfg, state_dir=state, search_paths=paths, live=False)
            self.assertTrue(any("gtk-3.0/settings.ini" in w and "symlink" in w for w in res["warnings"]))
            self.assertEqual(dot_ini.read_text(encoding="utf-8"), "[Settings]\ngtk-theme-name=DotfilesTheme\n")

            (state / theme_apply.BACKUP_FILENAME).write_text("{corrupt", encoding="utf-8")
            with self.assertRaises(ValueError):
                theme_apply.reset_profile(config_dir=cfg, state_dir=state, live=False)

    def test_kill_at_every_os_replace_during_profile_switch_then_reset_preserves_user_baseline(self) -> None:
        class SimulatedKill(BaseException):
            pass

        def setup_user_config(root: Path) -> tuple[theme_apply.SearchPaths, Path, Path]:
            paths = make_fake_installed(root)
            cfg = root / "config"
            state = root / "state"
            (cfg / "gtk-3.0").mkdir(parents=True)
            (cfg / "gtk-3.0" / "settings.ini").write_text("[Settings]\ngtk-theme-name=Mine\n", encoding="utf-8")
            (cfg / "gtk-3.0" / "gtk.css").write_text("@define-color mine #123456;\n", encoding="utf-8")
            (cfg / "kdeglobals").write_text("[Icons]\nTheme=MineIcons\n", encoding="utf-8")
            (cfg / "qtengine").mkdir(parents=True)
            (cfg / "qtengine" / "config.json").write_text(
                json.dumps({"theme": {"style": "MineStyle", "iconTheme": "MineIcons"}}, indent=2) + "\n",
                encoding="utf-8",
            )
            return paths, cfg, state

        # First count total os.replace calls during a windows -> nothing switch
        real_replace = os.replace
        with tempfile.TemporaryDirectory() as tmp:
            paths, cfg, state = setup_user_config(Path(tmp))
            theme_apply.apply_profile("windows", config_dir=cfg, state_dir=state, search_paths=paths, live=False)
            total_replaces = 0

            def counting_replace(src, dst):
                nonlocal total_replaces
                total_replaces += 1
                return real_replace(src, dst)

            with mock.patch("os.replace", side_effect=counting_replace):
                theme_apply.apply_profile("nothing", config_dir=cfg, state_dir=state, search_paths=paths, live=False)

        self.assertGreaterEqual(total_replaces, 8)

        # Now kill at EVERY os.replace point 1..total_replaces and verify reset restores every user setting
        for kill_at in range(1, total_replaces + 1):
            with self.subTest(kill_at=kill_at), tempfile.TemporaryDirectory() as tmp:
                paths, cfg, state = setup_user_config(Path(tmp))
                theme_apply.apply_profile("windows", config_dir=cfg, state_dir=state, search_paths=paths, live=False)

                seen = 0

                def killing_replace(src, dst):
                    nonlocal seen
                    seen += 1
                    if seen == kill_at:
                        raise SimulatedKill(f"killed at replace #{kill_at}")
                    return real_replace(src, dst)

                with mock.patch("os.replace", side_effect=killing_replace):
                    with self.assertRaises(SimulatedKill):
                        theme_apply.apply_profile(
                            "nothing", config_dir=cfg, state_dir=state, search_paths=paths, live=False
                        )

                theme_apply.reset_profile(config_dir=cfg, state_dir=state, live=False)

                gtk3_map = theme_apply.read_ini_keys((cfg / "gtk-3.0" / "settings.ini").read_text(encoding="utf-8"))
                self.assertEqual(gtk3_map["Settings"]["gtk-theme-name"], "Mine")
                self.assertEqual((cfg / "gtk-3.0" / "gtk.css").read_text(encoding="utf-8"), "@define-color mine #123456;\n")
                self.assertFalse((cfg / "gtk-4.0" / "gtk.css").exists())
                self.assertFalse((cfg / "Kvantum" / "kvantum.kvconfig").exists())
                kde_map = theme_apply.read_ini_keys((cfg / "kdeglobals").read_text(encoding="utf-8"))
                self.assertEqual(kde_map["Icons"]["Theme"], "MineIcons")
                self.assertNotIn("KDE", kde_map)
                self.assertNotIn("General", kde_map)
                qt_data = json.loads((cfg / "qtengine" / "config.json").read_text(encoding="utf-8"))
                self.assertEqual(qt_data["theme"]["style"], "MineStyle")
                self.assertEqual(qt_data["theme"]["iconTheme"], "MineIcons")
                self.assertFalse((cfg / "caelestia" / "config.json").exists())

    def test_private_windows_icons_and_kde_color_schemes_apply_and_revert(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            xdg_data = root / "local_share"
            cfg = root / "config"
            state = root / "state"

            base = make_fake_installed(root)
            defaults = theme_apply.SearchPaths.system_defaults(cfg, data_dir=xdg_data)
            self.assertEqual(defaults.icon_dirs[0], xdg_data / "muda" / "private" / "windows-icons" / "icons")

            cs_dir = xdg_data / "color-schemes"
            cs_dir.mkdir(parents=True)
            (cs_dir / "FluentDark.colors").write_text(
                "[General]\nName=FluentDark\n\n"
                "[Colors:Window]\nBackgroundNormal=32,32,32\nForegroundNormal=243,243,243\n\n"
                "[Colors:Button]\nBackgroundNormal=45,45,45\nForegroundNormal=255,255,255\n\n"
                "[Colors:View]\nBackgroundNormal=28,28,28\nForegroundNormal=243,243,243\n\n"
                "[WM]\nactiveBackground=32,32,32\n",
                encoding="utf-8",
            )
            (cs_dir / "BreezeDark.colors").write_text(
                "[Colors:Window]\nBackgroundNormal=20,20,20\nForegroundNormal=252,252,252\n",
                encoding="utf-8",
            )

            paths = theme_apply.SearchPaths(
                gtk_dirs=base.gtk_dirs,
                icon_dirs=(
                    xdg_data / "muda" / "private" / "windows-icons" / "icons",
                    *base.icon_dirs,
                ),
                kvantum_dirs=base.kvantum_dirs,
                qt_style_dirs=base.qt_style_dirs,
                color_scheme_dirs=(cs_dir,),
                installed_fonts=base.installed_fonts,
            )

            # Without private icons installed, windows dark falls back to free Win11-dark
            (cfg / "kdeglobals").parent.mkdir(parents=True, exist_ok=True)
            (cfg / "kdeglobals").write_text(
                "[General]\nColorScheme=Caelestia\n\n[Colors:Window]\nBackgroundNormal=10,12,14\n",
                encoding="utf-8",
            )
            (cfg / "qtengine").mkdir(parents=True)
            (cfg / "qtengine" / "config.json").write_text(
                json.dumps({"theme": {"colorScheme": "~/.config/qtengine/caelestia.colors"}}) + "\n",
                encoding="utf-8",
            )

            res_free = theme_apply.apply_profile(
                "windows", config_dir=cfg, state_dir=state, search_paths=paths, live=False
            )
            self.assertEqual(res_free["resolved"]["icon_theme"], "Win11-dark")
            self.assertEqual(res_free["resolved"]["kde_color_scheme"], "FluentDark")
            kde_after = theme_apply.read_ini_keys((cfg / "kdeglobals").read_text(encoding="utf-8"))
            self.assertEqual(kde_after["General"]["ColorScheme"], "FluentDark")
            self.assertEqual(kde_after["Colors:Button"]["ForegroundNormal"], "255,255,255")
            self.assertEqual(kde_after["Colors:View"]["BackgroundNormal"], "28,28,28")
            qt_after = json.loads((cfg / "qtengine" / "config.json").read_text(encoding="utf-8"))
            self.assertEqual(qt_after["theme"]["colorScheme"], str(cs_dir / "FluentDark.colors"))

            # When Muda-Windows-Private-dark is imported into private icons dir, it wins for icons and cursors
            priv_dark = xdg_data / "muda" / "private" / "windows-icons" / "icons" / "Muda-Windows-Private-dark"
            (priv_dark / "cursors").mkdir(parents=True)
            (priv_dark / "index.theme").write_text("[Icon Theme]\nName=Muda-Windows-Private-dark\n", encoding="utf-8")

            res_priv = theme_apply.apply_profile(
                "windows", config_dir=cfg, state_dir=state, search_paths=paths, live=False
            )
            self.assertEqual(res_priv["resolved"]["icon_theme"], "Muda-Windows-Private-dark")
            self.assertEqual(res_priv["resolved"]["cursor_theme"], "Muda-Windows-Private-dark")

            # Switch to nothing dark -> BreezeDark colors applied, dropped [Colors:Button] reverted/removed
            res_nothing = theme_apply.apply_profile(
                "nothing", config_dir=cfg, state_dir=state, search_paths=paths, live=False
            )
            self.assertEqual(res_nothing["resolved"]["icon_theme"], "breeze-dark")
            self.assertEqual(res_nothing["resolved"]["kde_color_scheme"], "BreezeDark")
            kde_nothing = theme_apply.read_ini_keys((cfg / "kdeglobals").read_text(encoding="utf-8"))
            self.assertEqual(kde_nothing["Colors:Window"]["BackgroundNormal"], "20,20,20")
            self.assertNotIn("Colors:Button", kde_nothing)

            # When Muda-Nothing / Muda-Nothing-Light are installed in icons dir, they win
            for n_icon in ("Muda-Nothing", "Muda-Nothing-Light"):
                nd = base.icon_dirs[0] / n_icon
                nd.mkdir(parents=True)
                (nd / "index.theme").write_text(f"[Icon Theme]\nName={n_icon}\n", encoding="utf-8")
            res_nothing_dark = theme_apply.apply_profile(
                "nothing", mode="dark", config_dir=cfg, state_dir=state, search_paths=paths, live=False
            )
            self.assertEqual(res_nothing_dark["resolved"]["icon_theme"], "Muda-Nothing")
            res_nothing_light = theme_apply.apply_profile(
                "nothing", mode="light", config_dir=cfg, state_dir=state, search_paths=paths, live=False
            )
            self.assertEqual(res_nothing_light["resolved"]["icon_theme"], "Muda-Nothing-Light")

            # Reset restores original Caelestia kdeglobals and qtengine colorScheme
            theme_apply.reset_profile(config_dir=cfg, state_dir=state, live=False)
            kde_restored = theme_apply.read_ini_keys((cfg / "kdeglobals").read_text(encoding="utf-8"))
            self.assertEqual(kde_restored["General"]["ColorScheme"], "Caelestia")
            self.assertEqual(kde_restored["Colors:Window"]["BackgroundNormal"], "10,12,14")
            self.assertNotIn("Colors:View", kde_restored)
            self.assertNotIn("WM", kde_restored)
            qt_restored = json.loads((cfg / "qtengine" / "config.json").read_text(encoding="utf-8"))
            self.assertEqual(qt_restored["theme"]["colorScheme"], "~/.config/qtengine/caelestia.colors")


class TestFontsAndOwnColours(unittest.TestCase):
    def test_every_font_is_regular_and_own_scheme_is_copied(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cfg, state = root / "config", root / "state"
            paths = make_fake_installed(root)
            paths.color_scheme_dirs = (theme_apply.DEFAULT_PROFILES_DIR,)
            for profile, size in (("windows", "9"), ("nothing", "10")):
                theme_apply.apply_profile(profile, config_dir=cfg, state_dir=state, search_paths=paths, live=False)
                kde = theme_apply.read_ini_keys((cfg / "kdeglobals").read_text(encoding="utf-8"))
                for key in ("font", "menuFont", "toolBarFont", "smallestReadableFont", "fixed"):
                    # Short form: Qt reads 50 as regular and 400 as the heaviest
                    self.assertEqual(kde["General"][key].split(",")[4], "50", key)
                self.assertEqual(kde["General"]["menuFont"].split(",")[1], size)
                qt = json.loads((cfg / "qtengine" / "config.json").read_text(encoding="utf-8"))
                self.assertEqual(qt["theme"]["colorScheme"], str(cfg / "qtengine" / "muda.colors"))
                self.assertTrue((cfg / "qtengine" / "muda.colors").is_file())
            theme_apply.reset_profile(config_dir=cfg, state_dir=state, live=False)
            self.assertFalse((cfg / "qtengine" / "muda.colors").exists())


if __name__ == "__main__":
    unittest.main()
