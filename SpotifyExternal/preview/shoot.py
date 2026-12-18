"""Capture the Spotify External prototype at iPhone 16 Pro geometry."""

from __future__ import annotations

import functools
import http.server
import socketserver
import threading
from pathlib import Path

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "shots"
OUT.mkdir(exist_ok=True)
PORT = 8177

STEPS = [
    ("home", "window.__go('home')"),
    ("arsenal", "window.__go('arsenal')"),
    ("sentinel", "window.__go('sentinel')"),
    ("settings", "window.__go('settings')"),
    ("detail", "window.__go('home'); window.__sheet(true)"),
]


def serve() -> socketserver.TCPServer:
    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(ROOT))
    socketserver.TCPServer.allow_reuse_address = True
    httpd = socketserver.TCPServer(("127.0.0.1", PORT), handler)
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    return httpd


def main() -> int:
    httpd = serve()
    try:
        with sync_playwright() as p:
            browser = p.chromium.launch(
                channel="msedge",
                headless=True,
                args=["--hide-scrollbars", "--force-color-profile=srgb"],
            )
            page = browser.new_page(
                viewport={"width": 430, "height": 932},
                device_scale_factor=2,
                is_mobile=True,
                has_touch=True,
            )
            page.on("console", lambda m: print("console:", m.type, m.text[:200]))
            page.goto(f"http://127.0.0.1:{PORT}/index.html", wait_until="networkidle")
            page.wait_for_timeout(500)
            for name, js in STEPS:
                page.evaluate("() => window.__sheet(false)")
                page.evaluate(f"() => {{ {js} }}")
                page.wait_for_timeout(360)
                path = OUT / f"{name}.png"
                page.screenshot(path=str(path))
                print(path, path.stat().st_size)
            browser.close()
    finally:
        httpd.shutdown()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
