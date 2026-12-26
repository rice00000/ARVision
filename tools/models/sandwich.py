"""Builds the sandwich's food and its plate in Blender (clay.py), to trials/sandwich/assets/:

    blender --background --factory-startup --python-exit-code 1 --python tools/models/sandwich.py

Each food has an outline and a colour of its own. SIZES is the game's (sandwich_visuals.gd). Metres.
"""

import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
from clay import blob, fit, join, linear, material, modify, paint, rounded, solid, turned

OUT = Path(__file__).resolve().parents[2] / "trials" / "sandwich" / "assets"
SIZES = {"bread": (0.117, 0.026, 0.136), "lettuce": (0.140, 0.019, 0.139), "tomato": (0.108, 0.019, 0.108),
         "cheese": (0.121, 0.013, 0.121), "cucumber": (0.126, 0.015, 0.121), "pepper": (0.122, 0.016, 0.116),
         "plate": (0.24, 0.024, 0.24)}


def slab(outline, low, high, colour, bevel):
    shape = bmesh.new()
    face = shape.faces.new([shape.verts.new((x, y, low)) for x, y in outline])
    top = bmesh.ops.extrude_face_region(shape, geom=[face])["geom"]
    bmesh.ops.translate(shape, vec=(0, 0, high - low), verts=[v for v in top if isinstance(v, bmesh.types.BMVert)])
    thing = solid("slab", shape)
    modify(thing, "BEVEL", width=bevel, segments=3, limit_method="ANGLE", angle_limit=math.radians(50))
    paint(thing, linear(colour))
    modify(thing, "WEIGHTED_NORMAL", weight=100, keep_sharp=False)
    return thing


def loaf(grow):
    """A slice's outline: a square foot and two round shoulders."""
    right = rounded([(0, -0.062 - grow), (0.047 + grow, -0.062 - grow), (0.047 + grow, 0.012), (0.056 + grow, 0.024),
                     (0.052 + grow, 0.052 + grow * 0.7), (0.03, 0.062 + grow), (0, 0.063 + grow)], 0.014, 5)
    return right[:-1] + [(-x, y) for x, y in reversed(right[1:])]


def bread():
    crumbs = [blob((0.034 * math.sin(i * 2.4) * (0.35 + 0.06 * i), 0.044 * math.cos(i * 1.7 + 0.4) * (0.4 + 0.05 * i), top),
                   (0.0022 + 0.0005 * (i % 3), 0.003, 0.0006), "d9ab66", 8, 4) for i in range(11) for top in (0.0258,)]
    return [slab(loaf(0.006), 0.0, 0.0245, "b9682c", 0.005), slab(loaf(-0.003), 0.0002, 0.026, "f3cf92", 0.0025), *crumbs]


def lettuce():
    rings, sides = 9, 96
    shape = bmesh.new()
    layer = shape.verts.layers.float_color.new("Color")
    light, dark = linear("b7e36a"), linear("4fae34")
    def point(r, a):
        t = r / rings
        ruffle = t ** 2.2 * (0.0055 * math.sin(9 * a) + 0.0032 * math.sin(17 * a + 1.3))
        edge = 1 + 0.05 * t ** 3 * math.sin(9 * a + 1.2) + 0.03 * t ** 3 * math.sin(23 * a)
        return Vector((0.066 * t * edge * math.cos(a), 0.066 * t * edge * math.sin(a), 0.006 + ruffle))
    rows = []
    for r in range(rings + 1):
        row = [shape.verts.new(point(r, 2 * math.pi * i / sides)) for i in range(sides if r else 1)]
        for i, corner in enumerate(row):
            vein = 0.35 * max(0.0, math.cos(4.5 * 2 * math.pi * i / sides)) ** 12 if r else 0.0
            t = min(1.0, max(0.0, (r / rings) ** 0.8 - vein))
            corner[layer] = [light[k] + (dark[k] - light[k]) * t for k in range(4)]
        rows.append(row)
    for one, two in zip(rows, rows[1:]):
        for i in range(sides):
            shape.faces.new(dict.fromkeys((one[i % len(one)], two[i], two[(i + 1) % sides], one[(i + 1) % len(one)])))
    leaf = solid("lettuce", shape)
    leaf.data.color_attributes.active_color_index = leaf.data.color_attributes.render_color_index = 0
    leaf.data.materials.append(material("soft"))
    modify(leaf, "SOLIDIFY", thickness=0.0035)
    for face in leaf.data.polygons:
        face.use_smooth = True
    return [leaf]


def tomato():
    skin = turned(rounded([(0, 0), (0.05, 0), (0.054, 0.0095), (0.05, 0.019), (0, 0.019)], 0.004), "d92c1f", sides=48)
    flesh = turned([(0.0465, 0.0188), (0.046, 0.0193), (0, 0.0193)], "f4604a", sides=48)
    parts = [skin, flesh]
    for i in range(6):
        a = 2 * math.pi * i / 6
        out = Vector((math.cos(a), math.sin(a), 0))
        parts.append(chamber := blob((0, 0, 0), (0.0125, 0.0082, 0.0009), "c93a22", 20, 8))
        chamber.data.transform(Matrix.Translation(out * 0.0285 + Vector((0, 0, 0.0194))) @ Matrix.Rotation(a, 4, "Z"))
        for k in (-1, 0, 1):
            seed = out * (0.0285 + 0.0055 * k) + Vector((-out.y, out.x, 0)) * 0.0028 * (1 if k else -1) + Vector((0, 0, 0.0202))
            parts.append(blob(seed, (0.0018, 0.0018, 0.0006), "ffd77a", 8, 4))
    return parts


