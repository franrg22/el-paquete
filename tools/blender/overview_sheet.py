"""Hoja resumen: la vista 3/4 de cada modelo en una cuadrícula con su nombre.
Uso: python3 tools/blender/overview_sheet.py <carpeta_renders> <salida.png> [titulo]"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

src, out = Path(sys.argv[1]), Path(sys.argv[2])
title = sys.argv[3] if len(sys.argv) > 3 else "Kit de ciudad"
imgs = sorted(src.glob("*_tres_cuartos.png"))
cols, cw, ch = 6, 300, 375
rows = (len(imgs) + cols - 1) // cols
sheet = Image.new("RGB", (cols * cw + 40, rows * (ch + 30) + 110), (23, 23, 27))
d = ImageDraw.Draw(sheet)
bold = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 40)
small = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 17)
d.text((20, 25), title, fill=(242, 238, 230), font=bold)
for i, f in enumerate(imgs):
    x, y = 20 + (i % cols) * cw, 90 + (i // cols) * (ch + 30)
    sheet.paste(Image.open(f).convert("RGB").resize((cw - 10, ch - 10)), (x, y))
    d.text((x + 5, y + ch - 5), f.name.replace("_tres_cuartos.png", ""), fill=(255, 200, 61), font=small)
sheet.save(out)
print("hoja", out, len(imgs))
