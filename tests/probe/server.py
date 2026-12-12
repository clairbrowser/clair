#!/usr/bin/env python3
"""The probe's web server (tests/probe/README.md): the pages in pages/, plus
responses delayed on purpose, for timing a browser's loading UI.

    server.py <port> [feed dir]

    GET /slow?ms=N     a small page, sent after N ms
    GET /slow-links    a coloured page of links to /slow, from 200 ms to 3 s
    GET /download?bytes=N&hold=S[&fail=1][&name=F]
                       a text file to download, N bytes: half of it, then
                       after S seconds the rest, so a download can be held
                       at 50% (at most 10 MB and an hour); with fail=1 the
                       connection closes after the first half, so the
                       download fails; name=F names the file F (letters,
                       digits, dots and dashes) in place of
                       probe-download.txt
    GET /feed/<file>   a file of the feed dir, such as a test appcast and its
                       update (sidebar-state.sh --update waiting)

It listens on 127.0.0.1 only. Pages served from localhost that link to
127.0.0.1 (or the reverse) are cross-origin, which esc.html's iframe cases use.
"""

import http.server
import os
import re
import shutil
import sys
import time
import urllib.parse

PAGES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "pages")
FEED = None
DELAYS = [200, 400, 600, 800, 1000, 1500, 3000]


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=PAGES, **kwargs)

    def do_GET(self):
        url = urllib.parse.urlparse(self.path)
        if url.path == "/slow":
            query = urllib.parse.parse_qs(url.query)
            try:
                ms = max(0, min(30000, int(query.get("ms", ["0"])[0])))
            except ValueError:
                ms = 0
            time.sleep(ms / 1000)
            self.send_page(f"<title>slow {ms}</title><body style=\"font:30px -apple-system;margin:40px\">took {ms} ms")
        elif url.path == "/slow-links":
            # A fresh query each time, so nothing comes from the cache.
            stamp = time.time()
            links = "".join(f'<a href="/slow?ms={ms}&r={stamp}">{ms} ms</a>' for ms in DELAYS)
            self.send_page(
                "<title>slow links</title><style>body{margin:0;background:#7ab8f0;font:28px -apple-system}"
                "a{display:block;margin:40px 200px;background:#fd6;width:max-content;padding:6px;color:#000}"
                "</style>" + links
            )
        elif url.path == "/download":
            query = urllib.parse.parse_qs(url.query)
            try:
                size = max(2, min(10_000_000, int(query.get("bytes", ["1000"])[0])))
                hold = max(0, min(3600, int(query.get("hold", ["0"])[0])))
            except ValueError:
                size, hold = 1000, 0
            fail = query.get("fail", ["0"])[0] == "1"
            name = query.get("name", ["probe-download.txt"])[0]
            if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9.-]{0,63}", name):
                name = "probe-download.txt"
            self.send_response(200)
            self.send_header("Content-Type", "text/plain")
            self.send_header("Content-Disposition", f'attachment; filename="{name}"')
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(size))
            self.end_headers()
            try:
                self.wfile.write(b"x" * (size // 2))
                self.wfile.flush()
                if fail:
                    # Fewer bytes than the length said: the download fails.
                    self.close_connection = True
                    return
                time.sleep(hold)
                self.wfile.write(b"x" * (size - size // 2))
            except (BrokenPipeError, ConnectionResetError):
                pass
        elif url.path.startswith("/feed/") and FEED:
            name = os.path.basename(url.path)
            path = os.path.join(FEED, name)
            if not name or not os.path.isfile(path):
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header("Content-Type", "application/xml" if name.endswith(".xml") else "application/zip")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(os.path.getsize(path)))
            self.end_headers()
            with open(path, "rb") as file:
                try:
                    shutil.copyfileobj(file, self.wfile)
                except (BrokenPipeError, ConnectionResetError):
                    pass
        else:
            super().do_GET()

    def send_page(self, body):
        data = ("<!doctype html>" + body).encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *args):
        pass


class Server(http.server.ThreadingHTTPServer):
    # Room for a window's tabs loading at once; with the default of 5, a page
    # now and then never loads.
    request_queue_size = 64


if __name__ == "__main__":
    if len(sys.argv) not in (2, 3) or not sys.argv[1].isdigit():
        sys.exit("usage: server.py <port> [feed dir]")
    if len(sys.argv) == 3:
        FEED = os.path.abspath(sys.argv[2])
    Server(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
