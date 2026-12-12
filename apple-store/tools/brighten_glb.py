"""Lift the albedo of every embedded texture in a GLB without changing hue.

The rip in assets/bunny/bunny.glb ships very dark base-colour textures
(mean luminance ~30/255), so the model renders as a silhouette next to the
lit poster. This rewrites the embedded PNGs through a single gamma curve and
rebuilds the binary chunk, leaving geometry, materials and UVs untouched.

Usage: python apple-store/tools/brighten_glb.py <in.glb> <out.glb> [gamma] [gain]
"""

from __future__ import annotations

import json
import struct
import sys
from io import BytesIO
from pathlib import Path

from PIL import Image
import numpy as np

MAGIC = 0x46546C67
JSON_CHUNK = 0x4E4F534A
BIN_CHUNK = 0x004E4942


def read_glb(path: Path) -> tuple[dict, bytes]:
    raw = path.read_bytes()
    magic, version, length = struct.unpack_from("<III", raw, 0)
    if magic != MAGIC or version != 2:
        raise SystemExit("not a GLB v2 file")
    offset = 12
    doc: dict | None = None
    binary = b""
    while offset < length:
        chunk_len, chunk_type = struct.unpack_from("<II", raw, offset)
        payload = raw[offset + 8 : offset + 8 + chunk_len]
        if chunk_type == JSON_CHUNK:
            doc = json.loads(payload.decode("utf-8"))
        elif chunk_type == BIN_CHUNK:
            binary = payload
        offset += 8 + chunk_len
    if doc is None:
        raise SystemExit("missing JSON chunk")
    return doc, binary


def lift(data: bytes, gamma: float, gain: float) -> bytes:
    image = Image.open(BytesIO(data)).convert("RGB")
    arr = np.asarray(image).astype(np.float32) / 255.0
    arr = np.power(arr, gamma) * gain
    arr = np.clip(arr, 0.0, 1.0)
    out = Image.fromarray((arr * 255.0 + 0.5).astype(np.uint8), "RGB")
    buf = BytesIO()
    out.save(buf, format="PNG", optimize=True)
    return buf.getvalue()


def align(data: bytes, size: int = 4, fill: bytes = b"\x00") -> bytes:
    pad = (-len(data)) % size
    return data + fill * pad


def write_glb(path: Path, doc: dict, binary: bytes) -> None:
    json_bytes = align(json.dumps(doc, separators=(",", ":")).encode("utf-8"), 4, b" ")
    json_chunk = struct.pack("<II", len(json_bytes), JSON_CHUNK) + json_bytes
    bin_chunk = struct.pack("<II", len(binary), BIN_CHUNK) + binary
    body_len = len(json_chunk) + len(bin_chunk)
    header = struct.pack("<III", MAGIC, 2, 12 + body_len)
    path.write_bytes(header + json_chunk + bin_chunk)


def main(argv: list[str]) -> None:
    if len(argv) < 3:
        raise SystemExit(__doc__)
    src = Path(argv[1])
    dst = Path(argv[2])
    gamma = float(argv[3]) if len(argv) > 3 else 0.62
    gain = float(argv[4]) if len(argv) > 4 else 1.06

    doc, binary = read_glb(src)
    image_views = {image["bufferView"] for image in doc.get("images", [])}
    replacements: dict[int, bytes] = {}

    for index, image in enumerate(doc.get("images", [])):
        view = doc["bufferViews"][image["bufferView"]]
        start = view.get("byteOffset", 0)
        payload = binary[start : start + view["byteLength"]]
        replacements[image["bufferView"]] = lift(payload, gamma, gain)
        print(f"image {index} {image.get('name', '?')}: {len(payload)} -> {len(replacements[image['bufferView']])} bytes")

    rebuilt = bytearray()
    for index, view in enumerate(doc["bufferViews"]):
        start = view.get("byteOffset", 0)
        payload = replacements.get(index, binary[start : start + view["byteLength"]])
        while len(rebuilt) % 4:
            rebuilt.append(0)
        view["byteOffset"] = len(rebuilt)
        view["byteLength"] = len(payload)
        rebuilt.extend(payload)

    while len(rebuilt) % 4:
        rebuilt.append(0)

    doc["buffers"] = [{"byteLength": len(rebuilt)}]
    dst.parent.mkdir(parents=True, exist_ok=True)
    write_glb(dst, doc, bytes(rebuilt))
    print(f"wrote {dst} ({dst.stat().st_size} bytes, gamma {gamma}, gain {gain})")


if __name__ == "__main__":
    main(sys.argv)
