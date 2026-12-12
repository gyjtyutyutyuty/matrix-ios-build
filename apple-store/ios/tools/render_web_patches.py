"""Render the Agresivos patch grid in `apple-store/index.html`.

`apple-store/patches/aim/catalog.json` is the source of truth. The panel is
static, so the markup is regenerated here instead of being edited by hand.

Run from the repo root:

    python apple-store/ios/tools/render_web_patches.py          # rewrite
    python apple-store/ios/tools/render_web_patches.py --check  # exit 1 on drift
"""

from __future__ import annotations

import argparse
import html
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
CATALOG = ROOT / "apple-store" / "patches" / "aim" / "catalog.json"
PAGE = ROOT / "apple-store" / "index.html"

GLYPHS = {
    "head": (
        '<path d="M16 5v22M9 12l7-7 7 7" fill="none" stroke="currentColor" '
        'stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"></path>'
        '<circle cx="16" cy="21" r="5" fill="none" stroke="currentColor" stroke-width="1.7"></circle>'
    ),
    "neck": (
        '<path d="M16 5v22M9 12l7-7 7 7" fill="none" stroke="currentColor" '
        'stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"></path>'
        '<circle cx="16" cy="21" r="5" fill="none" stroke="currentColor" stroke-width="1.7"></circle>'
    ),
    "drag": (
        '<path d="M7 23c3-8 8-11 14-11M21 6l5 6-7 3" fill="none" stroke="currentColor" '
        'stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"></path>'
        '<path d="M7 26h18" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"></path>'
    ),
    "pecho": (
        '<circle cx="16" cy="16" r="9" fill="none" stroke="currentColor" stroke-width="1.7"></circle>'
        '<circle cx="16" cy="16" r="3" fill="none" stroke="currentColor" stroke-width="1.7"></circle>'
        '<path d="M16 3v5M16 24v5M3 16h5M24 16h5" fill="none" stroke="currentColor" '
        'stroke-width="1.7" stroke-linecap="round"></path>'
    ),
    "box": (
        '<path d="M6 24V10l10-5 10 5v14l-10 4-10-4Z" fill="none" stroke="currentColor" '
        'stroke-width="1.7" stroke-linejoin="round"></path>'
        '<path d="m11 15 5 5 5-5" fill="none" stroke="currentColor" '
        'stroke-width="1.7" stroke-linecap="round"></path>'
    ),
}

ART_BY_ID = {
    "head": "head",
    "neck": "neck",
    "drag": "drag",
    "pecho": "pecho",
    "pecho3105": "box",
    "cuello3105": "box",
    "cuello-drag": "drag",
}

ART_CLASSES = ("a", "b", "c", "d")


def card(index: int, patch: dict) -> str:
    art = ART_CLASSES[(index - 1) % len(ART_CLASSES)]
    glyph = GLYPHS[ART_BY_ID.get(patch["id"], "box")]
    kb = (patch["size"] + 1023) // 1024
    subtitle = html.escape(patch["subtitle"])
    name = html.escape(patch["name"])
    badge = html.escape(patch["badge"])
    file = html.escape(patch["file"])
    digest = html.escape(patch["sha256"][:8] + "\u2026")
    tier = html.escape(patch["group"])
    return (
        f'          <article class="pack" data-tier="{tier}">\n'
        f'            <div class="pack__art pack__art--{art}"><svg viewBox="0 0 32 32" aria-hidden="true">{glyph}</svg><span>{index:02d}</span></div>\n'
        f'            <div class="pack__body">\n'
        f'              <h3>{name}</h3>\n'
        f'              <p>{subtitle}</p>\n'
        f'              <p class="pack__meta">{kb} KB \u00b7 FF MAX</p>\n'
        f'              <p class="pack__hash">{digest}</p>\n'
        f'              <div class="pack__row"><span class="price price--sm">{badge}</span><a class="btn btn--ghost btn--xs" href="patches/aim/{file}" download="{file}">Descargar</a></div>\n'
        f'            </div>\n'
        f'          </article>\n'
    )


def render(catalogue: list[dict]) -> str:
    ordered = sorted(catalogue, key=lambda item: item["order"])
    body = "".join(card(index, patch) for index, patch in enumerate(ordered, start=1))
    return '<div class="pack-grid">\n' + body + "        </div>"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    options = parser.parse_args()

    catalogue = json.loads(CATALOG.read_text(encoding="utf-8"))["patches"]
    page = PAGE.read_text(encoding="utf-8")

    screen = page.find("screen--agresivos")
    if screen < 0:
        raise SystemExit("agresivos screen not found")
    start = page.find('<div class="pack-grid">', screen)
    end = page.find('<p class="fine">', start)
    if start < 0 or end < 0:
        raise SystemExit("patch grid markers not found")

    grid = render(catalogue)
    updated = page[:start] + grid + "\n\n        " + page[end:]

    # The pill reflects the catalogue size; it is the only "NN parches" label.
    rendered_pill = f'<span class="pill">{len(catalogue):02d} parches</span>'
    updated = re.sub(
        r'<span class="pill">\d{2} parches</span>',
        rendered_pill,
        updated,
        count=1,
    )

    if options.check:
        if updated != page:
            print("panel drift: rerun render_web_patches.py")
            sys.exit(1)
        print("panel matches catalogue")
        return

    if updated == page:
        print("panel already up to date")
        return
    PAGE.write_text(updated, encoding="utf-8", newline="\n")
    print(f"panel updated · {len(catalogue)} patches")


if __name__ == "__main__":
    main()
