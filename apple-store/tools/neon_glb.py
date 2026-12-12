"""Give the bunny GLB a neon self-lit pass without touching geometry.

Two changes per embedded texture:
  1. base colour is lifted with a gamma curve so the character reads at all
     (the rip ships almost-black albedo);
  2. an emissive map is generated from the existing electric-blue veins plus
     the brightest fur highlights, so the model glows like the NEXIUM mark.

Emissive maps are appended as new buffer views / images / textures and wired
into every material through emissiveTexture + KHR_materials_emissive_strength.

Usage:
  python apple-store/tools/neon_glb.py <in.glb> <out.glb> [gamma] [gain] [strength]
"""

from __future__ import annotations

import json
import struct
import sys
from io import BytesIO
from pathlib import Path

import numpy as np
from PIL import Image

MAGIC = 0x46546C67
JSON_CHUNK = 0x4E4F534A
BIN_CHUNK = 0x004E4942
CYAN = np.array([0.13, 0.58, 1.0], dtype=np.float32)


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


def lift(data: bytes, gamma: float, gain: float) -> tuple[np.ndarray, Image.Image]:
    image = Image.open(BytesIO(data)).convert("RGB")
    arr = np.asarray(image).astype(np.float32) / 255.0
    lifted = np.clip(np.power(arr, gamma) * gain, 0.0, 1.0)
    out = Image.fromarray((lifted * 255.0 + 0.5).astype(np.uint8), "RGB")
    return lifted, out


def emissive(lifted: np.ndarray) -> Image.Image:
    red, green, blue = lifted[:, :, 0], lifted[:, :, 1], lifted[:, :, 2]
    lum = 0.2126 * red + 0.7152 * green + 0.0722 * blue

    # The rip already carries cyan lightning veins; isolate and amplify them.
    veins = np.clip((blue - np.maximum(red, green) * 0.92) * 5.0, 0.0, 1.0)
    highlights = np.clip((lum - 0.55) / 0.33, 0.0, 1.0)

    glow = np.clip(np.maximum(veins, highlights * 0.6) + 0.025, 0.0, 1.0)
    color = CYAN[None, None, :] * glow[:, :, None]
    color += np.stack([highlights * 0.18] * 3, axis=2)
    color = np.clip(color, 0.0, 1.0)
    return Image.fromarray((color * 255.0 + 0.5).astype(np.uint8), "RGB")


def png_bytes(image: Image.Image) -> bytes:
    buffer = BytesIO()
    image.save(buffer, format="PNG", optimize=True)
    return buffer.getvalue()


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
    gamma = float(argv[3]) if len(argv) > 3 else 0.55
    gain = float(argv[4]) if len(argv) > 4 else 1.12
    strength = float(argv[5]) if len(argv) > 5 else 1.5

    doc, binary = read_glb(src)
    replacements: dict[int, bytes] = {}
    emissive_views: list[int] = []

    images = list(doc.get("images", []))
    for index, image in enumerate(images):
        view = doc["bufferViews"][image["bufferView"]]
        start = view.get("byteOffset", 0)
        payload = binary[start : start + view["byteLength"]]
        lifted, albedo = lift(payload, gamma, gain)
        replacements[image["bufferView"]] = png_bytes(albedo)
        print(f"albedo {index} {image.get('name', '?')}: mean {lifted.mean():.3f}")

        glow = png_bytes(emissive(lifted))
        emissive_views.append(len(doc["bufferViews"]))
        doc["bufferViews"].append({"buffer": 0, "byteLength": len(glow)})
        replacements[len(doc["bufferViews"]) - 1] = glow

    textures = doc.setdefault("textures", [])
    texture_count = len(textures)
    for index, image in enumerate(images):
        image_index = len(doc["images"])
        doc["images"].append(
            {
                "name": f"emissive_{image.get('name', index)}",
                "mimeType": "image/png",
                "bufferView": emissive_views[index],
            }
        )
        textures.append(
            {
                "name": f"emissive_{image.get('name', index)}",
                "sampler": 0,
                "source": image_index,
            }
        )

    doc.setdefault("extensionsUsed", [])
    if "KHR_materials_emissive_strength" not in doc["extensionsUsed"]:
        doc["extensionsUsed"].append("KHR_materials_emissive_strength")

    for material in doc.get("materials", []):
        pbr = material.get("pbrMetallicRoughness", {})
        base = pbr.get("baseColorTexture", {}).get("index")
        if base is None or base >= texture_count:
            continue
        material["emissiveTexture"] = {"index": texture_count + base}
        material["emissiveFactor"] = [1.0, 1.0, 1.0]
        material.setdefault("extensions", {})["KHR_materials_emissive_strength"] = {
            "emissiveStrength": strength
        }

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
    print(
        f"wrote {dst} ({dst.stat().st_size} bytes, gamma {gamma}, gain {gain}, "
        f"emissive strength {strength})"
    )


if __name__ == "__main__":
    main(sys.argv)
