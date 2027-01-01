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

os.environ["XDG_STATE_HOME"] = "/nonexistent"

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


def made_up_gsettings(theme: str, cursor: str, size: int):
    store = {
        ("org.gnome.desktop.interface", "gtk-theme"): f"'{theme}'",
        ("org.gnome.desktop.interface", "icon-theme"): "'UserIcons'",
        ("org.gnome.desktop.interface", "cursor-theme"): f"'{cursor}'",
        ("org.gnome.desktop.interface", "cursor-size"): str(size),
        ("org.gnome.desktop.interface", "font-name"): "'UserSans 11'",
        ("org.gnome.desktop.interface", "monospace-font-name"): "'UserMono 10'",
        ("org.gnome.desktop.interface", "color-scheme"): "'prefer-dark'",
        ("org.gnome.desktop.wm.preferences", "button-layout"): "'appmenu:close'",
    }

    def run(argv, timeout=3.0):
        if argv[:2] == ["gsettings", "get"]:
            value = store.get((argv[2], argv[3]), "")
            return (0, value) if value else (1, "missing")
        if argv[:2] == ["gsettings", "set"]:
            store[(argv[2], argv[3])] = argv[4]
        return 0, "ok"

    return store, run


class TestThemes(unittest.TestCase):
    def test_1b_concurrent_apply_is_serialized_by_lock(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            paths = make_fake_installed(root)
            cfg = root / "config"
            state = root / "state"

            gtk3 = cfg / "gtk-3.0" / "settings.ini"
            gtk3.parent.mkdir(parents=True)
            gtk3.write_text("[Settings]\ngtk-theme-name=Mine\n", encoding="utf-8")

            orig_exec = theme_apply.give_back.write_files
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

            with mock.patch.object(theme_apply.give_back, "write_files", side_effect=slow_exec):
                t1 = threading.Thread(target=worker, args=("windows",))
                t2 = threading.Thread(target=worker, args=("nothing",))
                t1.start()
                entered.wait(timeout=2.0)
                t2.start()
                t1.join(timeout=5.0)
                t2.join(timeout=5.0)

            self.assertEqual(errors, [])
            theme_apply.reset_profile(config_dir=cfg, state_dir=state, live=False)
            self.assertEqual(theme_apply.ini.read(gtk3.read_text(encoding="utf-8"))["Settings"]["gtk-theme-name"], "Mine")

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

            gsettings_store, fake_run = made_up_gsettings("Mine", "OrigCur", 24)

            fake_env = {"DBUS_SESSION_BUS_ADDRESS": "unix:path=/tmp/fake-bus"}
            with mock.patch.dict(os.environ, fake_env, clear=False), mock.patch(
                "shutil.which", side_effect=lambda cmd: f"/usr/bin/{cmd}"
            ):
                theme_apply.apply_profile(
                    "windows", config_dir=cfg, state_dir=state, search_paths=paths, live=True, run=fake_run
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
                    "nothing", config_dir=cfg, state_dir=state, search_paths=paths, live=True, run=fake_run
                )
                self.assertEqual(theme_apply.ini.read(gtk3.read_text(encoding="utf-8"))["Settings"]["gtk-theme-name"], "Adwaita-dark")

                # Reset must restore the user's picks, NOT the stale initial "Mine" / "Darkly"
                theme_apply.reset_profile(config_dir=cfg, state_dir=state, live=True, run=fake_run)
                self.assertEqual(theme_apply.ini.read(gtk3.read_text(encoding="utf-8"))["Settings"]["gtk-theme-name"], "UserPick")
                self.assertEqual(json.loads(qt_path.read_text(encoding="utf-8"))["theme"]["style"], "UserQtStyle")
                self.assertEqual(gtk3_css.read_text(encoding="utf-8"), "/* user gtk3 css */\n")
                self.assertEqual(theme_apply.ini.read(kde.read_text(encoding="utf-8"))["Recent"]["File1"], "/tmp/a")
                self.assertEqual(gsettings_store[("org.gnome.desktop.interface", "gtk-theme")], "'UserGsTheme'")

    def test_no_live_then_live_apply_then_reset_restores_gsettings(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            paths = make_fake_installed(root)
            cfg = root / "config"
            state = root / "state"

            gsettings_store, gsettings_run = made_up_gsettings("UserGtk", "UserCursor", 28)
            hypr_calls: list[list[str]] = []

            def fake_run(argv, timeout=3.0):
                if argv[0] == "hyprctl":
                    hypr_calls.append(list(argv))
                return gsettings_run(argv, timeout)

            theme_apply.apply_profile(
                "windows", config_dir=cfg, state_dir=state, search_paths=paths, live=False, run=fake_run
            )

            fake_env = {
                "DBUS_SESSION_BUS_ADDRESS": "unix:path=/tmp/fake-bus",
                "HYPRLAND_INSTANCE_SIGNATURE": "fake-sig",
            }
            with mock.patch.dict(os.environ, fake_env, clear=False), mock.patch(
                "shutil.which", side_effect=lambda cmd: f"/usr/bin/{cmd}"
            ):
                theme_apply.apply_profile(
                    "windows", config_dir=cfg, state_dir=state, search_paths=paths, live=True, run=fake_run
                )
                self.assertEqual(gsettings_store[("org.gnome.desktop.interface", "gtk-theme")], "Fluent-round-Dark")
                self.assertEqual(hypr_calls[-1], ["hyprctl", "setcursor", "breeze_cursors", "32"])

                theme_apply.reset_profile(config_dir=cfg, state_dir=state, live=True, run=fake_run)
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
            after = theme_apply.ini.read(gtk3.read_text(encoding="utf-8"))
            self.assertEqual(after["Settings"]["gtk-theme-name"], "UserTheme")
            self.assertEqual(after["Settings"]["gtk-cursor-theme-name"], "UserCursor")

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

            (state / theme_apply.give_back.BACKUP).write_text("{corrupt", encoding="utf-8")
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

                gtk3_map = theme_apply.ini.read((cfg / "gtk-3.0" / "settings.ini").read_text(encoding="utf-8"))
                self.assertEqual(gtk3_map["Settings"]["gtk-theme-name"], "Mine")
                self.assertEqual((cfg / "gtk-3.0" / "gtk.css").read_text(encoding="utf-8"), "@define-color mine #123456;\n")
                self.assertFalse((cfg / "gtk-4.0" / "gtk.css").exists())
                self.assertFalse((cfg / "Kvantum" / "kvantum.kvconfig").exists())
                kde_map = theme_apply.ini.read((cfg / "kdeglobals").read_text(encoding="utf-8"))
                self.assertEqual(kde_map["Icons"]["Theme"], "MineIcons")
                self.assertNotIn("KDE", kde_map)
                self.assertNotIn("General", kde_map)
                qt_data = json.loads((cfg / "qtengine" / "config.json").read_text(encoding="utf-8"))
                self.assertEqual(qt_data["theme"]["style"], "MineStyle")
                self.assertEqual(qt_data["theme"]["iconTheme"], "MineIcons")
                self.assertFalse((cfg / "caelestia" / "config.json").exists())

class TestFilesOfTheUser(unittest.TestCase):
    def test_line_ends_and_letters_come_back_as_they_were(self) -> None:
        files = {
            "kdeglobals": b"; \xff\r\n[General]\r\nColorScheme=Mine\r\n\r\n[General][Sub]\r\nfont=Sub,9\r\n\r\n\r\n[Colors:Window]\r\nBackgroundNormal=10,12,14\r\n[X]\r\nn=\xe9\r\nend=1",
            "gtk-3.0/settings.ini": b"[Settings]\ngtk-theme-name = Mine\n\n",
            "gtk-3.0/gtk.css": b"/* \xff */\r\n",
            "caelestia/config.json": '{\n  "zebra": "España",\n  "alpha": "niño"\n}\n'.encode(),
            "qtengine/config.json": b'{\n  "theme": {\n    "style": "Darkly",\n    "colorScheme": "mine.colors"\n  }\n}\n',
        }
        give_back = {"reset": theme_apply.reset_profile, "default": lambda **to: theme_apply.apply_profile("default", **to)}
        for name, back in give_back.items():
            with self.subTest(name), tempfile.TemporaryDirectory() as tmp:
                to = {"config_dir": Path(tmp, "config"), "state_dir": Path(tmp, "state"), "live": False}
                paths = make_fake_installed(Path(tmp))
                paths.color_scheme_dirs = (theme_apply.PROFILES,)
                for file, content in files.items():
                    (to["config_dir"] / file).parent.mkdir(parents=True, exist_ok=True)
                    (to["config_dir"] / file).write_bytes(content)
                for profile in ("windows", "nothing"):
                    theme_apply.apply_profile(profile, search_paths=paths, **to)
                    for file in files:
                        self.assertNotEqual((to["config_dir"] / file).read_bytes(), files[file], file)
                back(**to)
                self.assertEqual({str(p.relative_to(to["config_dir"])): p.read_bytes() for p in to["config_dir"].rglob("*") if p.is_file()}, files)
                self.assertFalse((to["state_dir"] / theme_apply.give_back.BACKUP).exists())


if __name__ == "__main__":
    unittest.main()
