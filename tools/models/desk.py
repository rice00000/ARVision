"""Builds the study desk's five things in Blender (clay.py), and the outlines a child matches them to:

    blender --background --factory-startup --python-exit-code 1 --python tools/models/desk.py -- [--only mug]

trials/desk/assets/surfaces.glb (the tray and the paper), <name>.glb and <name>_outline.png, the thing seen from straight above. SIZES is the game's
(trials/study_props.gd): each thing is fitted to it exactly. Metres; +X right, -Y towards the child (+Z in Godot).
"""

import argparse
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from clay import box, fit, join, linear, paint, rounded, solid, tube, turned

OUT = Path(__file__).resolve().parents[2] / "trials" / "desk" / "assets"
SIZES = {"mug": (0.105, 0.083519, 0.087112), "notebook": (0.105305, 0.012506, 0.17), "pencil": (0.008176, 0.009374, 0.145),
         "headphones": (0.135, 0.047157, 0.12314), "plant": (0.135608, 0.112251, 0.14)}
CLAY, CREAM, COCOA, RED, YELLOW = "dc7a4e", "f6efe0", "6b3a22", "d8402f", "ffc21f"
GREEN, PINK, WOOD, INK, ORANGE = "2f9e4f", "ee8a8a", "e6bd86", "26282c", "ef7a35"
EDGE, INK_LINE = 0.016, (48, 63, 75)


def mug():
    r, h, wall = 0.0435, 0.0835, 0.0045
    cup = turned(rounded([(0, 0), (r - 0.004, 0), (r, 0.01), (r, h), (r - wall, h), (r - wall, h * 0.8)], 0.003), CLAY, sides=48)
    inside = turned([(r - wall + 0.0002, h * 0.97), (r - wall - 0.0004, h * 0.6)], CREAM, sides=48)
    drink = turned([(r - wall, h * 0.8), (0, h * 0.8)], COCOA, sides=48)
    band = turned(rounded([(r - 0.001, h * 0.3), (r + 0.0006, h * 0.3), (r + 0.0006, h * 0.55), (r - 0.001, h * 0.55)], 0.0005), CREAM, sides=48)
    grip = tube([(r - 0.003 + 0.0205 * math.sin(a), 0, h * 0.47 - 0.026 * math.cos(a)) for a in (math.pi * i / 16 for i in range(17))], 0.0055, CLAY, 12)
    return {"mug": [cup, inside, drink, band, grip]}


def notebook():
    w, d = 0.1, 0.17
    def sheet(low, high, colour, inset=0.0):
        return box((w - inset, d - inset, high - low), (0.0025, 0, (low + high) / 2), colour, min(0.002, (high - low) * 0.45))
    coils = [tube([(-w / 2 + 0.003 + 0.0053 * math.cos(a), -d / 2 + 0.016 + i * (d - 0.032) / 13, 0.0062 + 0.0053 * math.sin(a))
                   for a in (2 * math.pi * k / 14 for k in range(15))], 0.0009, "e8ecee", 5) for i in range(14)]
    label = box((0.056, 0.034, 0.0006), (0.006, 0.03, 0.0125), CREAM, 0.0002)
    return {"Pages": [sheet(0.0, 0.002, RED), sheet(0.002, 0.0104, CREAM, 0.004), *coils], "Cover": [sheet(0.0104, 0.0124, RED), label]}


def pencil():
    r = 0.0045
    def part(profile, colour, sides=6):
        return turned(profile, colour, sides=sides)
    body = part([(0, 0.022), (r, 0.022), (r, 0.121), (0, 0.121)], YELLOW)
    wood = part([(r, 0.121), (0.0017, 0.137)], WOOD, 12)
    lead = part([(0.0017, 0.137), (0.0003, 0.145), (0, 0.145)], INK, 12)
    band = part(rounded([(0, 0.01), (r + 0.0003, 0.01), (r + 0.0003, 0.022), (0, 0.022)], 0.0005), GREEN, 16)
    rubber = part(rounded([(0, 0), (r, 0), (r, 0.011), (0, 0.011)], 0.002), PINK, 16)
    thing = join([body, wood, lead, band, rubber])
    thing.data.transform(Matrix.Rotation(math.pi / 2, 4, "X"))   # its point towards the child
    return {"pencil": [thing]}


