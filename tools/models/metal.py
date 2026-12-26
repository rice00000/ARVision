"""Builds the workshop's clockwork in Blender, and the little picture of a room its metal reflects:

    blender --background --factory-startup --python-exit-code 1 --python tools/models/metal.py

entry/assets/gear.glb (parts that turn: Carrier with Planet1-3, Sun), socket.glb, cog.glb and metal_room.png. In metres.
A colour's alpha says how metallic it is; entry/fx/metal.gdshader draws them all with one texture read and no lights.
Each part is one mesh: the gear is six draws, not one for every tooth.
"""

import math
from pathlib import Path
import sys

import bmesh
import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from clay import join, linear, modify, paint, rounded, solid, turned

OUT = Path(__file__).resolve().parents[2] / "entry" / "assets"

BRASS = (*linear("f0bf55")[:3], 1.0)
STEEL = (*linear("cfd6dc")[:3], 1.0)
SAGE = (*linear("5f8a6c")[:3], 0.0)
DARK = (*linear("14171a")[:3], 0.0)


def finish(thing, colour):
    paint(thing, colour, "metal")
    modify(thing, "WEIGHTED_NORMAL", weight=100, keep_sharp=False)   # flat faces stay flat, only the bevels turn
    return thing


def wheel(points, low, high, colour, bevel=0.0009):
    """A flat outline ((x, y) points) with a thickness and a bright bevelled edge."""
    shape = bmesh.new()
    face = shape.faces.new([shape.verts.new((x, y, low)) for x, y in points])
    top = bmesh.ops.extrude_face_region(shape, geom=[face])["geom"]
    bmesh.ops.translate(shape, vec=(0, 0, high - low), verts=[v for v in top if isinstance(v, bmesh.types.BMVert)])
    thing = solid("wheel", shape)
    modify(thing, "BEVEL", width=bevel, segments=2, limit_method="ANGLE", angle_limit=math.radians(40))
    return finish(thing, colour)


def teeth(root, tip, count):
    """A cogwheel's outline, a tooth pointing along +X."""
    outline = []
    for tooth in range(count):
        for radius, part in ((root, -0.42), (root, -0.27), (tip, -0.14), (tip, 0.14), (root, 0.27), (root, 0.42)):
            angle = 2 * math.pi * (tooth + part) / count
            outline.append((radius * math.cos(angle), radius * math.sin(angle)))
    return outline


def lathe(profile, colour, sides=48):
    return finish(turned(profile, "ffffff", sides=sides), colour)


def cog(root, tip, count, low, high):
    """A brass cogwheel with a steel boss and a dished face."""
    boss = lathe(rounded([(0, high - 0.001), (root * 0.45, high - 0.001), (root * 0.45, high + 0.002), (0, high + 0.002)], 0.001), STEEL, 24)
    return join([wheel(teeth(root, tip, count), low, high, BRASS), boss])


def named(thing, name, parent=None, at=(0, 0, 0), turn=0.0):
    thing.name = thing.data.name = name
    thing.parent, thing.location, thing.rotation_euler = parent, at, (0, 0, turn)
    return thing


def gear():
    """0.175 across, 0.078 high: a sage base in a brass ring, three planets on a steel carrier, a sun on a shaft.
    Nine teeth a wheel, so sun and planets stay in mesh (1.5 round against -1.5 on the carrier)."""
    base = lathe(rounded([(0, 0), (0.079, 0), (0.08, 0.012), (0, 0.012)], 0.002), SAGE)
    ring = lathe(rounded([(0.0705, 0.006), (0.0855, 0.006), (0.0875, 0.02), (0.084, 0.038), (0.073, 0.038), (0.0705, 0.032),
                          (0.0705, 0.006)], 0.0025), BRASS, 64)
    shaft = lathe(rounded([(0, 0.01), (0.006, 0.01), (0.006, 0.078), (0, 0.078)], 0.002), STEEL, 24)
    named(join([base, ring, shaft]), "Base")
    carrier = named(lathe(rounded([(0, 0), (0.062, 0), (0.062, 0.005), (0, 0.005)], 0.0012), STEEL), "Carrier", at=(0, 0, 0.022))
    for i in range(3):
        angle = i * 2 * math.pi / 3
        named(cog(0.0178, 0.0238, 9, 0, 0.012), f"Planet{i + 1}", carrier, (0.042 * math.cos(angle), 0.042 * math.sin(angle), 0.006), angle)
    named(cog(0.0178, 0.0238, 9, 0, 0.012), "Sun", at=(0, 0, 0.0285))


