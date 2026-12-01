"""Kit de ciudad de EL PAQUETE (v6): edificios, vehículos, mobiliario urbano, escombros,
grúa, puente y muelle de entrega. Estilo low-poly cartoon de colores planos, como los
personajes (mismas reglas: metros reales, origen en el suelo, delante = -Y, .glb).

Uso:
    python tools/blender/build_city.py <carpeta_glb> <carpeta_blend> [modelo1,modelo2,...]
"""
import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_models as bm  # noqa: E402  (bpy se importa ahí)
from build_models import box, cylinder, flat_shape, frame, join, limb, mat, on_face, sphere, take_parts, text  # noqa: E402

import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

FACE_ANGLE = {"front": 0.0, "back": 180.0, "left": 90.0, "right": -90.0}

# Paleta común.
def M():
    return {
        "glass": mat("Cristal", "#25303A", 0.15),
        "glass_lit": mat("Ventana_luz", "#FFC46B", 0.4, emit=1.6),
        "glass_broken": mat("Cristal_roto", "#0B0C0E", 0.9),
        "frame": mat("Marco", "#E9E4D8", 0.6),
        "dark": mat("Oscuro", "#1D1D22", 0.8),
        "metal": mat("Metal", "#8E939A", 0.35, metal=0.6),
        "metal_dark": mat("Metal_oscuro", "#3A3D44", 0.5, metal=0.4),
        "concrete": mat("Hormigon", "#8A8680", 0.95),
        "concrete_dark": mat("Hormigon_oscuro", "#5E5A55", 0.95),
        "soot": mat("Hollin", "#3A2E26", 1.0),
        "yellow": mat("Amarillo", "#FFC83D", 0.55),
        "red": mat("Rojo", "#C23B30", 0.55),
        "white": mat("Blanco", "#F1EEE6", 0.6),
        "rubber": mat("Neumatico", "#18181B", 0.9),
        "rust": mat("Oxido", "#7A4A2A", 0.9),
        "wood": mat("Madera", "#8A6038", 0.85),
        "leaf": mat("Hoja", "#4E7A3A", 0.9),
        "leaf2": mat("Hoja_clara", "#6B9446", 0.9),
        "trunk": mat("Tronco", "#5C4028", 0.9),
        "water": mat("Agua", "#4FA6C4", 0.05, emit=0.15),
        "lamp": mat("Bombilla", "#FFE2A0", 0.3, emit=2.5),
        "red_light": mat("Luz_roja", "#FF3B2F", 0.3, emit=2.0),
    }


def face_objs(objs, face: str) -> None:
    on_face(objs, FACE_ANGLE[face])


# ---------------------------------------------------------------------------
# Edificios
# ---------------------------------------------------------------------------

def window(m, u: float, z: float, half: float, wall_accent, rng: random.Random, lit_chance: float,
           broken_chance: float, balcony: bool, shutter_chance: float = 0.25) -> list:
    """Ventana en la cara frontal (y = -half). Devuelve las piezas (para girarlas a su cara)."""
    y = -half
    parts = []
    roll = rng.random()
    glass = m["glass_broken"] if roll < broken_chance else (m["glass_lit"] if roll < broken_chance + lit_chance else m["glass"])
    parts.append(box((1.3, 0.12, 1.65), (u, y - 0.02, z), m["frame"]))
    parts.append(box((1.06, 0.12, 1.42), (u, y - 0.045, z + 0.02), glass))
    parts.append(box((1.0, 0.13, 0.05), (u, y - 0.05, z + 0.02), m["frame"]))  # travesaño
    parts.append(box((1.5, 0.28, 0.09), (u, y - 0.12, z - 0.86), m["frame"]))  # alféizar
    if rng.random() < shutter_chance:
        drop = rng.uniform(0.25, 0.9)
        parts.append(box((1.1, 0.14, drop), (u, y - 0.06, z + 0.73 - drop * 0.5), wall_accent))
    if balcony:
        parts.append(box((1.8, 0.85, 0.14), (u, y - 0.42, z - 0.92), m["concrete"]))
        parts.append(box((1.8, 0.05, 0.06), (u, y - 0.82, z - 0.05), m["metal_dark"]))
        for k in range(6):
            parts.append(box((0.04, 0.04, 0.8), (u - 0.85 + k * 0.34, y - 0.82, z - 0.45), m["metal_dark"]))
        parts.append(box((0.05, 0.8, 0.06), (u - 0.88, y - 0.42, z - 0.05), m["metal_dark"]))
        parts.append(box((0.05, 0.8, 0.06), (u + 0.88, y - 0.42, z - 0.05), m["metal_dark"]))
    return parts


