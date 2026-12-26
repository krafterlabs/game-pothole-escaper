"""Builds every 3D model. Run: python tools/make_models.py (needs the `bpy` package)."""
import functools
import math
import random
import sys
from pathlib import Path

import bpy

import modelkit
import scenery_models
import vehicle_models

OUT = Path(__file__).resolve().parent.parent / "game" / "models"
MATERIALS = {}


def srgb(c):
    return ((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92


def mat(hexcode, rough=0.75, metal=0.0, glow=0.0, kind=None):
    if kind is None:
        kind = "glow" if glow else "metal" if metal >= 0.7 else "rubber" if rough >= 0.95 else "paint" if rough <= 0.45 else "plain"
    key = (hexcode, rough, metal, glow, kind)
    if key not in MATERIALS:
        m = bpy.data.materials.new(f"{kind}_{hexcode}_{len(MATERIALS)}")
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        rgb = [srgb(int(hexcode[i:i + 2], 16) / 255) for i in (0, 2, 4)]
        b.inputs["Base Color"].default_value = (*rgb, 1)
        b.inputs["Roughness"].default_value = rough
        b.inputs["Metallic"].default_value = metal
        if glow:
            b.inputs["Emission Color"].default_value = (*rgb, 1)
            b.inputs["Emission Strength"].default_value = glow
        MATERIALS[key] = m
    return MATERIALS[key]


def finish(obj, material, bevel=0.0):
    obj.data.materials.append(material)
    if bevel:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
    return obj


def box(size, loc, material, bevel=0.03, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(o, material, bevel)


def cyl(radius, depth, loc, material, verts=20, rot=(0, 0, 0), top=None, bevel=0.0):
    if top is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=radius, radius2=top, depth=depth, location=loc, rotation=rot)
    return finish(bpy.context.object, material, bevel)


def ball(radius, loc, material, detail=2, scale=(1, 1, 1), jitter=0.0):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=detail, radius=radius, location=loc)
    o = bpy.context.object
    for v in o.data.vertices:
        v.co *= 1 + random.uniform(-jitter, jitter)
    o.scale = scale
    return finish(o, material)


def ring(major, minor, loc, material, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, location=loc, rotation=rot)
    return finish(bpy.context.object, material)


def polygon(points, z, material):
    mesh = bpy.data.meshes.new("poly")
    mesh.from_pydata([(x, y, z) for x, y in points], [], [list(range(len(points)))])
    o = bpy.data.objects.new("poly", mesh)
    bpy.context.collection.objects.link(o)
    return finish(o, material)


def slab(points, depth, material, bevel=0.0, y=0.0):
    """An outline [(x, z), ...] facing the camera, given thickness."""
    n = len(points)
    verts = [(x, y + side * depth / 2, z) for side in (-1, 1) for x, z in points]
    faces = [list(range(n)), list(range(n, 2 * n))]
    faces += [[i, (i + 1) % n, (i + 1) % n + n, i + n] for i in range(n)]
    return modelkit.add_mesh("slab", verts, faces, material, bevel)


def arc(radius, start, end, steps, cz=0.0):
    angles = [math.radians(start + (end - start) * i / steps) for i in range(steps + 1)]
    return [(radius * math.cos(a), cz + radius * math.sin(a)) for a in angles]


def star(outer, inner):
    return [((outer if i % 2 == 0 else inner) * math.sin(i * math.pi / 5),
             (outer if i % 2 == 0 else inner) * math.cos(i * math.pi / 5)) for i in range(10)]


def disc(x, y, z, radius):
    """A struck coin: face, raised rim and a star on both sides."""
    face = (math.pi / 2, 0, 0)
    cyl(radius, 0.09, (x, y, z), mat("ffc81e", 0.4, 0.15), 24, face, bevel=0.015)
    bpy.ops.mesh.primitive_torus_add(major_radius=radius * 0.93, minor_radius=radius * 0.1,
                                     major_segments=24, minor_segments=6, location=(x, y, z), rotation=face)
    finish(bpy.context.object, mat("ffdb4d", 0.3, 0.4, 1.1))
    for side in (-1, 1):
        points = [(x + px, z + pz) for px, pz in star(radius * 0.55, radius * 0.23)]
        slab(points, 0.03, mat("ffe58a", 0.2, 0.6, 1.1), y=y + side * 0.055)


def wheel(x, y, radius, width):
    side = (0, math.pi / 2, 0)
    cyl(radius, width, (x, y, radius), mat("15151a", 0.95), rot=side, bevel=0.07)
    cyl(radius * 0.58, width + 0.02, (x, y, radius), mat("c9ccd1", 0.3, 0.9), rot=side)
    cyl(radius * 0.18, width + 0.07, (x, y, radius), mat("3a3d44", 0.4, 0.7), rot=side)


# Blender is Z-up. A nose pointing to +Y becomes Godot's forward (-Z).
def barricade():
    steel, yellow, black = mat("7c828c", 0.45, 0.8), mat("ffcc00", 0.5), mat("17171a", 0.7)
    for x in (-0.72, 0.72):
        cyl(0.055, 1.2, (x, 0, 0.6), steel, 10)
        box((0.14, 0.7, 0.08), (x, 0, 0.04), steel, 0.02)
        ball(0.09, (x, 0, 1.27), mat("ff5a1f", 0.3, 0.0, 2.2))
    for z in (0.62, 1.04):
        box((1.62, 0.09, 0.27), (0, 0, z), yellow, 0.02)
        for i in range(5):
            box((0.13, 0.11, 0.3), (-0.64 + i * 0.32, 0, z), black, 0.0, (0, math.radians(35), 0))


def pothole():
    """A broken crater: lifted asphalt rim, earth walls, muddy water and cracks running out."""
    random.seed(4)
    spokes = 26
    wobble = [random.uniform(0.82, 1.18) for _ in range(spokes)]

    def ring_points(radius, z, jitter):
        return [(math.cos(i * math.tau / spokes) * radius * wobble[i] * random.uniform(1 - jitter, 1 + jitter),
                 math.sin(i * math.tau / spokes) * radius * wobble[i] * random.uniform(1 - jitter, 1 + jitter),
                 z * random.uniform(0.6, 1.4)) for i in range(spokes)]

    # the road is flat, so depth is faked: a raised rim around darker and darker rings
    rings = [ring_points(1.02, 0.004, 0.08), ring_points(0.84, 0.085, 0.07), ring_points(0.72, 0.05, 0.06),
             ring_points(0.62, 0.022, 0.08), ring_points(0.48, 0.016, 0.1)]
    shades = [mat("3a3b40", 0.95), mat("6e6a66", 0.9), mat("7a5a3c", 0.95), mat("2b1f17", 0.95)]
    for (outer, inner), shade in zip(zip(rings, rings[1:]), shades):
        for i in range(spokes):
            j = (i + 1) % spokes
            modelkit.add_mesh("crater", [outer[i], outer[j], inner[j], inner[i]], [[0, 1, 2, 3]], shade)
    # a painted warning round the lip, which glows so the hole shows after dark
    modelkit.tube(rings[1], 0.035, mat("ffa21c", 0.8, 0.0, 1.2), closed=True)
    modelkit.add_mesh("water", rings[-1], [list(range(spokes))], mat("5a6f7d", 0.02, 0.65))
    for i in range(0, spokes, 3):
        x, y, _ = rings[0][i]
        points, reach = [(x * 0.95, y * 0.95, 0.008)], 1.0
        for _ in range(3):
            reach += random.uniform(0.12, 0.24)
            points.append((x * reach + random.uniform(-0.08, 0.08), y * reach + random.uniform(-0.08, 0.08), 0.008))
        modelkit.tube(points, 0.012, mat("15151a", 0.95))
    for _ in range(26):
        a, r = random.uniform(0, math.tau), random.uniform(0.86, 1.3)
        ball(random.uniform(0.03, 0.095), (math.cos(a) * r, math.sin(a) * r, 0.03),
             mat("4a4b52", 0.95), 1, (1, 1, 0.6), 0.35)


def coin():
    disc(0, 0, 0, 0.42)


def stall():
    wood, cloth = mat("8a5a33", 0.9, kind="bark"), ("d62828", "fff8e7")
    box((0.8, 1.5, 0.85), (0, 0, 0.45), mat("1f7a8c", 0.6), 0.05)
    box((0.92, 1.62, 0.08), (0, 0, 0.91), wood, 0.02)
    for x in (-0.38, 0.38):
        for y in (-0.73, 0.73):
            cyl(0.04, 1.9, (x, y, 0.95), wood, 8)
    for i in range(8):
        box((1.15, 0.22, 0.06), (0.06, -0.77 + i * 0.22, 1.98), mat(cloth[i % 2], 0.8), 0.02, (0, math.radians(10), 0))
    cyl(0.17, 0.26, (0.05, -0.4, 1.08), mat("c9ccd1", 0.25, 1.0), 16, bevel=0.04)
    for i in range(4):
        cyl(0.055, 0.14, (0.2, 0.1 + i * 0.16, 1.02), mat("8fd3ff", 0.08, 0.4), 10, top=0.07)
    ball(0.16, (-0.2, 0.35, 1.45), mat("b9784f", 0.7))
    box((0.3, 0.4, 0.5), (-0.22, 0.35, 1.12), mat("3f6fb5", 0.8), 0.1)


def billboard():
    steel = mat("5b626d", 0.4, 0.8)
    for y in (-1.0, 1.0):
        cyl(0.07, 2.6, (0, y, 1.3), steel, 10)
    box((0.12, 3.0, 1.5), (0, 0, 3.1), mat("0b6e4f", 0.5), 0.03)
    box((0.14, 3.12, 0.08), (0, 0, 3.89), mat("fff8e7", 0.6), 0.02)
    box((0.14, 3.12, 0.08), (0, 0, 2.31), mat("fff8e7", 0.6), 0.02)


def milestone():
    box((0.3, 0.55, 0.55), (0, 0, 0.28), mat("f4f1e8", 0.8, kind="plaster"), 0.04)
    cyl(0.275, 0.3, (0, 0, 0.56), mat("ffc400", 0.6), 20, (0, math.pi / 2, 0), bevel=0.02)


def scooter():
    body, black = mat("2c7da0", 0.3, 0.2), mat("15151a", 0.9)
    wheel(0, 0.52, 0.22, 0.12)
    wheel(0, -0.5, 0.22, 0.12)
    box((0.36, 0.62, 0.34), (0, -0.35, 0.52), body, 0.14)
    box((0.3, 0.5, 0.08), (0, 0.05, 0.36), body, 0.03)
    box((0.3, 0.16, 0.68), (0, 0.42, 0.62), body, 0.07, (math.radians(14), 0, 0))
    box((0.26, 0.56, 0.11), (0, -0.3, 0.76), black, 0.05)
    box((0.62, 0.05, 0.05), (0, 0.33, 1.02), black, 0.02)
    ball(0.07, (0, 0.43, 0.98), mat("fff3c0", 0.2, 0.0, 1.5))


def lamp():
    pole = mat("39414d", 0.4, 0.8)
    cyl(0.07, 3.6, (0, 0, 1.8), pole, 10, top=0.045)
    cyl(0.16, 0.25, (0, 0, 0.12), pole, 10)
    box((0.9, 0.07, 0.07), (0.42, 0, 3.6), pole, 0.02)
    box((0.34, 0.2, 0.12), (0.88, 0, 3.55), pole, 0.04)
    box((0.26, 0.15, 0.04), (0.88, 0, 3.47), mat("fff0c2", 0.2, 0.0, 3.0), 0.0)


MODELS = {
    "rickshaw": lambda: vehicle_models.rickshaw(mat), "barricade": barricade, "pothole": pothole, "coin": coin,
    "lamp": lamp, "stall": stall,
    "billboard": billboard, "milestone": milestone, "scooter": scooter,
}


def cone():
    cyl(0.28, 0.75, (0, 0, 0.42), mat("ff6a00", 0.45), 16, top=0.04)
    ring(0.17, 0.03, (0, 0, 0.45), mat("fff8e7", 0.4))
    box((0.6, 0.6, 0.08), (0, 0, 0.04), mat("1b1d22", 0.9), 0.02)


def signal():
    steel = mat("39414d", 0.4, 0.8)
    for x in (-4.0, 4.0):
        cyl(0.09, 4.4, (x, 0, 2.2), steel, 10)
    box((8.1, 0.14, 0.14), (0, 0, 4.4), steel, 0.02)
    for x in (-2.2, 0, 2.2):
        box((0.36, 0.3, 0.9), (x, 0, 3.9), mat("15151a", 0.6), 0.06)


def gate():
    # one lane of a closed level crossing: a striped boom with a skirt, on two posts
    red, white, black = mat("d62828", 0.6), mat("fff8e7", 0.6), mat("1b1d22", 0.9)
    for x in (-1.02, 1.02):
        box((0.16, 0.5, 1.2), (x, 0, 0.6), black, 0.03)
        ball(0.09, (x, 0, 1.3), mat("ff2418", 0.3, 0.0, 2.0))
    for i in range(6):
        box((0.34, 0.14, 0.2), (-0.85 + i * 0.34, 0, 1.0), red if i % 2 == 0 else white, 0.02)
        box((0.05, 0.05, 0.55), (-0.85 + i * 0.34, 0, 0.62), red, 0.01)
    box((2.0, 0.06, 0.07), (0, 0, 0.36), white, 0.01)


def wagon():
    # a goods wagon seen side on: it lies across the road, one lane wide
    body, dark, steel = mat("8c3b2a", 0.6, 0.2), mat("26262c", 0.9), mat("5b626d", 0.4, 0.8)
    box((2.05, 1.7, 1.9), (0, 0, 1.6), body, 0.08)
    box((2.12, 1.8, 0.14), (0, 0, 2.6), dark, 0.05)
    for x in (-0.68, -0.23, 0.23, 0.68):
        box((0.09, 1.78, 1.8), (x, 0, 1.6), body, 0.02)
    box((2.15, 1.5, 0.2), (0, 0, 0.55), dark, 0.04)
    for x in (-0.65, 0.65):
        for y in (-0.72, 0.72):
            cyl(0.27, 0.1, (x, y, 0.3), steel, 16, (math.pi / 2, 0, 0), bevel=0.02)
    box((0.22, 0.25, 0.14), (1.1, 0, 0.6), steel, 0.02)


# a glow below 1 is imported as 1 (the strength moves into the glow colour, which look.gd does not read)
def pickup(colour, shape):
    ring(0.56, 0.028, (0, 0, 0), mat(colour, 0.2, 0.3, 0.7), (math.pi / 2, 0, 0))
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        ball(0.055, (0.56 * math.cos(a), 0, 0.56 * math.sin(a)), mat("fff8e7", 0.2, 0.0, 0.5), 1)
    shape(mat(colour, 0.18, 0.55, 0.3))


def magnet_shape(m):
    steel = mat("dfe3e8", 0.18, 0.95)
    horseshoe = arc(0.33, 0, 180, 14, 0.02) + [(-0.33, -0.18), (-0.14, -0.18)] + arc(0.14, 180, 0, 10, 0.02) + [(0.14, -0.18), (0.33, -0.18)]
    slab(horseshoe, 0.18, m, 0.035)
    for x in (-0.235, 0.235):
        box((0.19, 0.18, 0.14), (x, 0, -0.255), steel, 0.03)
    for x, z, t in ((-0.3, -0.42, 30), (0.0, -0.43, 0), (0.3, -0.42, -30)):
        box((0.035, 0.035, 0.11), (x, 0, z), mat("bfe9ff", 0.2, 0.0, 0.9), 0.0, (0, math.radians(t), 0))


def shield_shape(m):
    outline = [(-0.32, 0.3), (0, 0.38), (0.32, 0.3), (0.3, -0.02), (0.18, -0.25), (0, -0.38), (-0.18, -0.25), (-0.3, -0.02)]
    slab(outline, 0.1, mat("e9eef5", 0.18, 0.95), 0.03)
    slab([(x * 0.78, z * 0.78 + 0.01) for x, z in outline], 0.15, m, 0.03)
    slab(star(0.14, 0.06), 0.2, mat("fff8e7", 0.2, 0.3, 0.6))


def bolt_shape(m):
    bolt = [(0.06, 0.42), (-0.24, -0.05), (-0.03, -0.05), (-0.09, -0.42), (0.25, 0.09), (0.03, 0.09), (0.19, 0.42)]
    slab([(x * 1.1, z * 1.05) for x, z in bolt], 0.09, mat("c25a00", 0.3, 0.6), 0.015)
    slab(bolt, 0.16, m, 0.035)


def double_shape(m):
    disc(-0.12, 0.06, 0.09, 0.24)
    disc(0.12, -0.08, -0.09, 0.24)


def hop_shape(m):
    for z in (0.02, 0.24):
        slab([(-0.27, z - 0.04), (0, z + 0.17), (0.27, z - 0.04), (0.27, z - 0.17), (0, z + 0.04), (-0.27, z - 0.17)], 0.12, m, 0.025)
    for z, r in ((-0.24, 0.17), (-0.33, 0.17), (-0.42, 0.17)):
        ring(r, 0.028, (0, 0, z), mat("dfe3e8", 0.18, 0.95))


def shack():
    random.seed(21)
    walls = ("3f88a8", "b5654a", "8f9a6a", "c9a15c")
    for i, y in enumerate((-0.8, 0.75)):
        h = random.uniform(1.4, 2.0)
        box((1.9, 1.45, h), (0, y, h / 2), mat(walls[i], 0.9, kind="plaster"), 0.03)
        box((2.2, 1.62, 0.07), (0.1, y, h + 0.08), mat("8b9097", 0.5, 0.75), 0.01, (0, math.radians(7), 0))
        box((0.05, 0.45, 0.9), (0.96, y - 0.3, 0.45), mat("26313d", 0.6), 0.0)
        box((0.05, 0.4, 0.36), (0.96, y + 0.35, 1.0), mat("ffd98a", 0.3, 0.0, 0.6), 0.0)
        box((0.5, 0.5, 0.3), (-0.2, y, h + 0.3), mat(walls[(i + 2) % 4], 0.8), 0.06)
    cyl(0.3, 0.5, (-0.5, -0.8, 2.45), mat("1f5bbf", 0.5), 12, bevel=0.04)
    box((0.03, 2.9, 0.02), (1.15, 0, 1.75), mat("1b1d22", 0.8), 0.0)
    for k in range(6):
        box((0.02, 0.26, 0.34), (1.15, -1.1 + k * 0.42, 1.56), mat(random.choice(("e8407a", "ffc400", "2a9d8f", "f4f1e8")), 0.8), 0.0)


def heritage():
    stone, pale = mat("b5573a", 0.85, kind="plaster"), mat("ecd9b8", 0.8, kind="plaster")
    box((2.2, 3.6, 3.2), (0, 0, 1.6), stone, 0.05)
    box((2.4, 3.8, 0.2), (0, 0, 3.28), pale, 0.03)
    for y in (-1.2, 0, 1.2):
        box((0.08, 0.7, 1.0), (1.12, y, 0.55), mat("3a2418", 0.8), 0.02)
        cyl(0.35, 0.08, (1.12, y, 1.05), mat("3a2418", 0.8), 20, (0, math.pi / 2, 0))
        box((0.08, 0.5, 0.7), (1.12, y, 2.3), mat("52708f", 0.12, 0.6), 0.02)
        ring(0.3, 0.05, (1.13, y, 2.62), pale, (0, math.pi / 2, 0))
    for y in (-1.45, 1.45):
        cyl(0.34, 0.6, (0, y, 3.65), pale, 10)
        ball(0.42, (0, y, 4.05), pale, 3, (1, 1, 0.9))
        cyl(0.04, 0.35, (0, y, 4.55), mat("c9a227", 0.3, 0.9), 8, top=0.0)


def arch():
    stone = mat("d8b98a", 0.85, kind="plaster")
    for x in (-3.0, 3.0):
        box((2.4, 2.4, 7.0), (x, 0, 3.5), stone, 0.08)
    box((8.4, 2.4, 2.0), (0, 0, 8.0), stone, 0.08)
    ring(1.8, 0.35, (0, 0, 6.6), stone, (math.pi / 2, 0, 0))
    box((9.0, 2.8, 0.35), (0, 0, 9.15), stone, 0.05)
    box((5.0, 2.0, 0.9), (0, 0, 9.75), stone, 0.08)


# name -> AO texture size: things seen close up get more pixels
AO_SIZE = {"slab_tower": 256, "round_tower": 256, "stepped_tower": 256, "rickshaw": 1024, "erickshaw": 1024, "car": 1024, "bike": 1024, "truck": 1024, "carrier": 1024, "taxi": 1024, "police": 1024, "vip": 1024, "coin": 128, "pothole": 256}


def export(name, build):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATERIALS.clear()
    build()
    parts = modelkit.assemble()
    modelkit.bake_ao(parts, OUT / "ao" / f"{name}.png", AO_SIZE.get(name, 512))
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_image_format="NONE")