def socket():
    """Where the gear goes: flush with the table, a brass ring with teeth on its inside, a dark well, a pin."""
    count, inner = 24, 0.0565
    edge = lathe([(0.064, 0.0002), (0.068, 0.0002), (0.068, 0.0008), (0.064, 0.0012)], DARK, 64)
    ring = lathe(rounded([(inner, 0.0004), (inner + 0.001, 0.0022), (0.0635, 0.0026), (0.0655, 0.0004)], 0.0012), BRASS, 72)
    well = lathe([(0, 0.0006), (inner + 0.001, 0.0006)], DARK, 48)
    parts = [edge, ring, well, lathe(rounded([(0, 0.0006), (0.0055, 0.0006), (0.0055, 0.004), (0, 0.004)], 0.001), BRASS, 24)]
    for i in range(count):
        a, half = 2 * math.pi * i / count, 0.0027
        points = [(inner + 0.002, -half), (inner + 0.002, half), (inner - 0.0045, half * 0.6), (inner - 0.0045, -half * 0.6)]
        parts.append(wheel([(x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)) for x, y in points],
                           0.0006, 0.0022, BRASS, 0.0005))
    named(join(parts), "Socket")


def small_cog():
    named(cog(0.0095, 0.0135, 8, 0, 0.003), "Cog")


def room(size=128):
    """A room seen in a mirror ball from above (+Y middle): dark floor, soft walls, a window and warm lanterns."""
    v, u = np.mgrid[0:size, 0:size] / (size - 1) * 2 - 1   # rows from the bottom: v is +Z
    r2 = np.minimum(u * u + v * v, 1.0)
    way = np.stack([2 * u * np.sqrt(1 - r2), 1 - 2 * r2, 2 * v * np.sqrt(1 - r2)], -1)
    up = way[..., 1:2]
    walls = np.array([0.16, 0.13, 0.11]) + np.array([0.24, 0.24, 0.25]) * np.clip(up, 0, 1)
    floor = np.array([0.13, 0.085, 0.055]) * (1 + 0.6 * np.clip(-up, 0, 1))
    picture = floor + (walls - floor) * smooth(-0.05, 0.12, up)

    def light(at, wide, soft, colour):
        at = np.array(at, float)
        near = (way @ (at / np.linalg.norm(at)))[..., None]
        return smooth(math.cos(wide + soft), math.cos(wide), near) * np.array(colour)

    picture = picture + light((-0.55, 0.75, -0.5), 0.36, 0.16, (0.85, 0.87, 0.9)) + light((0.7, 0.6, -0.7), 0.2, 0.2, (0.8, 0.62, 0.36)) \
        + light((0.35, 0.8, 0.75), 0.14, 0.14, (0.6, 0.5, 0.36)) + light((-0.9, 0.35, 0.5), 0.12, 0.16, (0.55, 0.42, 0.26))
    image = bpy.data.images.new("room", size, size)
    linear_picture = np.clip(picture, 0, 1)
    shown = np.where(linear_picture <= 0.0031308, linear_picture * 12.92, 1.055 * np.maximum(linear_picture, 1e-6) ** (1 / 2.4) - 0.055)
    image.pixels = np.concatenate([shown, np.ones((size, size, 1))], -1).astype(np.float32).ravel().tolist()
    image.filepath_raw, image.file_format = str(OUT / "metal_room.png"), "PNG"
    image.save()


def smooth(low, high, x):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


for name, make in {"gear": gear, "socket": socket, "cog": small_cog}.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    make()
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_yup=True, export_vertex_color="ACTIVE",
                              export_materials="EXPORT", export_texcoords=False, export_animations=False)
    count = sum(len(face.vertices) - 2 for thing in bpy.data.objects for face in thing.data.polygons)
    print(f"METAL {name}: {count} triangles, {len(bpy.data.objects)} parts, {(OUT / (name + '.glb')).stat().st_size // 1024} KB")
room()
