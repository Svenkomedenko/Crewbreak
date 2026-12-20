#!/usr/bin/env python3
"""Serve the Crewbreak web export locally: python serve.py [port]

Browsers refuse to run Godot web builds from file://, so a tiny local
server is needed. Serves build/web on http://localhost:8000 by default.
"""
import functools
import http.server
import os
import sys

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8000
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "build", "web")


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".pck": "application/octet-stream",
        ".js": "application/javascript",
    }

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()


if not os.path.isfile(os.path.join(ROOT, "index.html")):
    sys.exit("build/web/index.html not found - export the Web preset first (see README).")
handler = functools.partial(Handler, directory=ROOT)
print(f"Crewbreak running at http://localhost:{PORT}  (Ctrl+C to stop)")
http.server.ThreadingHTTPServer(("", PORT), handler).serve_forever()
