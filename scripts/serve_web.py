#!/usr/bin/env python3
"""Serve build/web with the COOP/COEP headers Godot web exports need.

Usage: python3 scripts/serve_web.py [port]   (default 8060)
"""
import functools
import http.server
import os
import sys

ROOT = os.path.join(os.path.dirname(__file__), "..", "build", "web")


class Handler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8060
    handler = functools.partial(Handler, directory=os.path.abspath(ROOT))
    server = http.server.ThreadingHTTPServer(("0.0.0.0", port), handler)
    print(f"Serving Duelverse at http://127.0.0.1:{port} (and on LAN IPs)")
    server.serve_forever()


if __name__ == "__main__":
    main()
