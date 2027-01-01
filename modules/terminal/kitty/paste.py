# SPDX-License-Identifier: GPL-3.0-or-later
from kittens.tui.handler import result_handler
from kitty.clipboard import get_clipboard_string


def main(args: list[str]) -> None:
    pass


@result_handler(no_ui=True)
def handle_result(args: list[str], answer: None, target_window_id: int, boss) -> None:
    w = boss.window_id_map.get(target_window_id) or boss.active_window
    if w is None:
        return
    if get_clipboard_string():
        boss.paste_from_clipboard()
    else:
        w.send_key("ctrl+v")