def headphones():
    cups = []
    for side in (-1, 1):
        for profile, colour in (([(0, 0), (0.024, 0), (0.024, 0.015), (0, 0.015)], ORANGE), ([(0, 0.012), (0.0232, 0.012), (0.0232, 0.026), (0, 0.026)], INK)):
            cup = turned(rounded(profile, 0.0055), colour, sides=32)
            # Its flat side towards the middle, a little toed in like the band's ends.
            cup.data.transform(Matrix.Translation((side * 0.0675, -0.036, 0.0235)) @ Matrix.Rotation(side * 0.12, 4, "Z")
                               @ Matrix.Rotation(-side * math.pi / 2, 4, "Y") @ Matrix.Diagonal((1, 1.2, 1, 1)))
            cups.append(cup)
    arc = [(0.053 * math.sin(a), 0.004 + 0.056 * math.cos(a), 0.0235) for a in (math.radians(t) for t in range(-90, 91, 6))]
    legs = [tube([(s * 0.053, 0.008, 0.0235), (s * 0.058, -0.012, 0.0235), (s * 0.0595, -0.03, 0.0235)], 0.0035, ORANGE) for s in (-1, 1)]
    return {"headphones": [*cups, *legs, tube(arc, 0.0052, INK, 14, 1.7)]}


def plant():
    pot = turned(rounded([(0, 0), (0.028, 0), (0.04, 0.052), (0.036, 0.052), (0.035, 0.046), (0, 0.046)], 0.003), INK, sides=40)
    earth = turned([(0.036, 0.0475), (0, 0.0475)], COCOA, sides=24)
    leaves = []
    for i in range(11):
        turn = 2 * math.pi * i / 11 + 0.12 * math.sin(i * 2.3)
        long, high = 0.063 + 0.007 * math.sin(i * 1.7), 0.05 + 0.012 * math.cos(i * 2.9)
        out = Vector((math.cos(turn), math.sin(turn), 0))
        path = [out * (0.006 + long * t) + Vector((0, 0, 0.045 + high * math.sin(math.pi * (0.06 + 0.86 * t)) ** 0.8)) for t in (k / 12 for k in range(13))]
        leaves.append(tube(path, lambda t: 0.0004 + 0.0125 * math.sin(math.pi * min(1.0, 0.16 + 0.84 * t)) ** 0.75, "57a83a" if i % 2 else "74c04a", 8, 0.16))
    for i in range(4):
        out = Vector((math.cos(i * 1.6 + 0.5), math.sin(i * 1.6 + 0.5), 0))
        leaves.append(tube([out * 0.03 * t ** 1.6 + Vector((0, 0, 0.045 + 0.067 * t)) for t in (k / 8 for k in range(9))],
                           lambda t: 0.0004 + 0.009 * math.sin(math.pi * min(1.0, 0.16 + 0.84 * t)) ** 0.75, "8fd05e", 8, 0.2))
    return {"plant": [pot, earth, *leaves]}


def slab(size, at, corner, steps, colour):
    """A rounded rectangle on the desk; steps: (inset, height) from its foot, over any lip, to its flat middle."""
    shape = bmesh.new()
    loops = []
    for inset, height in steps:
        loops.append([])
        for quarter in range(4):
            middle = math.radians(45 + 90 * quarter)
            for step in range(9):
                angle, r = math.radians(90 * quarter + step * 11.25), corner - inset
                x, y = (math.copysign(size[axis] / 2 - corner, turn(middle)) + r * turn(angle) for axis, turn in enumerate((math.cos, math.sin)))
                loops[-1].append(shape.verts.new((at[0] + x, at[1] + y, height)))
    for one, two in zip(loops, loops[1:]):
        for i in range(len(one)):
            shape.faces.new((one[i], one[(i + 1) % len(one)], two[(i + 1) % len(one)], two[i]))
    shape.faces.new(loops[-1])
    thing = solid("slab", shape)
    paint(thing, linear(colour))
    return thing


