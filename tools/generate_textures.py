"""Genera texturas placeholder procedurales (v2: cartón del paquete).

Uso:  python3 tools/generate_textures.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "assets" / "textures"
rng = np.random.default_rng(42)


def cardboard(size: int = 512) -> Image.Image:
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    base = np.array([196, 150, 98], np.float32)
    # Fibras: ruido estirado en horizontal.
    fibers = rng.normal(0, 1, (size // 8, size)).astype(np.float32)
    fibers = np.array(Image.fromarray(fibers).resize((size, size), Image.BILINEAR))
    # Ondulado del cartón (líneas suaves verticales).
    corrugation = 0.5 + 0.5 * np.sin(x / size * np.pi * 2 * 36)
    # Manchas grandes.
    blotch = rng.normal(0, 1, (8, 8)).astype(np.float32)
    blotch = np.array(Image.fromarray(blotch).resize((size, size), Image.BICUBIC))
    shade = 1.0 + 0.035 * fibers + 0.03 * (corrugation - 0.5) + 0.05 * blotch
    img = np.clip(base[None, None, :] * shade[..., None], 0, 255).astype(np.uint8)
    return Image.fromarray(img, "RGB").filter(ImageFilter.GaussianBlur(0.6))


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    cardboard().save(OUT / "cardboard.png")
    print("ok cardboard.png")
