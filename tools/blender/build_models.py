"""Modela los 5 modelos de EL PAQUETE en Blender siguiendo referencias/modelos/.

Uso (Blender 4.x/5.x):
    blender --background --python tools/blender/build_models.py -- <carpeta_glb> <carpeta_blend>
o con el módulo bpy:
    python tools/blender/build_models.py <carpeta_glb> <carpeta_blend>

Reglas de las hojas: escala real en metros, origen en el suelo entre los pies, mirando a -Y,
pose en A (brazos a ~25°), materiales de color plano (Principled BSDF) con los nombres de
las fichas, 2.000-4.000 triángulos por personaje, gorra/gafas/boli como objetos aparte,
exportado a .glb (+Y arriba).
"""
import math
import sys
from pathlib import Path

import bpy  # noqa: I001 (bpy antes que bmesh: con el módulo pip, bmesh existe tras importar bpy)
import bmesh
from mathutils import Matrix, Vector

# ---------------------------------------------------------------------------
# Utilidades
# ---------------------------------------------------------------------------

PARTS: list = []


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    PARTS.clear()


def srgb_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def color(hex_code: str) -> tuple:
    h = hex_code.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return (srgb_to_linear(r), srgb_to_linear(g), srgb_to_linear(b), 1.0)


def mat(name: str, hex_code: str, rough: float = 0.75, metal: float = 0.0, emit: float = 0.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    col = color(hex_code)
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit > 0.0:
        bsdf.inputs["Emission Color"].default_value = col
        bsdf.inputs["Emission Strength"].default_value = emit
    m.diffuse_color = col
    return m


def _activate(obj) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def _finish(obj, material, smooth: bool):
    obj.data.materials.clear()
    obj.data.materials.append(material)
    for p in obj.data.polygons:
        p.use_smooth = smooth
    PARTS.append(obj)
    return obj


def _apply_scale(obj) -> None:
    _activate(obj)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)


def rad(v) -> tuple:
    return tuple(math.radians(a) for a in v)


def box(size, loc, material, rot=(0, 0, 0), bevel: float = 0.0, segments: int = 1):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rad(rot))
    obj = bpy.context.active_object
    obj.scale = size
    _apply_scale(obj)
    if bevel > 0.0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return _finish(obj, material, smooth=segments > 1)