def shop_front(m, w: float, half: float, ground_h: float, sign_text: str, sign_hex: str, awning_hex: str,
               rng: random.Random) -> list:
    y = -half
    parts = []
    sign_mat = mat("Rotulo_" + sign_hex.strip("#"), sign_hex, 0.5)
    awning = mat("Toldo_" + awning_hex.strip("#"), awning_hex, 0.8)
    # Escaparates entre pilares, puerta en medio.
    usable = w - 1.0
    panels = max(2, int(usable // 2.2))
    pw = usable / panels
    door = panels // 2
    for i in range(panels):
        u = -usable / 2 + pw * (i + 0.5)
        if i == door:
            parts.append(box((pw * 0.6, 0.14, 2.3), (u, y - 0.03, 1.15), m["dark"]))
            parts.append(box((pw * 0.7, 0.16, 0.12), (u, y - 0.04, 2.36), m["frame"]))
        else:
            broken = rng.random() < 0.35
            parts.append(box((pw * 0.84, 0.12, 2.0), (u, y - 0.03, 1.45), m["glass_broken"] if broken else m["glass"]))
        parts.append(box((0.22, 0.2, ground_h - 0.2), (-usable / 2 + pw * i, y - 0.05, (ground_h - 0.2) / 2), m["frame"]))
    parts.append(box((0.22, 0.2, ground_h - 0.2), (usable / 2, y - 0.05, (ground_h - 0.2) / 2), m["frame"]))
    # Toldo inclinado y rótulo con el nombre de la tienda.
    parts.append(box((usable, 1.2, 0.08), (0, y - 0.55, ground_h - 0.75), awning, rot=(-18, 0, 0)))
    parts.append(box((usable, 0.06, 0.25), (0, y - 1.12, ground_h - 0.98), awning))
    parts.append(box((min(usable, 0.9 * len(sign_text) * 0.42 + 1.0), 0.14, 0.62), (0, y - 0.07, ground_h - 0.08), sign_mat, bevel=0.03))
    if sign_text:
        parts.append(text(sign_text, 0.38, (0, y - 0.16, ground_h - 0.1), (90, 0, 0), m["white"], extrude=0.02))
    return parts


def building(name: str, w: float, d: float, floors: int, wall_hex: str, accent_hex: str, sign: str = "",
             sign_hex: str = "#2F6B4F", awning_hex: str = "#B23A2E", seed: int = 1, balconies: float = 0.0,
             sides: bool = False, damage: float = 0.0, lit: float = 0.12, office: bool = False,
             ground_h: float = 3.6, floor_h: float = 3.0, roof_items: bool = True, back: bool = True):
    rng = random.Random(seed)
    m = M()
    wall = mat("Pared_" + name, wall_hex, 0.92)
    accent = mat("Acento_" + name, accent_hex, 0.8)
    height = ground_h + floors * floor_h
    box((w, d, height), (0, 0, height / 2), wall)
    box((w + 0.1, d + 0.1, 0.55), (0, 0, 0.275), m["concrete_dark"])  # zócalo
    box((w + 0.4, d + 0.4, 0.4), (0, 0, height + 0.05), accent)  # cornisa
    box((w + 0.1, 0.25, 0.7), (0, -d / 2 + 0.05, height + 0.55), wall)  # pretil
    box((w + 0.1, 0.25, 0.7), (0, d / 2 - 0.05, height + 0.55), wall)
    box((0.25, d, 0.7), (-w / 2 + 0.05, 0, height + 0.55), wall)
    box((0.25, d, 0.7), (w / 2 - 0.05, 0, height + 0.55), wall)
    for f in range(floors):
        box((w + 0.12, d + 0.12, 0.14), (0, 0, ground_h + f * floor_h), accent)  # impostas

    faces = [("front", d / 2, w)]
    if back:
        faces.append(("back", d / 2, w))
    if sides:
        faces += [("left", w / 2, d), ("right", w / 2, d)]
    for face, half, span in faces:
        pieces = []
        cols = max(1, int((span - 1.2) // 2.5))
        step = (span - 1.2) / cols
        for f in range(floors):
            z = ground_h + f * floor_h + floor_h * 0.52
            for c in range(cols):
                u = -(span - 1.2) / 2 + step * (c + 0.5)
                if office:
                    pieces.append(box((step * 0.92, 0.1, floor_h * 0.62), (u, -half - 0.03, z), m["glass_lit"] if rng.random() < lit else m["glass"]))
                    continue
                pieces += window(m, u, z, half, accent, rng, lit, damage * 0.5,
                                 balcony=(face == "front" and f > 0 and rng.random() < balconies))
        if office:
            for f in range(floors):
                pieces.append(box((span + 0.02, 0.16, 0.35), (0, -half - 0.04, ground_h + f * floor_h + 0.1), m["metal"]))
        # Planta baja: tienda delante; portal o ventanas en el resto.
        if face == "front":
            pieces += shop_front(m, span, half, ground_h, sign, sign_hex, awning_hex, rng)
        else:
            pieces.append(box((1.4, 0.14, 2.4), (rng.uniform(-span / 4, span / 4), -half - 0.03, 1.2), m["dark"]))
        # Daños: manchas de hollín y grietas.
        for k in range(int(damage * 3)):
            u = rng.uniform(-span / 2 + 1, span / 2 - 1)
            z = rng.uniform(ground_h + 1.0, height - 1.0)
            r = rng.uniform(0.45, 0.8)
            blob = [(math.cos(a) * r * rng.uniform(0.6, 1.1), math.sin(a) * r * rng.uniform(0.5, 1.2)) for a in [i * math.tau / 9 for i in range(9)]]
            pieces.append(flat_shape(blob, 0.01, m["soot"], frame((u, -half - 0.1, z))))
            crack = []
            x0, z0 = 0.0, 0.0
            for s in range(6):
                x0 += rng.uniform(-0.35, 0.35)
                z0 -= rng.uniform(0.3, 0.5)
                crack.append((x0, z0))
            pts = [(x + 0.04, z) for x, z in crack] + [(x - 0.04, z) for x, z in reversed(crack)]
            pieces.append(flat_shape(pts, 0.01, m["dark"], frame((u + rng.uniform(-1, 1), -half - 0.1, z))))
        face_objs(pieces, face)

    if roof_items:
        tz = height + 0.25
        if rng.random() < 0.8:  # depósito de agua
            tx, ty = rng.uniform(-w / 4, w / 4), rng.uniform(-d / 4, d / 4)
            cylinder(0.75, 1.3, (tx, ty, tz + 1.35), m["rust"], verts=14)
            cylinder(0.8, 0.12, (tx, ty, tz + 2.05), m["metal_dark"], verts=14)
            for lx in (-0.45, 0.45):
                for ly in (-0.45, 0.45):
                    box((0.08, 0.08, 0.7), (tx + lx, ty + ly, tz + 0.35), m["metal_dark"])
        for k in range(rng.randint(1, 3)):  # aparatos de aire acondicionado
            ax, ay = rng.uniform(-w / 2 + 1, w / 2 - 1), rng.uniform(-d / 2 + 1, d / 2 - 1)
            box((0.9, 0.7, 0.6), (ax, ay, tz + 0.3), m["metal"], bevel=0.04)
            cylinder(0.26, 0.04, (ax, ay, tz + 0.62), m["dark"], verts=10)
        if rng.random() < 0.6:  # antena
            ax = rng.uniform(-w / 3, w / 3)
            cylinder(0.04, 2.6, (ax, d / 4, tz + 1.3), m["metal_dark"], verts=6)
            for k in range(3):
                box((0.9 - k * 0.2, 0.04, 0.04), (ax, d / 4, tz + 1.6 + k * 0.4), m["metal_dark"])
        if rng.random() < 0.5:  # chimenea
            box((0.6, 0.6, 1.3), (w / 2 - 0.8, -d / 2 + 0.9, tz + 0.65), wall)
    return [join(take_parts(), name)]


def BUILDINGS():
    return {
        "edificio_ladrillo": dict(w=10, d=9, floors=4, wall_hex="#9C4A36", accent_hex="#E5D7BE", sign="BAR PACO",
                                  sign_hex="#7A1F1A", awning_hex="#2E5E4E", seed=11, balconies=0.45, lit=0.15, damage=0.3),
        "edificio_crema": dict(w=12, d=10, floors=6, wall_hex="#D8C9A3", accent_hex="#8C6E4A", sign="FARMACIA",
                               sign_hex="#2F8F4E", awning_hex="#2F8F4E", seed=22, balconies=0.35, lit=0.1, damage=0.2),
        "edificio_azul": dict(w=9, d=9, floors=5, wall_hex="#4F7A86", accent_hex="#E9E4D8", sign="PANADERÍA",
                              sign_hex="#B5743A", awning_hex="#C98F4E", seed=33, balconies=0.3, lit=0.12, damage=0.4),
        "edificio_ocre": dict(w=11, d=10, floors=7, wall_hex="#C08A3E", accent_hex="#5A3A22", sign="ULTRAMARINOS",
                              sign_hex="#3F5E8C", awning_hex="#3F5E8C", seed=44, balconies=0.4, lit=0.08, damage=0.8),
        "edificio_oficinas": dict(w=12, d=11, floors=9, wall_hex="#8C9096", accent_hex="#5D6168", sign="OFICINAS",
                                  sign_hex="#25303A", awning_hex="#5D6168", seed=55, office=True, lit=0.25, damage=0.3),
        "edificio_rosa": dict(w=8, d=8, floors=3, wall_hex="#C98C80", accent_hex="#F1EEE6", sign="KIOSKO PEPA",
                              sign_hex="#C23B30", awning_hex="#F1EEE6", seed=66, balconies=0.6, lit=0.2, damage=0.1),
        "edificio_verde": dict(w=10, d=9, floors=5, wall_hex="#7D8F5E", accent_hex="#E9E4D8", sign="FERRETERÍA",
                               sign_hex="#C08A3E", awning_hex="#7A1F1A", seed=77, balconies=0.4, lit=0.1, damage=0.5),
        "edificio_esquina": dict(w=10, d=10, floors=6, wall_hex="#B8A27C", accent_hex="#6B4A33", sign="CAFÉ ESQUINA",
                                 sign_hex="#4A2E1E", awning_hex="#B23A2E", seed=88, balconies=0.5, sides=True, lit=0.14, damage=0.35),
    }


def build_edificio_cae():
    """El edificio estrecho que se derrumba y hace de puente. Ventanas en todas las caras
    (al caer, uno de sus lados es el suelo por el que se camina)."""
    return building("edificio_cae", w=5.0, d=5.0, floors=6, wall_hex="#A3866A", accent_hex="#E5D7BE", sign="",
                    seed=99, balconies=0.0, sides=True, lit=0.05, damage=0.9, ground_h=3.0, floor_h=3.0,
                    roof_items=False)


# ---------------------------------------------------------------------------
# Vehículos
# ---------------------------------------------------------------------------

def wheels(m, w: float, axle_y: list, r: float = 0.34, width: float = 0.26) -> None:
    for y in axle_y:
        for side in (-1, 1):
            cylinder(r, width, (side * (w / 2 - width / 2 + 0.03), y, r), m["rubber"], rot=(0, 90, 0), verts=14)
            cylinder(r * 0.55, width + 0.02, (side * (w / 2 - width / 2 + 0.03), y, r), m["metal"], rot=(0, 90, 0), verts=10)


def car(name: str, length: float, width: float, cabin_len: float, roof_h: float, seed: int, broken: bool):
    rng = random.Random(seed)
    m = M()
    body = mat("Carroceria", "#3F5E8C", 0.35, metal=0.3)
    glass = m["glass_broken"] if broken else m["glass"]
    box((width, length, 0.6), (0, 0, 0.62), body, bevel=0.12, segments=2)
    box((width * 0.9, cabin_len, roof_h), (0, length * 0.06, 0.92 + roof_h / 2), body, bevel=0.1, segments=2)
    # Cristales: parabrisas, luneta y laterales.
    box((width * 0.8, 0.08, roof_h * 0.8), (0, length * 0.06 - cabin_len / 2 - 0.02, 0.92 + roof_h / 2), glass, rot=(-25, 0, 0))
    box((width * 0.8, 0.08, roof_h * 0.75), (0, length * 0.06 + cabin_len / 2 + 0.02, 0.92 + roof_h / 2), glass, rot=(25, 0, 0))
    for side in (-1, 1):
        box((0.06, cabin_len * 0.86, roof_h * 0.68), (side * width * 0.455, length * 0.06, 0.94 + roof_h / 2), glass)
        box((0.12, 0.18, 0.1), (side * width * 0.52, length * 0.06 - cabin_len / 2 + 0.2, 1.0), body)  # retrovisor
    # Paragolpes, faros, pilotos, matrícula.
    box((width + 0.04, 0.2, 0.25), (0, -length / 2, 0.45), m["dark"], bevel=0.05)
    box((width + 0.04, 0.2, 0.25), (0, length / 2, 0.45), m["dark"], bevel=0.05)
    for side in (-1, 1):
        box((0.32, 0.06, 0.16), (side * width * 0.33, -length / 2 - 0.04, 0.72), m["lamp"] if not broken else m["white"])
        box((0.3, 0.06, 0.14), (side * width * 0.34, length / 2 + 0.04, 0.72), m["red_light"])
    box((0.5, 0.04, 0.12), (0, -length / 2 - 0.11, 0.45), m["white"])
    box((0.5, 0.04, 0.12), (0, length / 2 + 0.11, 0.45), m["white"])
    wheels(m, width, [-length * 0.32, length * 0.32])
    if broken and rng.random() < 0.8:
        box((0.7, 0.5, 0.06), (rng.uniform(-0.3, 0.3), length * 0.06, 0.93 + roof_h), m["rust"])
    return [join(take_parts(), name)]


def build_furgoneta():
    """La furgoneta de Envíos Rayo (punto de salida)."""
    m = M()
    body = mat("Carroceria_rayo", "#FFC83D", 0.45, metal=0.1)
    blue = mat("Azul_rayo", "#24324A", 0.6)
    L, W = 5.2, 2.05
    box((W, L - 1.4, 2.2), (0, 0.7, 1.45), body, bevel=0.08, segments=2)  # caja de carga
    box((W, 1.5, 1.35), (0, -L / 2 + 0.75, 1.0), body, bevel=0.15, segments=2)  # cabina
    box((W * 0.86, 0.1, 0.7), (0, -L / 2 + 0.05, 1.35), m["glass"], rot=(-30, 0, 0))
    for side in (-1, 1):
        box((0.06, 0.8, 0.5), (side * W * 0.5, -L / 2 + 0.75, 1.35), m["glass"])
        box((0.04, L - 1.4, 0.35), (side * (W / 2 + 0.01), 0.7, 1.0), blue)  # franja
        on_face([text("ENVÍOS RAYO", 0.42, (0.7, -(W / 2 + 0.03), 1.75), (90, 0, 0), blue, extrude=0.02),
                 flat_shape(bm.bolt_points(0.7), 0.02, blue, frame((-1.35, -(W / 2 + 0.03), 1.75)))],
                90 if side > 0 else -90)
    box((W + 0.04, 0.22, 0.3), (0, -L / 2, 0.45), m["dark"], bevel=0.05)
    box((W * 0.9, 0.05, 1.9), (0, L / 2 + 0.68, 1.45), body)  # puertas traseras
    box((0.04, 0.06, 1.9), (0, L / 2 + 0.72, 1.45), m["dark"])
    for side in (-1, 1):
        box((0.3, 0.06, 0.16), (side * W * 0.34, -L / 2 - 0.04, 0.75), m["lamp"])
        box((0.2, 0.06, 0.3), (side * W * 0.42, L / 2 + 0.73, 0.75), m["red_light"])
    wheels(m, W, [-L * 0.33, L * 0.3], r=0.38)
    return [join(take_parts(), "furgoneta_rayo")]


def build_autobus():
    m = M()
    red = mat("Carroceria_bus", "#C23B30", 0.5, metal=0.1)
    L, W, H = 11.0, 2.55, 3.0
    box((W, L, H - 0.4), (0, 0, 0.4 + (H - 0.4) / 2), red, bevel=0.15, segments=2)
    box((W + 0.02, L - 0.4, 0.9), (0, 0, 1.0), m["white"])  # franja baja
    for side in (-1, 1):
        for k in range(7):
            box((0.06, 1.25, 1.0), (side * (W / 2 + 0.01), -L / 2 + 1.6 + k * 1.35, 2.15), m["glass_broken"] if k % 3 == 1 else m["glass"])
    box((W * 0.9, 0.08, 1.4), (0, -L / 2 - 0.02, 2.0), m["glass"])
    box((W * 0.7, 0.06, 0.35), (0, -L / 2 - 0.03, 2.85), m["dark"])
    text("CENTRO", 0.26, (0, -L / 2 - 0.07, 2.86), (90, 0, 0), m["lamp"], extrude=0.01)
    box((W + 0.04, 0.22, 0.35), (0, -L / 2, 0.55), m["dark"])
    wheels(m, W, [-L * 0.33, L * 0.3], r=0.48, width=0.3)
    return [join(take_parts(), "autobus")]


def build_camion():
    m = M()
    cab = mat("Carroceria_camion", "#3F8C5E", 0.5)
    trailer = mat("Remolque", "#B5B7BD", 0.7, metal=0.2)
    box((2.4, 2.2, 2.4), (0, -3.4, 1.7), cab, bevel=0.12, segments=2)
    box((2.1, 0.08, 1.0), (0, -4.5, 2.1), M()["glass"], rot=(-8, 0, 0))
    box((2.5, 6.2, 2.8), (0, 0.9, 2.0), trailer, bevel=0.05)
    for k in range(10):
        box((0.04, 0.05, 2.6), (1.26, -2.0 + k * 0.62, 2.0), m["metal"])
        box((0.04, 0.05, 2.6), (-1.26, -2.0 + k * 0.62, 2.0), m["metal"])
    box((2.5, 0.06, 0.6), (0, 4.02, 1.0), m["rust"])
    wheels(m, 2.4, [-3.4, 2.4, 3.4], r=0.5, width=0.3)
    return [join(take_parts(), "camion")]


# ---------------------------------------------------------------------------
# Mobiliario urbano
# ---------------------------------------------------------------------------

def build_farola():
    m = M()
    pole = mat("Farola", "#2E3B35", 0.5, metal=0.4)
    cylinder(0.18, 0.4, (0, 0, 0.2), pole, verts=10)
    cylinder(0.08, 5.0, (0, 0, 2.6), pole, verts=8, radius_top=0.06)
    limb((0, 0, 5.0), (0, -1.1, 5.35), 0.05, pole, verts=6)
    box((0.42, 0.62, 0.18), (0, -1.25, 5.3), pole, bevel=0.04)
    box((0.32, 0.5, 0.06), (0, -1.25, 5.19), m["lamp"])
    return [join(take_parts(), "farola")]


def build_semaforo():
    m = M()
    pole = mat("Semaforo", "#3A3D44", 0.5, metal=0.4)
    cylinder(0.08, 3.2, (0, 0, 1.6), pole, verts=8)
    box((0.36, 0.3, 1.05), (0, -0.12, 3.55), pole, bevel=0.04)
    for i, light in enumerate([m["red_light"], m["dark"], m["dark"]]):
        cylinder(0.11, 0.06, (0, -0.29, 3.88 - i * 0.33), light, rot=(90, 0, 0), verts=12)
        box((0.26, 0.14, 0.04), (0, -0.33, 3.98 - i * 0.33), pole)
    return [join(take_parts(), "semaforo")]


def build_banco():
    m = M()
    for k in range(3):
        box((1.8, 0.14, 0.05), (0, -0.2 + k * 0.17, 0.45), m["wood"], bevel=0.01)
    for k in range(2):
        box((1.8, 0.05, 0.12), (0, 0.24, 0.7 + k * 0.17), m["wood"], rot=(10, 0, 0), bevel=0.01)
    for x in (-0.75, 0.75):
        box((0.06, 0.5, 0.42), (x, 0.0, 0.21), m["metal_dark"])
        box((0.06, 0.06, 0.45), (x, 0.24, 0.68), m["metal_dark"])
    return [join(take_parts(), "banco")]


def build_papelera():
    m = M()
    bin_mat = mat("Papelera", "#2F6B4F", 0.6)
    cylinder(0.26, 0.8, (0, 0, 0.5), bin_mat, verts=12, radius_top=0.3)
    cylinder(0.31, 0.06, (0, 0, 0.92), m["metal_dark"], verts=12)
    cylinder(0.05, 0.5, (0, 0.32, 0.25), m["metal_dark"], verts=6)
    return [join(take_parts(), "papelera")]


def build_boca_incendios():
    m = M()
    cylinder(0.14, 0.7, (0, 0, 0.35), m["red"], verts=12)
    sphere(0.15, (0, 0, 0.72), m["red"], cut_below=0.0)
    cylinder(0.18, 0.08, (0, 0, 0.62), m["red"], verts=12)
    for a in (0, 180):
        on_face([cylinder(0.06, 0.12, (0, -0.18, 0.45), m["metal"], rot=(90, 0, 0), verts=8)], a)
    return [join(take_parts(), "boca_incendios")]


def build_cono():
    m = M()
    orange = mat("Naranja", "#F07A28", 0.6)
    box((0.42, 0.42, 0.05), (0, 0, 0.025), orange)
    cylinder(0.17, 0.66, (0, 0, 0.38), orange, verts=12, radius_top=0.035)
    cylinder(0.12, 0.1, (0, 0, 0.42), m["white"], verts=12, radius_top=0.1)
    return [join(take_parts(), "cono")]


def build_valla():
    m = M()
    for x in (-0.95, 0.95):
        limb((x, -0.25, 0), (x, 0, 1.0), 0.03, m["metal_dark"], verts=6)
        limb((x, 0.25, 0), (x, 0, 1.0), 0.03, m["metal_dark"], verts=6)
    for k in range(5):
        box((0.4, 0.05, 0.25), (-0.8 + k * 0.4, 0, 0.82), m["red"] if k % 2 == 0 else m["white"])
    return [join(take_parts(), "valla")]


def build_contenedor():
    m = M()
    green = mat("Contenedor", "#3E6B48", 0.7)
    box((1.8, 1.1, 1.2), (0, 0, 0.75), green, bevel=0.05)
    box((1.85, 1.15, 0.08), (0, 0.05, 1.4), m["dark"], rot=(-6, 0, 0))
    wheels(m, 1.6, [-0.35, 0.35], r=0.1, width=0.08)
    return [join(take_parts(), "contenedor")]


def build_quiosco():
    m = M()
    green = mat("Quiosco", "#2F6B4F", 0.6)
    box((2.4, 1.8, 2.3), (0, 0, 1.15), green, bevel=0.05)
    box((2.9, 2.3, 0.15), (0, 0, 2.4), green)
    box((2.1, 0.1, 0.9), (0, -0.92, 1.4), m["glass"])
    box((2.3, 0.5, 0.08), (0, -1.1, 0.9), m["wood"])
    for k in range(5):
        box((0.3, 0.04, 0.4), (-0.8 + k * 0.4, -1.12, 1.15), mat("Revista%d" % k, ["#C23B30", "#FFC83D", "#4F7A86", "#F1EEE6", "#7D8F5E"][k], 0.7))
    box((1.4, 0.08, 0.35), (0, -0.95, 2.1), m["yellow"])
    text("PRENSA", 0.22, (0, -1.0, 2.1), (90, 0, 0), m["dark"], extrude=0.01)
    return [join(take_parts(), "quiosco")]


def build_arbol():
    m = M()
    cylinder(0.18, 2.4, (0, 0, 1.2), m["trunk"], verts=8, radius_top=0.13)
    for (x, y, z, r, leaf) in [(0, 0, 3.1, 1.25, m["leaf"]), (0.5, 0.3, 2.7, 0.9, m["leaf2"]),
                               (-0.5, -0.2, 2.8, 0.85, m["leaf"]), (0.1, -0.4, 3.6, 0.8, m["leaf2"])]:
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=r, location=(x, y, z))
        o = bpy.context.active_object
        bm._finish(o, leaf, smooth=False)
    # Alcorque.
    box((1.4, 1.4, 0.1), (0, 0, 0.05), m["concrete_dark"])
    return [join(take_parts(), "arbol")]


def build_fuente():
    m = M()
    stone = mat("Piedra", "#B8AE9C", 0.9)
    cylinder(2.6, 0.6, (0, 0, 0.3), stone, verts=20)
    cylinder(2.3, 0.62, (0, 0, 0.32), m["water"], verts=20)
    cylinder(0.45, 1.6, (0, 0, 0.9), stone, verts=12)
    cylinder(1.0, 0.25, (0, 0, 1.7), stone, verts=16)
    cylinder(0.85, 0.27, (0, 0, 1.71), m["water"], verts=16)
    cylinder(0.18, 0.9, (0, 0, 2.2), stone, verts=8)
    sphere(0.3, (0, 0, 2.7), stone)
    return [join(take_parts(), "fuente")]


def build_parada_bus():
    m = M()
    for x in (-1.6, 1.6):
        box((0.08, 0.08, 2.5), (x, 0.4, 1.25), m["metal_dark"])
    box((3.5, 1.4, 0.1), (0, 0, 2.55), m["metal_dark"])
    box((3.2, 0.05, 1.8), (0, 0.45, 1.35), m["glass"])
    box((0.05, 1.0, 1.8), (1.6, 0.0, 1.35), m["glass"])
    box((2.4, 0.4, 0.06), (0, 0.2, 0.5), m["wood"])
    box((1.0, 0.06, 1.4), (-1.0, 0.43, 1.4), m["yellow"])
    return [join(take_parts(), "parada_bus")]


def build_senal_stop():
    m = M()
    cylinder(0.04, 2.3, (0, 0, 1.15), m["metal"], verts=6)
    pts = [(math.cos(math.tau * i / 8 + math.pi / 8) * 0.36, math.sin(math.tau * i / 8 + math.pi / 8) * 0.36) for i in range(8)]
    flat_shape(pts, 0.03, m["red"], frame((0, -0.05, 2.35)))
    text("STOP", 0.2, (0, -0.09, 2.35), (90, 0, 0), m["white"], extrude=0.005)
    return [join(take_parts(), "senal_stop")]


# ---------------------------------------------------------------------------
# Escombros, losas, estructuras
# ---------------------------------------------------------------------------

def rubble_chunk(radius: float, loc, rng: random.Random, material) -> None:
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=radius, location=(0, 0, 0))
    o = bpy.context.active_object
    for v in o.data.vertices:
        v.co *= rng.uniform(0.7, 1.25)
    o.scale = (1.0, rng.uniform(0.8, 1.2), rng.uniform(0.55, 0.85))
    o.rotation_euler = (rng.uniform(0, 3), rng.uniform(0, 3), rng.uniform(0, 3))
    o.location = loc
    bm._apply_scale(o)
    bm._finish(o, material, smooth=False)


def build_escombro(name: str, seed: int, size: float):
    rng = random.Random(seed)
    m = M()
    rubble_chunk(size, (0, 0, size * 0.6), rng, m["concrete"])
    for k in range(rng.randint(2, 4)):
        a = Vector((rng.uniform(-size, size), rng.uniform(-size, size), size * 0.8))
        limb(a, a + Vector((rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), rng.uniform(0.3, 0.8))), 0.025, m["rust"], verts=5)
    return [join(take_parts(), name)]


def build_pila_escombros():
    rng = random.Random(7)
    m = M()
    for k in range(14):
        r = rng.uniform(0.3, 0.8)
        rubble_chunk(r, (rng.uniform(-1.6, 1.6), rng.uniform(-1.2, 1.2), r * 0.4 + rng.uniform(0, 0.4)), rng,
                     m["concrete"] if k % 3 else m["concrete_dark"])
    for k in range(3):
        box((rng.uniform(1.5, 2.6), 0.18, 0.12), (rng.uniform(-1, 1), rng.uniform(-0.8, 0.8), 0.5 + k * 0.2), m["rust"], rot=(0, rng.uniform(-20, 20), rng.uniform(0, 180)))
    return [join(take_parts(), "pila_escombros")]


def build_losa():
    """Losa de acera de 2 × 2 m (suelo que se hunde): 4 baldosas y bordillo."""
    m = M()
    tile = mat("Baldosa", "#A9A49B", 0.9)
    joint = mat("Junta", "#6E6A63", 0.95)
    box((2.0, 2.0, 0.25), (0, 0, -0.125), joint)
    for i in range(2):
        for j in range(2):
            box((0.96, 0.96, 0.27), (-0.5 + i * 1.0, -0.5 + j * 1.0, -0.13), tile, bevel=0.02)
    # Grietas de aviso.
    flat_shape([(-0.7, 0.02), (-0.2, -0.03), (0.3, 0.04), (0.75, -0.02), (0.75, -0.06), (0.3, 0.0), (-0.2, -0.07), (-0.7, -0.02)],
               0.005, M()["dark"], Matrix.Translation((0, 0, 0.012)) @ Matrix.Rotation(math.radians(90), 4, "X"))
    return [join(take_parts(), "losa")]


def build_grua():
    """Grúa torre (sujeta la plataforma que se balancea). Torre de 24 m y pluma de 18 m."""
    m = M()
    y = m["yellow"]
    s = 1.2
    H = 24.0
    for x in (-s / 2, s / 2):
        for yy in (-s / 2, s / 2):
            box((0.12, 0.12, H), (x, yy, H / 2), y)
    for k in range(int(H / 1.5)):
        z = k * 1.5 + 0.75
        for (a, b) in [((-s / 2, -s / 2), (s / 2, -s / 2)), ((s / 2, -s / 2), (s / 2, s / 2)), ((s / 2, s / 2), (-s / 2, s / 2)), ((-s / 2, s / 2), (-s / 2, -s / 2))]:
            limb((a[0], a[1], z - 0.75), (b[0], b[1], z + 0.75), 0.03, y, verts=4)
    box((1.6, 1.6, 0.6), (0, 0, H + 0.3), y)
    box((1.3, 1.6, 1.4), (0, -0.9, H + 1.0), m["white"], bevel=0.05)  # cabina
    box((1.1, 0.05, 0.7), (0, -1.72, H + 1.1), m["glass"])
    # Pluma (hacia -Y) y contrapluma con contrapeso.
    L = 18.0
    for x in (-0.4, 0.4):
        box((0.1, L, 0.1), (x, -L / 2, H + 0.7), y)
    box((0.1, L, 0.1), (0, -L / 2, H + 1.5), y)
    for k in range(int(L / 1.5)):
        yy = -k * 1.5
        limb((-0.4, yy, H + 0.7), (0, yy - 0.75, H + 1.5), 0.03, y, verts=4)
        limb((0.4, yy, H + 0.7), (0, yy - 0.75, H + 1.5), 0.03, y, verts=4)
    box((0.8, 6.0, 0.4), (0, 3.0, H + 0.7), y)
    box((1.4, 1.6, 1.6), (0, 5.2, H + 0.2), m["concrete_dark"])
    limb((0, 0, H + 3.2), (0, -L, H + 1.5), 0.03, m["metal_dark"], verts=4)
    limb((0, 0, H + 3.2), (0, 5.5, H + 1.0), 0.03, m["metal_dark"], verts=4)
    box((0.3, 0.3, 2.6), (0, 0, H + 1.9), y)
    # Base de hormigón.
    box((3.0, 3.0, 0.6), (0, 0, 0.3), m["concrete_dark"])
    return [join(take_parts(), "grua")]


def build_plataforma():
    """Plataforma colgante de 4 × 4 m (origen en su suelo, centro)."""
    m = M()
    box((4.0, 4.0, 0.25), (0, 0, -0.125), m["metal_dark"], bevel=0.03)
    for i in range(10):  # chapa estriada
        box((3.8, 0.06, 0.03), (0, -1.8 + i * 0.4, 0.01), m["metal"])
    for side in range(4):  # borde amarillo y negro de peligro
        pieces = []
        for k in range(8):
            pieces.append(box((0.5, 0.12, 0.12), (-1.75 + k * 0.5, -1.94, 0.05), m["yellow"] if k % 2 == 0 else m["dark"]))
        on_face(pieces, side * 90)
    for x in (-1.85, 1.85):
        for yy in (-1.85, 1.85):
            box((0.12, 0.12, 0.3), (x, yy, 0.15), m["metal_dark"])
    return [join(take_parts(), "plataforma")]


def build_barandilla():
    """Barandilla de puente de 4 m."""
    m = M()
    rail = mat("Barandilla", "#4F6B7A", 0.5, metal=0.5)
    box((4.0, 0.08, 0.08), (0, 0, 1.05), rail)
    box((4.0, 0.06, 0.06), (0, 0, 0.55), rail)
    for k in range(5):
        box((0.1, 0.1, 1.1), (-2.0 + k * 1.0, 0, 0.55), rail)
    return [join(take_parts(), "barandilla")]


def build_viga_puente():
    """Celosía lateral de puente de hierro (tramo de 10 m, 3 m de alto)."""
    m = M()
    iron = mat("Hierro_puente", "#4F6B7A", 0.55, metal=0.5)
    box((0.3, 10.0, 0.4), (0, 0, 0.2), iron)
    box((0.3, 10.0, 0.4), (0, 0, 3.0), iron)
    for k in range(6):
        y0 = -5.0 + k * 2.0
        box((0.25, 0.3, 2.8), (0, y0, 1.6), iron)
        if k < 5:
            limb((0, y0, 0.3), (0, y0 + 2.0, 2.9), 0.1, iron, verts=4)
    for k in range(20):
        sphere(0.06, (-0.16, -4.8 + k * 0.5, 0.2), m["metal_dark"], segments=6, rings=3)
    return [join(take_parts(), "viga_puente")]


def build_muelle():
    """Punto de relevo de Envíos Rayo: nave con persiana, cartel y muelle de carga.
    El muelle está a ras de suelo (rampa delante) para que entre la carretilla."""
    m = M()
    wall = mat("Nave", "#B5B7BD", 0.8, metal=0.2)
    blue = mat("Azul_rayo", "#24324A", 0.6)
    W, D, H = 12.0, 8.0, 6.0
    box((W, D, H), (0, D / 2 + 1.0, H / 2), wall)
    for k in range(24):
        box((0.06, 0.05, H), (-W / 2 + 0.25 + k * 0.5, 0.97, H / 2), m["metal"])
    box((5.0, 0.2, 3.6), (0, 0.9, 1.8), m["metal_dark"])  # persiana
    for k in range(12):
        box((4.9, 0.22, 0.05), (0, 0.88, 0.2 + k * 0.3), m["metal"])
    box((W + 0.4, 1.4, 0.15), (0, 0.4, 4.2), blue)  # marquesina
    box((8.0, 0.25, 1.2), (0, 0.85, 5.1), m["yellow"])
    text("ENVÍOS RAYO", 0.62, (0.6, 0.7, 5.15), (90, 0, 0), blue, extrude=0.03)
    flat_shape(bm.bolt_points(1.0), 0.03, blue, frame((-3.2, 0.7, 5.1)))
    box((3.0, 0.2, 0.6), (4.0, 0.85, 3.9), blue)
    text("PUNTO DE RELEVO", 0.2, (4.0, 0.72, 3.9), (90, 0, 0), m["white"], extrude=0.01)
    for x in (-2.8, 2.8):  # topes de goma del muelle
        box((0.3, 0.25, 0.5), (x, 0.82, 0.6), m["rubber"])
    return [join(take_parts(), "muelle")]


# ---------------------------------------------------------------------------

def MODELS():
    models = {name: (lambda name=name, kw=kw: building(name, **kw)) for name, kw in BUILDINGS().items()}
    models.update({
        "edificio_cae": build_edificio_cae,
        "coche_berlina": lambda: car("coche_berlina", 4.4, 1.85, 2.2, 0.55, 1, False),
        "coche_berlina_roto": lambda: car("coche_berlina_roto", 4.4, 1.85, 2.2, 0.55, 2, True),
        "coche_utilitario": lambda: car("coche_utilitario", 3.7, 1.7, 2.0, 0.6, 3, False),
        "coche_utilitario_roto": lambda: car("coche_utilitario_roto", 3.7, 1.7, 2.0, 0.6, 4, True),
        "furgoneta_rayo": build_furgoneta,
        "autobus": build_autobus,
        "camion": build_camion,
        "farola": build_farola,
        "semaforo": build_semaforo,
        "banco": build_banco,
        "papelera": build_papelera,
        "boca_incendios": build_boca_incendios,
        "cono": build_cono,
        "valla": build_valla,
        "contenedor": build_contenedor,
        "quiosco": build_quiosco,
        "arbol": build_arbol,
        "fuente": build_fuente,
        "parada_bus": build_parada_bus,
        "senal_stop": build_senal_stop,
        "escombro_a": lambda: build_escombro("escombro_a", 1, 0.6),
        "escombro_b": lambda: build_escombro("escombro_b", 2, 0.9),
        "escombro_c": lambda: build_escombro("escombro_c", 3, 0.45),
        "pila_escombros": build_pila_escombros,
        "losa": build_losa,
        "grua": build_grua,
        "plataforma": build_plataforma,
        "barandilla": build_barandilla,
        "viga_puente": build_viga_puente,
        "muelle": build_muelle,
    })
    return models


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    glb_dir = Path(args[0]) if args else Path("assets/models/city")
    blend_dir = Path(args[1]) if len(args) > 1 else Path("arte/blender/city")
    models = MODELS()
    only = args[2].split(",") if len(args) > 2 else list(models)
    glb_dir.mkdir(parents=True, exist_ok=True)
    blend_dir.mkdir(parents=True, exist_ok=True)
    for name in only:
        bm.reset_scene()
        objects = models[name]()
        tris = sum(bm.triangles(o) for o in objects)
        dims = objects[0].dimensions
        print(f"{name}: {tris} triángulos, {dims.x:.1f} × {dims.y:.1f} × {dims.z:.1f} m")
        bpy.ops.wm.save_as_mainfile(filepath=str((blend_dir / f"{name}.blend").resolve()))
        bpy.ops.export_scene.gltf(filepath=str((glb_dir / f"{name}.glb").resolve()), export_format="GLB",
                                  export_yup=True, export_apply=True)


if __name__ == "__main__":
    main()
