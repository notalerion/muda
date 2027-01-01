# SPDX-License-Identifier: GPL-3.0-or-later
"""The way out for widgets.py and entries.py: http and https only, at most 5 MB."""

import urllib.parse

LIMIT = 5 * 1024 * 1024


class Problem(Exception):
    pass


def web(address):
    if urllib.parse.urlsplit(address).scheme not in ("http", "https"):
        raise Problem("Only web addresses can be read")
    return address


def fetch(address):
    import urllib.request  # here and not above, like html, xml and zoneinfo: `list` runs at every start

    class WebOnly(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, newurl):
            return super().redirect_request(req, fp, code, msg, headers, web(newurl))

    ask = urllib.request.Request(web(address), headers={"User-Agent": "muda-widgets/1"})
    try:
        with urllib.request.build_opener(WebOnly).open(ask, timeout=12) as answer:
            data = answer.read(LIMIT + 1)
    except (OSError, ValueError) as e:
        raise Problem(f"No answer from {urllib.parse.urlsplit(address).hostname}") from e
    if len(data) > LIMIT:
        raise Problem("The answer is too large")
    return data