def sphere(radius, loc, material, scale=(1, 1, 1), rot=(0, 0, 0), segments=12, rings=7, cut_below=None):
    """cut_below: borra la parte de la esfera por debajo de esa altura local (semiesfera)."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=radius, location=(0, 0, 0))
    obj = bpy.context.active_object
    if cut_below is not None:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < cut_below - 1e-4], context="VERTS")
        bm.to_mesh(obj.data)
        bm.free()
    obj.scale = scale
    obj.rotation_euler = rad(rot)
    obj.location = loc
    _apply_scale(obj)
    return _finish(obj, material, smooth=True)


def cylinder(radius, depth, loc, material, rot=(0, 0, 0), scale=(1, 1, 1), verts=12, radius_top=None, smooth=True):
    if radius_top is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=(0, 0, 0))
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=radius, radius2=radius_top, depth=depth, location=(0, 0, 0))
    obj = bpy.context.active_object
    obj.scale = scale
    obj.rotation_euler = rad(rot)
    obj.location = loc
    _apply_scale(obj)
    obj = _finish(obj, material, smooth)
    # Tapas planas aunque el lateral sea suave.
    for p in obj.data.polygons:
        if abs(p.normal.z) > 0.99 and len(p.vertices) > 4:
            p.use_smooth = False
    return obj


def limb(a, b, radius, material, verts=10, radius_end=None):
    """Cilindro (o cono) entre dos puntos."""
    a, b = Vector(a), Vector(b)
    d = b - a
    obj = cylinder(radius, d.length, (0, 0, 0), material, verts=verts, radius_top=radius_end)
    obj.rotation_euler = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_euler()
    obj.location = (a + b) / 2
    return obj


def torus(major, minor, loc, material, rot=(0, 0, 0), scale=(1, 1, 1), seg=16, minor_seg=5, keep=None):
    """keep: función (co) -> bool para quedarse solo con parte del toro (p. ej. media sonrisa)."""
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=seg,
                                     minor_segments=minor_seg, location=(0, 0, 0))
    obj = bpy.context.active_object
    if keep is not None:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep(v.co)], context="VERTS")
        bm.to_mesh(obj.data)
        bm.free()
    obj.scale = scale
    obj.rotation_euler = rad(rot)
    obj.location = loc
    _apply_scale(obj)
    return _finish(obj, material, smooth=True)


def flat_shape(points, depth, material, matrix=Matrix.Identity(4)):
    """Polígono plano (u, v) en el plano XZ, extruido hacia -Y `depth`. Luego se transforma."""
    mesh = bpy.data.meshes.new("shape")
    bm = bmesh.new()
    verts = [bm.verts.new((u, 0.0, v)) for u, v in points]
    face = bm.faces.new(verts)
    face.normal_update()  # Sin esto la triangulación no sabe qué esquinas son cóncavas.
    bmesh.ops.triangulate(bm, faces=[face], ngon_method="EAR_CLIP")
    res = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
    moved = [e for e in res["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=moved, vec=(0, -depth, 0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("shape", mesh)
    bpy.context.collection.objects.link(obj)
    obj.matrix_world = matrix
    return _finish(obj, material, smooth=False)


def text(body, size, loc, rot, material, extrude=0.003):
    bpy.ops.object.text_add(location=loc, rotation=rad(rot))
    obj = bpy.context.active_object
    obj.data.body = body
    obj.data.size = size
    obj.data.extrude = extrude
    obj.data.align_x = "CENTER"
    obj.data.align_y = "CENTER"
    obj.data.resolution_u = 2
    obj.data.space_line = 1.1
    _activate(obj)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.active_object
    return _finish(obj, material, smooth=False)


def on_face(objs, angle_deg: float) -> None:
    """Gira alrededor de Z piezas modeladas sobre la cara frontal (-Y) para llevarlas a otra cara."""
    rot = Matrix.Rotation(math.radians(angle_deg), 4, "Z")
    for o in objs:
        o.matrix_world = rot @ o.matrix_world


def join(parts, name: str, pivot=(0, 0, 0)):
    """Une piezas en un objeto. El origen queda en `pivot` (por defecto, el suelo)."""
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    obj.data.name = name
    bpy.context.scene.cursor.location = pivot
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    # La posición NO se aplica: así el origen (pivote) se queda donde lo hemos puesto.
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    # Cada pieza ya trae sus normales bien: recalcularlas en conjunto voltea las pegatinas finas.
    for p in list(PARTS):
        if p.name not in bpy.data.objects:
            PARTS.remove(p)
    return obj


def take_parts() -> list:
    """Devuelve las piezas creadas desde la última llamada y vacía la lista."""
    parts = list(PARTS)
    PARTS.clear()
    return parts


def triangles(obj) -> int:
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def bolt_points(s: float = 1.0) -> list:
    """Rayo de Envíos Rayo (centrado en 0,0, alto ~1 * s)."""
    pts = [(0.12, 0.5), (-0.28, -0.02), (-0.02, -0.02), (-0.14, -0.5), (0.3, 0.1), (0.04, 0.1), (0.2, 0.5)]
    return [(u * s, v * s) for u, v in pts]


def frame(loc, angle_z=0.0, rot_y=0.0) -> Matrix:
    return (Matrix.Translation(Vector(loc)) @ Matrix.Rotation(math.radians(angle_z), 4, "Z")
            @ Matrix.Rotation(math.radians(rot_y), 4, "Y"))


def arm(side: int, shoulder, upper: float, lower: float, sleeve_mat, skin_mat, hand_mat, sleeve_r: float,
        forearm_r: float, hand_r: float, cuff_mat=None, rolled: bool = False, angle: float = 25.0):
    """Brazo en pose A. side = +1 (izquierda del personaje, +X) o -1 (derecha, -X)."""
    a = math.radians(angle)
    d = Vector((side * math.sin(a), 0.0, -math.cos(a)))
    s = Vector(shoulder)
    elbow = s + d * upper
    wrist = elbow + d * lower
    sphere(sleeve_r * 1.08, s, sleeve_mat)
    if rolled:
        limb(s, elbow, sleeve_r, sleeve_mat)
        limb(elbow - d * 0.02, elbow + d * 0.035, sleeve_r * 1.12, cuff_mat or sleeve_mat)
        limb(elbow, wrist, forearm_r, skin_mat)
    else:
        limb(s, wrist - d * 0.02, sleeve_r, sleeve_mat, radius_end=sleeve_r * 1.15)
    hand = wrist + d * hand_r * 0.7
    sphere(hand_r, hand, hand_mat)
    return hand


# ---------------------------------------------------------------------------
# El Repartidor (1,75 m)
# ---------------------------------------------------------------------------

def build_repartidor():
    piel = mat("Piel", "#E2B48C", 0.65)
    uniforme = mat("Uniforme", "#3F5E8C", 0.8)
    pantalon = mat("Pantalon", "#24324A", 0.85)
    amarillo = mat("Amarillo", "#FFC83D", 0.55)
    guantes = mat("Visera_guantes", "#E0A92A", 0.6)
    botas = mat("Botas", "#1C1C20", 0.6)
    cuero = mat("Cuero", "#8A5A2B", 0.6)
    correa = mat("Correa", "#5A3A1E", 0.7)
    pelo = mat("Pelo", "#3B2A1E", 0.7)
    blanco = mat("Ojo_blanco", "#F5F5F0", 0.3)
    negro = mat("Ojo_negro", "#111111", 0.3)
    tirita = mat("Tirita", "#F2D7B6", 0.7)
    chapa = mat("Chapa", "#E8E8E8", 0.35, metal=0.6)

    # Piernas y botas: piezas aparte con el pivote en la cadera (para balancearlas al andar).
    limbs = []
    for x in (-0.1, 0.1):
        box((0.15, 0.28, 0.1), (x, -0.03, 0.05), botas, bevel=0.035, segments=2)
        box((0.16, 0.29, 0.03), (x, -0.03, 0.015), botas, bevel=0.01)  # suela gorda
        cylinder(0.082, 0.72, (x, 0, 0.45), pantalon)
        box((0.12, 0.04, 0.11), (x, -0.08, 0.42), botas, bevel=0.018, segments=2)  # rodilleras
        limbs.append(join(take_parts(), "PiernaIzq" if x > 0 else "PiernaDer", (x, 0, 0.8)))
    # Cadera, cinturón, hebilla.
    cylinder(0.2, 0.14, (0, 0, 0.84), pantalon, scale=(1, 0.7, 1))
    cylinder(0.205, 0.055, (0, 0, 0.9), botas, scale=(1, 0.71, 1))
    box((0.06, 0.02, 0.045), (0, -0.147, 0.9), amarillo, bevel=0.006)
    # Torso con franjas reflectantes.
    cylinder(0.21, 0.42, (0, 0, 1.13), uniforme, scale=(1, 0.68, 1))
    sphere(0.21, (0, 0, 1.33), uniforme, scale=(1.05, 0.7, 0.42))
    for z in (1.03, 1.13):
        cylinder(0.214, 0.042, (0, 0, z), amarillo, scale=(1, 0.69, 1))
    # Cuello de pico, chapa con el nombre (pecho derecho = -X).
    flat_shape([(-0.06, 0.0), (0.06, 0.0), (0.0, -0.08)], 0.01, piel, frame((0, -0.128, 1.4)))
    box((0.075, 0.012, 0.032), (-0.1, -0.145, 1.24), chapa, bevel=0.004)
    box((0.045, 0.004, 0.006), (-0.1, -0.152, 1.24), negro)
    # Rayo enorme en la espalda.
    on_face([flat_shape(bolt_points(0.3), 0.008, amarillo, frame((0, -0.142, 1.16)))], 180)
    # Bolsa de cuero cruzada: del hombro derecho (-X) a la cadera izquierda (+X).
    box((0.22, 0.09, 0.16), (0.16, -0.16, 0.9), cuero, bevel=0.02, segments=2)
    box((0.22, 0.095, 0.06), (0.16, -0.162, 0.96), correa, bevel=0.01)
    box((0.035, 0.012, 0.03), (0.16, -0.21, 0.94), amarillo, bevel=0.004)
    limb((-0.15, -0.15, 1.36), (0.12, -0.165, 0.97), 0.016, correa, verts=6)
    limb((-0.15, 0.15, 1.36), (0.2, 0.135, 0.98), 0.016, correa, verts=6)
    # Brazos en A con mangas remangadas y guantes: piezas aparte con el pivote en el hombro
    # (en el juego se estiran hacia el paquete y se balancean al andar).
    body_parts = take_parts()
    for side in (-1, 1):
        arm(side, (side * 0.245, 0, 1.3), 0.27, 0.25, uniforme, piel, guantes, 0.062, 0.048, 0.068,
            cuff_mat=uniforme, rolled=True)
        limbs.append(join(take_parts(), "BrazoIzq" if side > 0 else "BrazoDer", (side * 0.245, 0, 1.3)))
    PARTS.extend(body_parts)
    # Cuello y cabeza (1/4 de la altura con la gorra).
    cylinder(0.06, 0.1, (0, 0, 1.39), piel)
    sphere(0.19, (0, 0, 1.53), piel, scale=(1, 0.96, 1.05), segments=16, rings=10)
    sphere(0.188, (0, 0.035, 1.55), pelo, scale=(1.02, 0.96, 0.88), segments=16, rings=8)
    for side in (-1, 1):
        sphere(0.045, (side * 0.19, 0.0, 1.52), piel, scale=(0.5, 1, 1.25))
        box((0.022, 0.04, 0.07), (side * 0.183, -0.045, 1.535), pelo, bevel=0.008)  # patillas
        sphere(0.038, (side * 0.068, -0.158, 1.56), blanco, scale=(1, 0.7, 1.1))
        sphere(0.019, (side * 0.068, -0.188, 1.556), negro)
        box((0.058, 0.014, 0.012), (side * 0.07, -0.168, 1.62), pelo, rot=(0, side * -8, 0))
    sphere(0.055, (0, -0.2, 1.5), piel, scale=(1, 1, 0.9))  # narizota
    torus(0.045, 0.007, (0, -0.168, 1.465), negro, rot=(90, 0, 0), keep=lambda c: c.y < -0.012)  # sonrisa
    box((0.06, 0.012, 0.022), (0.105, -0.158, 1.47), tirita, rot=(0, -20, -30), bevel=0.004)
    body = join(take_parts(), "Repartidor")

    # Gorra (objeto aparte): cúpula, banda, visera, botón, rayo delante y cierre trasero.
    sphere(0.205, (0, 0, 1.585), amarillo, scale=(1, 1.02, 0.82), segments=16, rings=8, cut_below=0.0)
    cylinder(0.202, 0.035, (0, 0, 1.595), amarillo, scale=(1, 1.02, 1))
    box((0.3, 0.17, 0.018), (0, -0.25, 1.6), guantes, rot=(-8, 0, 0), bevel=0.04, segments=3)
    sphere(0.022, (0, 0, 1.745), guantes)
    flat_shape(bolt_points(0.09), 0.006, negro, frame((0, -0.185, 1.67)) @ Matrix.Rotation(math.radians(-25), 4, "X"))
    box((0.08, 0.02, 0.025), (0, 0.205, 1.62), guantes, bevel=0.006)
    cap = join(take_parts(), "Gorra")
    return [body, cap] + limbs


# ---------------------------------------------------------------------------
# El Paquete (cubo de 1,2 m)
# ---------------------------------------------------------------------------

def build_paquete():
    carton = mat("Carton", "#C98F4E", 0.9)
    carton_osc = mat("Carton_oscuro", "#9C6A35", 0.9)
    cinta = mat("Cinta", "#E8D5A8", 0.4)
    papel = mat("Papel", "#F5F2EA", 0.85)
    rojo = mat("Rojo_sello", "#C8312B", 0.7)
    negro = mat("Negro", "#1A1612", 0.7)
    agujero = mat("Asa", "#3A2614", 0.9)
    brillo = mat("Brillo_misterioso", "#7CF0FF", 0.3, emit=1.0)
    amarillo = mat("Amarillo", "#FFC83D", 0.55)
    cafe = mat("Cafe", "#7A4E26", 0.8)

    s = 1.2
    h = s / 2
    e = 0.004  # separación de las pegatinas sobre la cara
    # Caja con esquina abollada (frontal, arriba, a la derecha del que mira = +X).
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, h))
    cube = bpy.context.active_object
    cube.scale = (s, s, s)
    _apply_scale(cube)
    sub = cube.modifiers.new("Sub", "SUBSURF")
    sub.subdivision_type = "SIMPLE"
    sub.levels = 2
    bpy.ops.object.modifier_apply(modifier=sub.name)
    corner = Vector((h, -h, s))
    for v in cube.data.vertices:
        d = (v.co - corner).length
        if d < 0.42:
            v.co += (Vector((0, 0, h)) - v.co).normalized() * (0.42 - d) * 0.22
    bev = cube.modifiers.new("Bevel", "BEVEL")
    bev.width = 0.015
    bev.limit_method = "ANGLE"
    bpy.ops.object.modifier_apply(modifier=bev.name)
    _finish(cube, carton, smooth=False)

    # Cinta vertical en todas las caras (dos bandas que se cruzan arriba y abajo).
    box((0.2, s + 2 * e, s + 2 * e), (0, 0, h), cinta)
    box((s + 2 * e, 0.2, s + 2 * e), (0, 0, h), cinta)

    # FRENTE (-Y): etiqueta FRÁGIL con copa rota y flechas de "este lado arriba".
    front = []
    front.append(box((0.3, 0.008, 0.3), (-0.3, -h - e, 0.58), papel))
    front.append(text("FRÁGIL", 0.075, (-0.3, -h - e - 0.004, 0.5), (90, 0, 0), rojo))
    cup = [(-0.05, 0.08), (0.05, 0.08), (0.03, 0.0), (0.008, -0.01), (0.008, -0.06), (0.04, -0.07),
           (-0.04, -0.07), (-0.008, -0.06), (-0.008, -0.01), (-0.03, 0.0)]
    front.append(flat_shape(cup, 0.006, rojo, frame((-0.3, -h - e - 0.004, 0.64))))
    front.append(flat_shape([(0.0, 0.085), (0.008, 0.02), (-0.025, 0.035)], 0.004, papel, frame((-0.3, -h - e - 0.009, 0.64))))
    arrow = [(0.0, 0.09), (0.07, 0.0), (0.025, 0.0), (0.025, -0.08), (-0.025, -0.08), (-0.025, 0.0), (-0.07, 0.0)]
    front.append(flat_shape(arrow, 0.006, negro, frame((0.3, -h - e, 0.82))))
    front.append(flat_shape(arrow, 0.006, negro, frame((0.3, -h - e, 0.6))))

    # ESPALDA (+Y): etiqueta de envío al Sr. Gómez con código de barras y sello URGENTE.
    back = []
    back.append(box((0.4, 0.008, 0.52), (-0.3, -h - e, 0.5), papel))
    back.append(text("PARA:\nSr. Gómez\nÚltimo Refugio\nFin del Mapa", 0.052, (-0.3, -h - e - 0.004, 0.6), (90, 0, 0), negro))
    for i in range(14):
        w = 0.008 if i % 3 else 0.016
        back.append(box((w, 0.006, 0.09), (-0.44 + i * 0.021, -h - e - 0.004, 0.33), negro))
    back.append(text("URGENTE", 0.07, (0.3, -h - e - 0.004, 0.75), (90, 12, 0), rojo))
    back.append(box((0.34, 0.006, 0.12), (0.3, -h - e, 0.75), rojo, rot=(0, 12, 0)))
    back.append(box((0.32, 0.007, 0.1), (0.3, -h - e - 0.001, 0.75), carton, rot=(0, 12, 0)))
    on_face(back, 180)

    # Lados: asas recortadas (puntos de agarre del juego) a 0,85 m.
    for angle in (90, -90):
        on_face([box((0.3, 0.02, 0.08), (0, -h, 0.85), agujero, bevel=0.035, segments=3)], angle)

    # LADO IZQUIERDO (+X): grieta azul que brilla, pegatina del rayo y "?".
    left = []
    crack = [(0.0, 0.2), (0.05, 0.12), (-0.02, 0.05), (0.04, -0.03), (-0.03, -0.12), (0.01, -0.2),
             (-0.005, -0.2), (-0.045, -0.12), (0.025, -0.03), (-0.035, 0.05), (0.035, 0.12), (-0.015, 0.2)]
    left.append(flat_shape([(u * 1.4, v * 1.4) for u, v in crack], 0.006, brillo, frame((-0.3, -h - e, 0.5))))
    left.append(box((0.16, 0.008, 0.12), (0.25, -h - e, 0.6), amarillo, bevel=0.01))
    left.append(flat_shape(bolt_points(0.09), 0.005, negro, frame((0.25, -h - e - 0.004, 0.6))))
    left.append(text("?", 0.14, (0.25, -h - e - 0.002, 0.4), (90, 0, 0), brillo))
    on_face(left, 90)

    # LADO DERECHO (-X): sello NO ABRIR, mancha de café y una ">".
    right = []
    right.append(text("NO ABRIR", 0.06, (-0.27, -h - e - 0.004, 0.55), (90, -12, 0), negro))
    right.append(box((0.32, 0.006, 0.11), (-0.27, -h - e, 0.55), negro, rot=(0, -12, 0)))
    right.append(box((0.3, 0.007, 0.09), (-0.27, -h - e - 0.001, 0.55), carton, rot=(0, -12, 0)))
    right.append(torus(0.075, 0.012, (0.3, -h - e, 0.38), cafe, rot=(90, 0, 0), scale=(1, 1, 0.25)))
    right.append(flat_shape([(-0.03, 0.04), (0.035, 0.0), (-0.03, -0.04), (-0.03, -0.025), (0.01, 0.0), (-0.03, 0.025)],
                            0.005, cafe, frame((0.3, -h - e, 0.75))))
    on_face(right, -90)

    return [join(take_parts(), "Paquete")]


# ---------------------------------------------------------------------------
# La Carretilla (1,2 m de largo, 1,15 m de alto)
# ---------------------------------------------------------------------------

def build_carretilla():
    gris = mat("Gris", "#9A9CA3", 0.45, metal=0.4)
    amarillo = mat("Amarillo", "#FFC83D", 0.55)
    goma = mat("Goma", "#1F1F24", 0.8)
    buje = mat("Buje", "#B5B7BD", 0.35, metal=0.7)
    cinta = mat("Cinta_reparacion", "#C8C4BA", 0.6)
    rojo = mat("Catadioptrico", "#D02828", 0.25)
    negro = mat("Negro", "#1A1A1A", 0.6)
    agarre = mat("Cinta_agarre", "#3A3A40", 0.9)

    # Plataforma con franja amarilla. Delante = -Y; el asa va detrás (+Y).
    box((0.64, 1.2, 0.06), (0, 0, 0.23), gris, bevel=0.012)
    box((0.65, 1.21, 0.022), (0, 0, 0.205), amarillo)
    # Ruedas (4) con soportes.
    for x in (-0.25, 0.25):
        for y in (-0.47, 0.47):
            cylinder(0.09, 0.06, (x, y, 0.09), goma, rot=(0, 90, 0), verts=16)
            cylinder(0.035, 0.066, (x, y, 0.09), buje, rot=(0, 90, 0), verts=10)
            box((0.012, 0.05, 0.11), (x - 0.04, y, 0.15), gris)
            box((0.012, 0.05, 0.11), (x + 0.04, y, 0.15), gris)
            box((0.09, 0.06, 0.012), (x, y, 0.2), gris)
    # Rueda delantera izquierda (+X, -Y) reparada con cinta.
    box((0.068, 0.035, 0.19), (0.25, -0.47, 0.09), cinta, rot=(30, 0, 0))
    # Asa trasera: postes grises, barra amarilla con cinta de agarre y timbre de bici.
    for x in (-0.28, 0.28):
        cylinder(0.022, 0.86, (x, 0.57, 0.66), gris, verts=10)
    cylinder(0.032, 0.64, (0, 0.57, 1.09), amarillo, rot=(0, 90, 0), verts=12)
    for i in range(7):
        cylinder(0.034, 0.018, (-0.14 + i * 0.035, 0.57, 1.09), agarre, rot=(0, 90, 0), verts=12)
    sphere(0.032, (0.2, 0.57, 1.115), amarillo, cut_below=0.0)
    box((0.012, 0.03, 0.012), (0.2, 0.545, 1.12), buje)
    # Pegatina de Envíos Rayo en los lados.
    for angle in (90, -90):
        on_face([box((0.14, 0.008, 0.045), (-0.1, -0.325, 0.23), amarillo),
                 flat_shape(bolt_points(0.04), 0.004, negro, frame((-0.1, -0.33, 0.23)))], angle)
    # Catadióptricos rojos detrás.
    for x in (-0.24, 0.24):
        box((0.06, 0.012, 0.03), (x, 0.606, 0.23), rojo)
    return [join(take_parts(), "Carretilla")]


# ---------------------------------------------------------------------------
# El Jefe (1,80 m)
# ---------------------------------------------------------------------------

def build_jefe():
    piel = mat("Piel", "#E2B48C", 0.65)
    traje = mat("Traje", "#33333D", 0.7)
    solapa = mat("Solapa", "#26262E", 0.7)
    camisa = mat("Camisa", "#F2EFE8", 0.6)
    corbata = mat("Corbata", "#FFC83D", 0.45)
    pelo = mat("Pelo", "#2A1E16", 0.2)
    bigote = mat("Bigote", "#5A3A22", 0.8)
    zapatos = mat("Zapatos", "#111114", 0.12)
    oro = mat("Oro", "#D4A23A", 0.3, metal=1.0)
    cascos = mat("Cascos", "#5E6E4E", 0.6)
    gafas_m = mat("Gafas", "#0D0D10", 0.08)
    negro = mat("Botones", "#111111", 0.4)

    for x in (-0.11, 0.11):
        sphere(0.1, (x, -0.035, 0.05), zapatos, scale=(0.8, 1.45, 0.5))
        cylinder(0.098, 0.76, (x, 0, 0.47), traje)
    # Barriga y pecho.
    sphere(0.29, (0, -0.01, 1.05), traje, scale=(1.0, 0.8, 1.02), segments=16, rings=10)
    cylinder(0.28, 0.22, (0, 0, 1.33), traje, scale=(1, 0.72, 1))
    sphere(0.28, (0, 0, 1.43), traje, scale=(1.08, 0.74, 0.35))
    # Camisa, corbata, solapas, botones y pañuelo.
    sphere(1, (0, -0.19, 1.34), camisa, scale=(0.085, 0.03, 0.12))
    flat_shape([(-0.025, 0.0), (0.025, 0.0), (0.035, -0.17), (0.0, -0.22), (-0.035, -0.17)], 0.01, corbata,
               frame((0, -0.215, 1.42)) @ Matrix.Rotation(math.radians(-12), 4, "X"))
    for side in (-1, 1):
        limb((side * 0.09, -0.19, 1.45), (side * 0.02, -0.25, 1.2), 0.018, solapa, verts=6)
    for z in (1.08, 0.99):
        sphere(0.014, (0, -0.25, z), negro)
    flat_shape([(-0.04, 0.0), (0.04, 0.0), (0.0, -0.05)], 0.008, corbata, frame((0.15, -0.2, 1.34)))
    # Brazos con reloj de oro en la muñeca izquierda (+X).
    for side in (-1, 1):
        hand = arm(side, (side * 0.31, 0, 1.38), 0.3, 0.27, traje, piel, piel, 0.075, 0.07, 0.065)
        if side > 0:
            torus(0.055, 0.014, hand - Vector((side * 0.025, 0, -0.06)), oro, rot=(0, 25, 0))
    # Cuello, papada, cabeza.
    cylinder(0.08, 0.1, (0, 0, 1.47), piel)
    sphere(0.2, (0, 0, 1.6), piel, segments=16, rings=10)
    sphere(0.13, (0, -0.07, 1.47), piel, scale=(1.1, 0.95, 0.6))
    sphere(0.205, (0, 0.03, 1.655), pelo, scale=(1.0, 1.0, 0.82), segments=16, rings=8)
    for side in (-1, 1):
        sphere(0.045, (side * 0.2, 0.0, 1.6), piel, scale=(0.5, 1, 1.2))
        box((0.085, 0.022, 0.026), (side * 0.075, -0.18, 1.665), pelo, rot=(0, side * -10, 0), bevel=0.008)
        sphere(1, (side * 0.06, -0.19, 1.525), bigote, scale=(0.075, 0.032, 0.03), rot=(0, side * 15, 0))
    sphere(0.048, (0, -0.205, 1.575), piel)
    # Cascos de helicóptero colgados del cuello.
    torus(0.15, 0.016, (0, 0.0, 1.5), cascos, scale=(1, 0.8, 1), seg=16)
    for side in (-1, 1):
        cylinder(0.06, 0.055, (side * 0.15, -0.1, 1.47), cascos, rot=(0, 90, 0))
        cylinder(0.045, 0.06, (side * 0.15, -0.1, 1.47), solapa, rot=(0, 90, 0))
    body = join(take_parts(), "Jefe")

    # Gafas de sol (objeto aparte).
    for side in (-1, 1):
        box((0.09, 0.02, 0.05), (side * 0.07, -0.198, 1.615), gafas_m, bevel=0.012, segments=2)
        box((0.012, 0.18, 0.012), (side * 0.19, -0.1, 1.625), gafas_m)
    box((0.05, 0.015, 0.012), (0, -0.2, 1.63), gafas_m)
    glasses = join(take_parts(), "Gafas")
    return [body, glasses]


# ---------------------------------------------------------------------------
# Sr. Gómez (1,60 m, encorvado)
# ---------------------------------------------------------------------------

def build_gomez():
    piel = mat("Piel", "#E2B48C", 0.65)
    bata = mat("Bata", "#8E6AA0", 0.85)
    solapas = mat("Solapas", "#6E4E80", 0.85)
    pijama = mat("Pijama", "#CFC6D8", 0.8)
    raya = mat("Pijama_raya", "#A89EB8", 0.8)
    pelo = mat("Pelo_barba", "#F4F4F4", 0.9)
    zapatillas = mat("Zapatillas", "#FFC83D", 0.9)
    pompon = mat("Pompon", "#FFFFFF", 0.95)
    gafas_m = mat("Gafas", "#1A1A1A", 0.3)
    bordado = mat("Bordado", "#FFC83D", 0.6)
    madera = mat("Albaran_madera", "#B07A3A", 0.7)
    papel = mat("Papel", "#F8F5EC", 0.85)
    metal = mat("Pinza", "#9A9CA3", 0.4, metal=0.6)
    boli_b = mat("Boli", "#F2F2F2", 0.4)
    boli_r = mat("Boli_punta", "#D03030", 0.4)

    for x in (-0.09, 0.09):
        sphere(0.1, (x, -0.04, 0.045), zapatillas, scale=(0.78, 1.35, 0.45))
        sphere(0.032, (x, -0.15, 0.085), pompon)
        cylinder(0.068, 0.46, (x, 0, 0.29), pijama)
        for ang in (-40, 0, 40, 180):
            a = math.radians(ang - 90)
            box((0.012, 0.012, 0.44), (x + math.cos(a) * 0.068, math.sin(a) * 0.068, 0.29), raya)
    # Bata (cono) con hombros, cinturón con lazo, solapas y bolsillo.
    cylinder(0.27, 0.74, (0, 0, 0.86), bata, radius_top=0.2, scale=(1, 0.82, 1), verts=16)
    sphere(0.21, (0, -0.02, 1.22), bata, scale=(1.08, 0.82, 0.5))
    torus(0.235, 0.022, (0, 0, 0.88), solapas, scale=(1, 0.82, 1))
    sphere(0.035, (0, -0.2, 0.88), solapas)
    box((0.03, 0.012, 0.13), (-0.02, -0.205, 0.8), solapas, rot=(0, 10, 0))
    box((0.03, 0.012, 0.11), (0.025, -0.205, 0.81), solapas, rot=(0, -12, 0))
    for side in (-1, 1):
        limb((side * 0.12, -0.16, 1.27), (side * 0.03, -0.215, 0.92), 0.022, solapas, verts=6)
    box((0.08, 0.014, 0.08), (0.12, -0.185, 1.03), solapas, bevel=0.006)
    # La G bordada en la espalda.
    on_face([cylinder(0.075, 0.012, (0, -0.205, 1.05), solapas, rot=(90, 0, 0), verts=20),
             text("G", 0.11, (0, -0.214, 1.05), (90, 0, 0), bordado)], 180)
    # Brazos (bata) con puños anchos; manos.
    hands = {}
    for side in (-1, 1):
        hands[side] = arm(side, (side * 0.235, -0.02, 1.18), 0.25, 0.22, bata, piel, piel, 0.065, 0.06, 0.055,
                          angle=22)
    # Cabeza encorvada hacia delante.
    cylinder(0.055, 0.08, (0, -0.04, 1.27), piel, rot=(-20, 0, 0))
    sphere(0.17, (0, -0.07, 1.4), piel, segments=16, rings=10)
    torus(0.03, 0.008, (0, -0.07, 1.585), pelo, rot=(90, 0, 90), keep=lambda c: c.z > -0.01)  # rizo
    for side in (-1, 1):
        sphere(0.042, (side * 0.17, -0.06, 1.39), piel, scale=(0.5, 1, 1.2))
        sphere(0.065, (side * 0.155, -0.04, 1.43), pelo, scale=(0.7, 1.0, 0.85))
        sphere(1, (side * 0.06, -0.218, 1.465), pelo, scale=(0.055, 0.025, 0.022), rot=(0, side * -12, 0))
    sphere(0.045, (0, -0.25, 1.385), piel)
    sphere(1, (0, -0.215, 1.335), pelo, scale=(0.13, 0.065, 0.055))  # bigote
    sphere(1, (0, -0.19, 1.15), pelo, scale=(0.15, 0.085, 0.24), segments=14, rings=8)  # barba hasta la tripa
    body = join(take_parts(), "Gomez")

    # Gafas redondas (aparte).
    for side in (-1, 1):
        torus(0.042, 0.007, (side * 0.06, -0.226, 1.42), gafas_m, rot=(90, 0, 0), seg=16)
        box((0.008, 0.14, 0.008), (side * 0.155, -0.15, 1.425), gafas_m)
    box((0.04, 0.008, 0.008), (0, -0.228, 1.425), gafas_m)
    glasses = join(take_parts(), "Gafas")

    # Boli en la mano derecha (-X) y albarán en la izquierda (+X), aparte para animarlos.
    rh = hands[-1]
    limb(rh + Vector((0.0, -0.03, -0.06)), rh + Vector((-0.02, -0.06, 0.1)), 0.009, boli_b, verts=8)
    sphere(0.011, rh + Vector((-0.02, -0.06, 0.105)), boli_r)
    pen = join(take_parts(), "Boli")
    lh = hands[1]
    box((0.17, 0.014, 0.23), lh + Vector((0.04, -0.06, -0.03)), madera, rot=(0, -8, 0), bevel=0.008)
    box((0.14, 0.006, 0.18), lh + Vector((0.04, -0.07, -0.045)), papel, rot=(0, -8, 0))
    for i in range(4):
        box((0.09, 0.004, 0.008), lh + Vector((0.035 + i * 0.0015, -0.074, 0.0 - i * 0.03)), gafas_m, rot=(0, -8, 0))
    box((0.06, 0.02, 0.025), lh + Vector((0.035, -0.065, 0.08)), metal, rot=(0, -8, 0), bevel=0.005)
    clipboard = join(take_parts(), "Albaran")
    return [body, glasses, pen, clipboard]


# ---------------------------------------------------------------------------

MODELS = {
    "repartidor": build_repartidor,
    "paquete": build_paquete,
    "carretilla": build_carretilla,
    "jefe": build_jefe,
    "gomez": build_gomez,
}


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    glb_dir = Path(args[0]) if args else Path("assets/models")
    blend_dir = Path(args[1]) if len(args) > 1 else Path("arte/blender")
    only = args[2].split(",") if len(args) > 2 else list(MODELS)
    glb_dir.mkdir(parents=True, exist_ok=True)
    blend_dir.mkdir(parents=True, exist_ok=True)
    for name in only:
        reset_scene()
        objects = MODELS[name]()
        tris = sum(triangles(o) for o in objects)
        detail = ", ".join(f"{o.name} {triangles(o)}" for o in objects)
        print(f"{name}: {tris} triángulos ({detail})")
        bpy.ops.wm.save_as_mainfile(filepath=str((blend_dir / f"{name}.blend").resolve()))
        bpy.ops.export_scene.gltf(filepath=str((glb_dir / f"{name}.glb").resolve()), export_format="GLB",
                                  export_yup=True, export_apply=True)


if __name__ == "__main__":
    main()
