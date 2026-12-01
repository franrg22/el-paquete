"""Junta los renders de tools/render_models en una hoja por modelo (como las de referencia).

Uso: python3 tools/blender/contact_sheet.py <carpeta_renders> <carpeta_salida>
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

TITLES = {"repartidor": "El Repartidor", "paquete": "El Paquete", "carretilla": "La Carretilla",
          "jefe": "El Jefe", "gomez": "Sr. Gómez"}
VIEWS = [("frente", "FRENTE"), ("espalda", "ESPALDA"), ("izquierda", "LADO IZQUIERDO"),
         ("derecha", "LADO DERECHO"), ("tres_cuartos", "3/4")]


def font(size: int, bold: bool = False):
    for path in ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if bold else
                 "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"]:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def main() -> None:
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    tris = {}
    if len(sys.argv) > 3:
        for item in sys.argv[3].split(";"):
            if "=" in item:
                k, v = item.split("=", 1)
                tris[k] = v
    for name, title in TITLES.items():
        panels = [src / f"{name}_{v}.png" for v, _ in VIEWS]
        if not all(p.exists() for p in panels):
            continue
        pw, ph = 360, 450
        sheet = Image.new("RGB", (pw * 5 + 60, ph + 150), (23, 23, 27))
        d = ImageDraw.Draw(sheet)
        d.text((30, 22), "EL PAQUETE · MODELO 3D (Blender → Godot)", fill=(255, 200, 61), font=font(18, True))
        d.text((30, 50), title, fill=(242, 238, 230), font=font(44, True))
        if name in tris:
            d.text((pw * 5 + 30, 62), tris[name], fill=(170, 170, 180), font=font(18), anchor="ra")
        for i, (p, (_, label)) in enumerate(zip(panels, VIEWS)):
            img = Image.open(p).convert("RGB").resize((pw - 10, ph - 10), Image.LANCZOS)
            x = 30 + i * pw
            sheet.paste(img, (x, 120))
            d.text((x + (pw - 10) // 2, 132), label, fill=(220, 220, 225), font=font(16, True), anchor="ma")
        sheet.save(out / f"{name}.png")
        print("hoja", out / f"{name}.png")


if __name__ == "__main__":
    main()
