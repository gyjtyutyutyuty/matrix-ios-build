#!/usr/bin/env python3
"""Render the External iOS character meshes offscreen.

A tiny textured triangle rasterizer: enough to prove the shipped OBJ/MTL set is
complete (geometry, UVs, normals, texture maps) and to produce turntable frames
for the GUI preview without a Mac. Run from the project root:

    python tools/render_character.py rouk
    python tools/render_character.py sakura --frames 24
"""

from __future__ import annotations

import argparse
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
MODELS = ROOT / "ThreeOneOSFive" / "CharacterModels"
OUT = ROOT / "ui-preview"


class Mesh:
    def __init__(self) -> None:
        self.vertices: list[tuple[float, float, float]] = []
        self.normals: list[tuple[float, float, float]] = []
        self.uvs: list[tuple[float, float]] = []
        self.faces: list[tuple[tuple[int, int, int], str]] = []
        self.materials: dict[str, Image.Image] = {}


def parse_mtl(path: Path) -> dict[str, Path]:
    maps: dict[str, Path] = {}
    current = None
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if line.startswith("newmtl "):
            current = line.split(None, 1)[1]
        elif line.startswith("map_Kd ") and current:
            maps[current] = path.parent / line.split(None, 1)[1]
    return maps


def load(model: str) -> Mesh:
    folder = MODELS / model
    obj = folder / f"{model}.obj"
    mesh = Mesh()
    material = ""
    for raw in obj.read_text(encoding="utf-8", errors="replace").splitlines():
        parts = raw.split()
        if not parts:
            continue
        tag = parts[0]
        if tag == "v":
            mesh.vertices.append((float(parts[1]), float(parts[2]), float(parts[3])))
        elif tag == "vn":
            mesh.normals.append((float(parts[1]), float(parts[2]), float(parts[3])))
        elif tag == "vt":
            mesh.uvs.append((float(parts[1]), float(parts[2])))
        elif tag == "usemtl":
            material = parts[1]
        elif tag == "f":
            corners = []
            for corner in parts[1:]:
                fields = corner.split("/")
                index = int(fields[0]) - 1
                uv = int(fields[1]) - 1 if len(fields) > 1 and fields[1] else -1
                normal = int(fields[2]) - 1 if len(fields) > 2 and fields[2] else -1
                corners.append((index, uv, normal))
            for index in range(1, len(corners) - 1):
                mesh.faces.append(((corners[0], corners[index], corners[index + 1]), material))

    maps = parse_mtl(folder / f"{model}.mtl")
    for name, path in maps.items():
        if not path.exists():
            raise SystemExit(f"missing texture {path}")
        mesh.materials[name] = Image.open(path).convert("RGB")
    return mesh


def normalize(mesh: Mesh) -> None:
    points = np.asarray(mesh.vertices, dtype=np.float64)
    low = points.min(axis=0)
    high = points.max(axis=0)
    center = (low + high) / 2
    scale = 1.0 / max(high[1] - low[1], 1e-6)
    mesh.vertices = [tuple((np.asarray(v) - center) * scale) for v in mesh.vertices]


def bake_textures(mesh: Mesh, size: int = 512) -> dict[str, np.ndarray]:
    baked = {}
    for name, image in mesh.materials.items():
        srgb = np.asarray(image.resize((size, size), Image.LANCZOS), dtype=np.float32) / 255.0
        baked[name] = srgb ** 2.2          # sample in linear light
    return baked