def surfaces():
    """Where the things wait, with a lip; and the plain paper their pictures are on. Its light green is the one on which
    both the yellow pencil and the black headphones show."""
    lip = [(0, 0), (0, 0.006), (0.001, 0.0085), (0.003, 0.0098), (0.006, 0.0098), (0.008, 0.0085), (0.0095, 0.006), (0.011, 0.0046), (0.0112, 0.0045)]
    return [slab((0.358, 0.46), (-0.196, 0.245), 0.03, lip, "b1c4bb"),
            slab((0.365, 0.44), (0.17, 0.245), 0.02, [(0, 0), (0, 0.0009), (0.0008, 0.0015)], "edf0df")]


def outline(name, parts, size):
    """The thing from straight above as a 2.5 mm line."""
    width, depth = size[0] + EDGE, size[2] + EDGE
    columns, rows = (round(768 * side / max(width, depth)) for side in (width, depth))
    inside = np.zeros((rows, columns), bool)
    for part in parts:
        part.data.calc_loop_triangles()
        at = np.array([(v.co.x, v.co.y) for v in part.data.vertices])
        at = (at / [width, depth] + 0.5) * [columns, rows] - 0.5   # rows from the bottom, as Blender keeps pictures
        for triangle in part.data.loop_triangles:
            a, b, c = at[list(triangle.vertices)]
            x0, y0 = np.maximum(np.floor(np.minimum(np.minimum(a, b), c)).astype(int), 0)
            x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1
            y, x = np.mgrid[y0:min(y1, rows), x0:min(x1, columns)]
            edges = [(q[0] - p[0]) * (y - p[1]) - (q[1] - p[1]) * (x - p[0]) for p, q in ((a, b), (b, c), (c, a))]
            inside[y0:y1, x0:x1] |= np.all([e >= -0.5 for e in edges], 0) | np.all([e <= 0.5 for e in edges], 0)
    reach = columns * 0.0025 / width / 2
    spread = [(i, j) for i in range(-int(reach) - 1, int(reach) + 2) for j in range(-int(reach) - 1, int(reach) + 2) if i * i + j * j <= reach * reach]
    near = np.pad(inside, 16)
    grown = np.any([np.roll(near, step, (0, 1)) for step in spread], 0)
    shrunk = np.all([np.roll(near, step, (0, 1)) for step in spread], 0)
    line = (grown & ~shrunk)[16:-16, 16:-16]
    pixels = np.zeros((rows, columns, 4), np.float32)
    pixels[..., :3] = np.array(INK_LINE) / 255
    pixels[..., 3] = line
    image = bpy.data.images.new(name, columns, rows, alpha=True)
    image.pixels = pixels.ravel().tolist()
    image.filepath_raw, image.file_format = str(OUT / f"{name}_outline.png"), "PNG"
    image.save()


parser = argparse.ArgumentParser()
parser.add_argument("--only", choices=[*SIZES, "surfaces"])
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])


def export(name):
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_yup=True, export_vertex_color="ACTIVE",
                              export_materials="EXPORT", export_texcoords=False, export_animations=False)


if args.only in (None, "surfaces"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    join(surfaces()).name = "surfaces"
    export("surfaces")
for name in [] if args.only == "surfaces" else [args.only] if args.only else SIZES:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = []
    for part, pieces in globals()[name]().items():
        parts.append(join(pieces))
        parts[-1].name = parts[-1].data.name = part
    fit(parts, SIZES[name])
    export(name)
    outline(name, parts, SIZES[name])
    print(f"DESK {name}: {sum(len(f.vertices) - 2 for p in parts for f in p.data.polygons)} triangles")
