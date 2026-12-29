#!/usr/bin/env python3
"""The local web server for the runtime suite: test pages, test appcasts and
their updates, plus a download that stays in progress until it's told to finish.

    server.py <directory> <port> [<tls port> <certificate> <key>]

With a TLS port, it answers the same requests there over HTTPS, with the
certificate and key in those PEM files. run.sh makes them for www.google.com,
and SearchTests sends Clair's requests for that host here, so the search
suggestions come from this server and not from Google.

    GET /slow-download         sends a chunk at a time until /slow-download/finish
    GET /slow-download/finish  lets every slow download end
    GET /download/clair.txt    a small text file, as a download
    GET /download/clair.pdf    a small PDF, as a download, which Clair itself
                               opens
    GET /slow-page             a page that answers only after 20 seconds, so a
                               test can act while a tab is still loading it
    GET /hits?<text>           how many requests so far had <text> in their path,
                               as plain text, so a test can tell a page loaded
    GET /paths?<text>          those requests' paths, one a line, so a test can
                               read what a request it can't see sent
    GET /headers?<text>        the last such request's headers, one a line
    GET /redirect?<url>        a redirect to <url>
    GET /sandboxed?<file>      pages/<file>, served as a sandboxed page that may
                               run scripts
    GET /complete/search?q=<text>
                               two search suggestions for <text>, as Google's
                               suggest service answers Chromium: "<text>
                               suggested by the test server" and "<text>
                               suggested again"

A .crx file is served as an extension, which Clair offers to install when it
runs with --extension-mime-request-handling=always-prompt-for-install.
"""

import http.server
import json
import socketserver
import ssl
import sys
import threading
import time
import urllib.parse

finished = threading.Event()
# Every request's path and headers, for /hits, /paths and /headers.
requested = []
requested_lock = threading.Lock()


class Handler(http.server.SimpleHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".crx": "application/x-chrome-extension",
    }

    def do_GET(self):
        if self.path.startswith("/hits?"):
            self.send_hits(urllib.parse.unquote(self.path[len("/hits?"):]))
            return
        if self.path.startswith("/paths?"):
            self.send_paths(urllib.parse.unquote(self.path[len("/paths?"):]))
            return
        if self.path.startswith("/headers?"):
            self.send_headers_of(urllib.parse.unquote(self.path[len("/headers?"):]))
            return
        with requested_lock:
            requested.append((self.path, str(self.headers)))
        if self.path.startswith("/redirect?"):
            self.send_response(302)
            self.send_header("Location", self.path[len("/redirect?"):])
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        if self.path.startswith("/sandboxed?"):
            self.send_sandboxed(self.path[len("/sandboxed?"):])
            return
        if self.path == "/slow-download/finish":
            finished.set()
            self.respond_empty()
        elif self.path == "/slow-download":
            self.send_slow_download()
        elif self.path == "/download/clair.txt":
            self.send_small_download("clair.txt", "text/plain", b"Downloaded by Clair's runtime suite.\n")
        elif self.path == "/download/clair.pdf":
            self.send_small_download("clair.pdf", "application/pdf", b"%PDF-1.4\n%%EOF\n")
        elif self.path == "/slow-page":
            self.send_slow_page()
        elif self.path.startswith("/complete/search?"):
            self.send_suggestions()
        else:
            super().do_GET()

    def send_hits(self, text):
        with requested_lock:
            count = sum(1 for path, _ in requested if text in path)
        self.send_plain_text(str(count))

    def send_paths(self, text):
        with requested_lock:
            paths = [path for path, _ in requested if text in path]
        self.send_plain_text("\n".join(paths))

    def send_headers_of(self, text):
        with requested_lock:
            headers = [headers for path, headers in requested if text in path]
        self.send_plain_text(headers[-1] if headers else "")

    def send_sandboxed(self, name):
        with open(self.translate_path("/pages/" + name), "rb") as file:
            body = file.read()
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Security-Policy", "sandbox allow-scripts")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def send_plain_text(self, text):
        body = text.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def send_suggestions(self):
        query = urllib.parse.parse_qs(urllib.parse.urlsplit(self.path).query)
        text = query.get("q", [""])[0]
        suggestions = [text + " suggested by the test server", text + " suggested again"]
        answer = [text, suggestions, ["", ""], [], {"google:suggesttype": ["QUERY", "QUERY"]}]
        body = json.dumps(answer).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json; charset=UTF-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def respond_empty(self):
        self.send_response(204)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def send_small_download(self, name, content_type, body):
        self.send_response(200)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Disposition", f'attachment; filename="{name}"')
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def send_slow_page(self):
        time.sleep(20)
        body = b"<!doctype html><title>Clair slow page</title><p>Loaded late.</p>"
        try:
            self.send_response(200)
            self.send_header("Content-Type", "text/html")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            # The tab that asked closed meanwhile.
            pass

    def send_slow_download(self):
        finished.clear()
        chunk = b"x" * 1024
        chunks = 3600
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Disposition", 'attachment; filename="slow.bin"')
        self.send_header("Content-Length", str(len(chunk) * chunks))
        self.end_headers()
        for sent in range(chunks):
            if finished.is_set():
                # Whatever is left arrives at once, and the download completes.
                self.wfile.write(chunk * (chunks - sent))
                return
            self.wfile.write(chunk)
            self.wfile.flush()
            time.sleep(1)


class Server(http.server.ThreadingHTTPServer):
    def server_bind(self):
        # HTTPServer's own also looks up the address's host name, which nothing
        # here needs. It's the likely reason macOS once asked whether Python
        # may find devices on local networks, in an alert over Clair for most
        # of a run.
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address[:2]


def main():
    if len(sys.argv) not in (3, 6):
        sys.exit("usage: server.py <directory> <port> [<tls port> <certificate> <key>]")
    directory, port = sys.argv[1], int(sys.argv[2])

    def handler(*args, **kwargs):
        return Handler(*args, directory=directory, **kwargs)

    if len(sys.argv) == 6:
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(sys.argv[4], sys.argv[5])
        secure = Server(("127.0.0.1", int(sys.argv[3])), handler)
        # The handshake runs in the request's thread, so a connection that
        # never starts one doesn't hold up the others.
        secure.socket = context.wrap_socket(secure.socket, server_side=True, do_handshake_on_connect=False)
        threading.Thread(target=secure.serve_forever, daemon=True).start()
    Server(("127.0.0.1", port), handler).serve_forever()


if __name__ == "__main__":
    main()