def render(mesh: Mesh, yaw: float, width: int, height: int, scale: float) -> Image.Image:
    vertices = np.asarray(mesh.vertices, dtype=np.float64)
    normals = np.asarray(mesh.normals, dtype=np.float64)
    uvs = np.asarray(mesh.uvs, dtype=np.float64)

    cy, sy = math.cos(yaw), math.sin(yaw)
    rotation = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    rotated = vertices @ rotation.T
    normals_rotated = normals @ rotation.T

    # Camera: slight downward tilt, orthographic, character centred.
    pitch = math.radians(6.0)
    cp, sp = math.cos(pitch), math.sin(pitch)
    tilt = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]])
    eye = rotated @ tilt.T
    eye_normals = normals_rotated @ tilt.T

    projected_x = width / 2 + eye[:, 0] * scale
    projected_y = height / 2 - eye[:, 1] * scale
    depth = eye[:, 2]

    color = np.zeros((height, width, 3), dtype=np.float32)
    alpha = np.zeros((height, width), dtype=np.float32)
    zbuffer = np.full((height, width), -1e9, dtype=np.float64)

    baked = bake_textures(mesh)
    textures = {name: img for name, img in baked.items()}
    th, tw = next(iter(textures.values())).shape[:2]

    key = np.array([-0.45, 0.55, 0.70])
    key /= np.linalg.norm(key)
    fill = np.array([0.85, 0.10, 0.35])
    fill /= np.linalg.norm(fill)
    rim = np.array([0.0, 0.35, -0.95])
    rim /= np.linalg.norm(rim)
    base = np.array([0.10, 0.13, 0.16], dtype=np.float32)
    view = np.array([0.0, 0.0, 1.0])

    for (face, material) in mesh.faces:
        texture = textures.get(material)
        if texture is None:
            continue
        indices = [c[0] for c in face]
        uv_indices = [c[1] for c in face]
        normal_indices = [c[2] for c in face]

        xs = projected_x[indices]
        ys = projected_y[indices]
        zs = depth[indices]
        x0 = max(int(np.floor(xs.min())), 0)
        x1 = min(int(np.ceil(xs.max())) + 1, width - 1)
        y0 = max(int(np.floor(ys.min())), 0)
        y1 = min(int(np.ceil(ys.max())) + 1, height - 1)
        if x1 <= x0 or y1 <= y0:
            continue

        area = (xs[1] - xs[0]) * (ys[2] - ys[0]) - (xs[2] - xs[0]) * (ys[1] - ys[0])
        if abs(area) < 1e-9:
            continue

        if normal_indices[0] >= 0:
            face_normal = eye_normals[normal_indices].mean(axis=0)
        else:
            p = eye[indices]
            face_normal = np.cross(p[1] - p[0], p[2] - p[0])
        length = np.linalg.norm(face_normal)
        if length < 1e-9:
            continue
        face_normal = face_normal / length
        if face_normal[2] < 0:
            face_normal = -face_normal

        shade = (
            base
            + np.float32(max(0.0, float(face_normal @ key))) * np.array([1.28, 1.18, 1.00], dtype=np.float32) * 1.05
            + np.float32(max(0.0, float(face_normal @ fill))) * np.array([0.26, 0.52, 0.88], dtype=np.float32) * 0.55
            + np.float32(max(0.0, float(face_normal @ rim))) * np.array([0.45, 1.85, 0.85], dtype=np.float32) * 0.70
        )
        half = key + view
        half /= np.linalg.norm(half)
        gloss = max(0.0, float(face_normal @ half)) ** 28
        shade = shade + np.float32(gloss) * np.array([0.34, 0.36, 0.32], dtype=np.float32)

        grid_x, grid_y = np.meshgrid(
            np.arange(x0, x1 + 1) + 0.5,
            np.arange(y0, y1 + 1) + 0.5,
        )
        w0 = ((xs[1] - grid_x) * (ys[2] - grid_y) - (xs[2] - grid_x) * (ys[1] - grid_y)) / area
        w1 = ((xs[2] - grid_x) * (ys[0] - grid_y) - (xs[0] - grid_x) * (ys[2] - grid_y)) / area
        w2 = 1.0 - w0 - w1
        inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        if not inside.any():
            continue

        z = w0 * zs[0] + w1 * zs[1] + w2 * zs[2]
        window = zbuffer[y0:y1 + 1, x0:x1 + 1]
        front = inside & (z > window)

        u = w0 * uvs[uv_indices[0], 0] + w1 * uvs[uv_indices[1], 0] + w2 * uvs[uv_indices[2], 0]
        v = w0 * uvs[uv_indices[0], 1] + w1 * uvs[uv_indices[1], 1] + w2 * uvs[uv_indices[2], 1]
        tx = np.clip((u % 1.0) * (tw - 1), 0, tw - 1).astype(np.int32)
        ty = np.clip((1.0 - (v % 1.0)) * (th - 1), 0, th - 1).astype(np.int32)
        sampled = texture[ty, tx] * shade

        zbuffer[y0:y1 + 1, x0:x1 + 1][front] = z[front]
        color[y0:y1 + 1, x0:x1 + 1][front] = sampled[front]
        alpha[y0:y1 + 1, x0:x1 + 1][front] = 1.0

    rgb = np.clip(color, 0.0, 1.0) ** (1 / 2.2)
    rgba = np.concatenate([rgb, alpha[..., None]], axis=2)
    return Image.fromarray((rgba * 255).astype(np.uint8), "RGBA")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("model", choices=["rouk", "sakura"])
    parser.add_argument("--frames", type=int, default=1)
    parser.add_argument("--width", type=int, default=760)
    parser.add_argument("--height", type=int, default=980)
    parser.add_argument("--scale", type=float, default=690.0)
    args = parser.parse_args()

    mesh = load(args.model)
    normalize(mesh)
    OUT.mkdir(exist_ok=True)

    for frame in range(args.frames):
        yaw = (2 * math.pi * frame / args.frames) if args.frames > 1 else math.radians(164)
        image = render(mesh, yaw, args.width, args.height, args.scale)
        if args.frames > 1:
            name = OUT / f"turntable-{args.model}-{frame:02d}.png"
        else:
            name = OUT / f"{args.model}.png"
        image.save(name)
        print(f"{name}  {image.size[0]}x{image.size[1]}")

    # Contact shadow + soft bloom card for the GUI.
    if args.frames == 1:
        canvas = Image.new("RGBA", (args.width, args.height + 40), (0, 0, 0, 0))
        shadow = Image.new("RGBA", (args.width, 60), (0, 0, 0, 0))
        glow = Image.new("RGBA", (args.width, args.height + 40), (0, 0, 0, 0))
        glow_data = np.zeros((args.height + 40, args.width, 4), dtype=np.uint8)
        yy, xx = np.mgrid[0:args.height + 40, 0:args.width]
        cx, cy = args.width / 2, (args.height + 40) * 0.62
        falloff = np.clip(1 - np.hypot((xx - cx) / (args.width * 0.5), (yy - cy) / (args.height * 0.55)), 0, 1) ** 2
        glow_data[..., 1] = (falloff * 44).astype(np.uint8)
        glow_data[..., 3] = (falloff * 120).astype(np.uint8)
        glow = Image.fromarray(glow_data, "RGBA").filter(ImageFilter.GaussianBlur(28))
        canvas = Image.alpha_composite(canvas, glow)
        canvas.alpha_composite(image, (0, 0))
        canvas.save(OUT / f"{args.model}-card.png")
        print(f"card -> {OUT / f'{args.model}-card.png'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