for _name in ("tree", "palm", "gulmohar", "slab_tower", "round_tower", "stepped_tower"):
    MODELS[_name] = functools.partial(getattr(scenery_models, _name), mat)
for _name, *_args in (("building_a", 3.6, 2.4, 3, "e8a15c", "fff1d6", "d9402f", 1, "शर्मा स्वीट्स"),
                      ("building_b", 2.8, 2.2, 2, "6fb7c9", "f5f0e6", "f0b429", 2, "CHAI POINT"),
                      ("building_c", 4.2, 2.6, 4, "d96c75", "ffe3c2", "2c8c7c", 3, "गुप्ता जनरल स्टोर"),
                      ("building_d", 3.0, 2.0, 1, "c9bf9a", "8c6a4a", "3f6fb5", 4, "मोबाइल रिपेयर"),
                      ("building_e", 3.4, 2.4, 4, "4f9d8f", "fff4dc", "e76f51", 7, "बुक डिपो"),
                      ("building_f", 3.2, 2.2, 2, "c4744f", "f7e1b5", "2a9d8f", 8, "JUICE CORNER")):
    MODELS[_name] = functools.partial(scenery_models.building, mat, *_args)
for _name in ("erickshaw", "car", "bike", "truck", "taxi", "police", "vip", "carrier"):
    MODELS[_name] = functools.partial(getattr(vehicle_models, _name), mat)

MODELS.update({
    "cone": cone, "gate": gate, "wagon": wagon, "signal": signal, "shack": shack, "heritage": heritage, "arch": arch,
    "magnet": lambda: pickup("e63946", magnet_shape), "shield": lambda: pickup("2a9dff", shield_shape),
    "nitro": lambda: pickup("ffd000", bolt_shape), "double": lambda: pickup("ffae00", double_shape),
    "autohop": lambda: pickup("3ddc84", hop_shape),
})


if __name__ == "__main__":
    # python tools/make_models.py [name ...]
    for name in sys.argv[1:] or MODELS:
        export(name, MODELS[name])