def cheese():
    half, edge = 0.06, 0.007
    corner = [(half - edge + edge * math.cos(t), half - edge + edge * math.sin(t)) for t in (math.radians(d) for d in range(0, 91, 18))]
    outline = [(x * math.cos(q) - y * math.sin(q), x * math.sin(q) + y * math.cos(q)) for q in (0, math.pi / 2, math.pi, 1.5 * math.pi) for x, y in corner]
    slice_ = slab(outline, 0, 0.013, "ffc02e", 0.0025)
    for x, y, r in ((-0.03, 0.028, 0.0135), (0.022, 0.034, 0.008), (0.032, -0.006, 0.0125), (-0.006, -0.004, 0.007), (-0.034, -0.024, 0.009), (0.008, -0.037, 0.011)):
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=r, depth=0.05, location=(x, y, 0))
        drill = bpy.context.view_layer.objects.active
        modify(slice_, "BOOLEAN", object=drill, operation="DIFFERENCE", solver="EXACT")
        bpy.data.objects.remove(drill)
    paint(slice_, linear("ffc02e"))
    for face in slice_.data.polygons:
        face.use_smooth = False
    return [slice_]


def cucumber():
    """Three slices that lean on each other: a dark skin, pale flesh, seeds."""
    parts = []
    for i in range(3):
        a = math.pi * (0.5 + 2 * i / 3)
        at = Matrix.Translation((0.031 * math.cos(a), 0.031 * math.sin(a), 0.0012)) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(0.055, 4, "X") @ Matrix.Rotation(0.03, 4, "Y")
        skin = turned(rounded([(0, 0), (0.032, 0), (0.0335, 0.005), (0.032, 0.01), (0, 0.01)], 0.002), "2c7a35", sides=40)
        flesh = turned([(0.0305, 0.0099), (0.0298, 0.0104), (0.016, 0.0104), (0, 0.0104)], "dcefae", sides=40)
        heart = turned([(0.0165, 0.0104), (0.0155, 0.0107), (0, 0.0107)], "c3e08a", sides=28)
        seeds = [blob((0.0112 * math.cos(b), 0.0112 * math.sin(b), 0.0107), (0.0026 if k % 2 else 0.0022, 0.0013, 0.0005), "f6f6d8", 8, 4) for k, b in enumerate(2 * math.pi * n / 9 for n in range(9))]
        for part in [skin, flesh, heart, *seeds]:
            part.data.transform(at)
            parts.append(part)
    return parts


def pepper():
    """A ring cut from a sweet pepper: three round lobes, hollow, with its ribs."""
    def lobes(r, a):
        return r * (1 + 0.13 * math.cos(3 * a) - 0.03 * math.cos(6 * a))
    parts = []
    for r, wall, low, high, colour in ((0.053, 0.0095, 0, 0.0155, "f07a14"), (0.0505, 0.0062, 0.001, 0.016, "ffa63c")):
        shape = bmesh.new()
        section = rounded([(0, low), (0.0001, low), (wall, low), (wall, high), (0, high), (0, low + 0.001)], 0.0022, 3)[1:]
        rows = [[shape.verts.new((lobes(r - inset, a) * math.cos(a), lobes(r - inset, a) * math.sin(a), z)) for inset, z in section]
                for a in (2 * math.pi * i / 72 for i in range(72))]
        for i in range(72):
            for k in range(len(section)):
                n = (k + 1) % len(section)
                shape.faces.new((rows[i][k], rows[(i + 1) % 72][k], rows[(i + 1) % 72][n], rows[i][n]))
        wall_ = solid("wall", shape)
        paint(wall_, linear(colour))
        parts.append(wall_)
    for i in range(3):
        a = math.pi / 3 + 2 * math.pi * i / 3
        out = Vector((math.cos(a), math.sin(a), 0))
        parts.append(blob(out * 0.034 + Vector((0, 0, 0.007)), (0.0095, 0.0045, 0.006), "ffc774", 14, 8))
        parts[-1].data.transform(Matrix.Translation(out * 0.034) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Translation(-out * 0.034))
    return parts


def plate():
    dish = turned(rounded([(0, 0), (0.07, 0), (0.1185, 0.02), (0.1175, 0.0238), (0.075, 0.0075), (0, 0.0065)], 0.004), "fbfaf4", sides=64)
    rim = turned([(0.1195, 0.0222), (0.1185, 0.0243), (0.112, 0.0218), (0.1115, 0.0212)], "4a78e0", sides=64)
    return [dish, rim]


for name, size in SIZES.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    thing = join(globals()[name]())
    thing.name = thing.data.name = name
    fit([thing], size)
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_yup=True, export_vertex_color="ACTIVE",
                              export_materials="EXPORT", export_texcoords=False, export_animations=False)
    print(f"FOOD {name}: {sum(len(f.vertices) - 2 for f in thing.data.polygons)} triangles, {[a.name for a in thing.data.color_attributes]}")
