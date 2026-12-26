"""Builds the cauldron in Blender, after Quaternius's (the game's first one): the same pot, hoop, four feet, ring handles,
sage brew and colours, turned and rounded instead of cut in flat faces:

    blender --background --factory-startup --python-exit-code 1 --python tools/models/cauldron.py

entry/assets/cauldron.glb: Pot, and Brew, which turns (its middle is the node's own). Metres, 0.12 to the rim. The shade
where parts meet is painted on, so no light has to be worked out for it.
"""

import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).parent))
from clay import blob, box, join, modify, paint, ring, rounded, tube, turned

OUT = Path(__file__).resolve().parents[2] / "entry" / "assets" / "cauldron.glb"
UNIT = 0.12 / 0.698   # the shapes below are in the first model's widths across the handles
CREAM, STONE = (0.807, 0.711, 0.492, 1), (0.380, 0.330, 0.223, 1)
SAGE, FROTH, TERRACOTTA = (0.243, 0.406, 0.205, 1), (0.47, 0.62, 0.36, 1), (0.492, 0.187, 0.078, 1)
BREW = 0.621   # its surface


def glazed(thing, colour):
    paint(thing, colour, "glaze")
    return thing


def curve(points, steps):
    """A smooth line through the points."""
    points = [Vector(p) for p in points]
    ends = [points[0] * 2 - points[1], *points, points[-1] * 2 - points[-2]]
    out = []
    for a, b, c, d in zip(ends, ends[1:], ends[2:], ends[3:]):
        for step in range(steps):
            t = step / steps
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    return out + [tuple(points[-1])]


def pot():
    belly = curve([(0, 0.043), (0.14, 0.048), (0.25, 0.079), (0.335, 0.145), (0.4, 0.235), (0.425, 0.325), (0.407, 0.41),
                   (0.363, 0.495), (0.312, 0.565), (0.281, 0.606)], 3)
    belly = [(r - 0.006 * max(math.exp(-((z - line) / 0.005) ** 2) for line in (0.532, 0.552)), z) for r, z in belly]
    lines = [z for line in (0.532, 0.552) for z in (line - 0.008, line, line + 0.008)]   # two cut lines on the shoulder
    for z in lines:
        low, high = next((a, b) for a, b in zip(belly, belly[1:]) if a[1] <= z < b[1])
        r = low[0] + (high[0] - low[0]) * (z - low[1]) / (high[1] - low[1])
        belly.insert(belly.index(high), (r - (0.007 if z in (0.532, 0.552) else 0), z))
    lip = curve([(0.281, 0.606), (0.29, 0.621), (0.313, 0.633), (0.324, 0.655), (0.319, 0.681), (0.3, 0.6965), (0.276, 0.698),
                 (0.255, 0.689), (0.244, 0.668), (0.239, 0.64), (0.238, 0.6)], 2)
    return glazed(turned(belly[:-1] + lip + [(0, 0.6)], "ffffff", sides=48), STONE)


def hoop():
    """The stand's band, a bead along each edge, with rivets."""
    band = turned(rounded([(0.34, 0.155), (0.41, 0.155), (0.418, 0.165), (0.418, 0.176), (0.407, 0.184), (0.407, 0.237), (0.418, 0.245),
                           (0.418, 0.256), (0.41, 0.266), (0.36, 0.266)], 0.005, 2), "ffffff", sides=48)
    parts = [glazed(band, CREAM)]
    for i in range(16):
        a = math.pi * 2 * (i + 0.5) / 16
        parts.append(glazed(blob((0.407 * math.cos(a), 0.407 * math.sin(a), 0.2105), (0.0125, 0.0125, 0.0125), "ffffff", 8, 4), CREAM))
    return parts


def foot(angle):
    out = Vector((math.cos(angle), math.sin(angle), 0))
    path = curve([out * r + Vector((0, 0, z)) for r, z in ((0.368, 0.245), (0.388, 0.18), (0.392, 0.11), (0.408, 0.05), (0.424, 0.016))], 3)
    leg = tube(path, lambda t: 0.052 - 0.024 * t ** 0.7, "ffffff", 12)
    pad = turned(rounded([(0, 0), (0.036, 0), (0.038, 0.014), (0.026, 0.026), (0, 0.028)], 0.007, 2), "ffffff", at=out * 0.424, sides=16)
    return [glazed(leg, CREAM), glazed(pad, CREAM)]


def handle(side):
    """A lug on a riveted plate, and the ring that hangs in it."""
    lean = side * 0.55   # the shoulder's slope
    turn = Matrix.Rotation(-lean, 4, "Y")
    def on_shoulder(thing, at):
        thing.data.transform(Matrix.Translation(at) @ turn)
        return glazed(thing, STONE)
    plate = on_shoulder(box((0.03, 0.15, 0.13), (0, 0, 0), "ffffff", 0.012), (side * 0.347, 0, 0.518))
    lug = on_shoulder(box((0.1, 0.082, 0.092), (0, 0, 0), "ffffff", 0.03), (side * 0.38, 0, 0.522))
    rivets = [on_shoulder(blob((side * 0.015, y, z), (0.009, 0.012, 0.012), "ffffff", 8, 4), (side * 0.347, 0, 0.518))
              for y in (-0.057, 0.057) for z in (-0.04, 0.04)]
    top, bottom = Vector((side * 0.383, 0, 0.527)), Vector((side * 0.476, 0, 0.265))
    down = (bottom - top).normalized()
    loop = ring(0.139, 0.0225, (0, 0, 0), "ffffff")
    across = Vector((0, 1, 0))
    loop.data.transform(Matrix.Translation((top + bottom) / 2) @ Matrix((down, across, down.cross(across))).transposed().to_4x4())
    return [plate, lug, *rivets, glazed(loop, CREAM)]


def shade(thing, others, floor=True, rays=96):
    """Darkens the paint where little of the room is seen from it."""
    whole = bmesh.new()
    for part in [thing, *others]:
        whole.from_mesh(part.data)
    if floor:
        whole.faces.new([whole.verts.new((x, y, -0.0005)) for x, y in ((-2, -2), (2, -2), (2, 2), (-2, 2))])
    tree = BVHTree.FromBMesh(whole)
    whole.free()
    ways = []
    for i in range(rays):   # even over the half ball, more towards its top
        up = math.sqrt((i + 0.5) / rays)
        a, flat = i * 2.399963, math.sqrt(1 - up * up)
        ways.append(Vector((flat * math.cos(a), flat * math.sin(a), up)))
    layer = thing.data.color_attributes["Color"]
    for vertex, colour in zip(thing.data.vertices, layer.data):
        frame = vertex.normal.to_track_quat("Z", "Y").to_matrix()
        start = vertex.co + vertex.normal * 0.004
        open_ = sum(tree.ray_cast(start, frame @ way, 0.35)[0] is None for way in ways) / rays
        light = 0.38 + 0.62 * open_ ** 0.8
        paint_ = colour.color
        colour.color = (paint_[0] * light, paint_[1] * light ** 1.12, paint_[2] * light ** 1.2, 1)   # a warm shade


def brew():
    """Sage with a slow curl of froth in it, and six bits afloat."""
    rings, sides, radius = 12, 48, 0.24
    shape = bmesh.new()
    layer = shape.verts.layers.float_color.new("Color")
    rows = []
    for r in range(rings + 1):
        out = r / rings
        rows.append([])
        for i in range(sides if r else 1):
            a = 2 * math.pi * i / sides
            corner = shape.verts.new((radius * out * math.cos(a), radius * out * math.sin(a), 0.004 * out ** 8))   # it climbs the wall a little
            curl = max(0.0, math.cos(2 * a - 7.5 * out ** 0.8)) ** 3 * min(1.0, 3 * out) * (1 - 0.45 * out)
            edge = max(0.0, 1 - abs(out - 0.93 - 0.02 * math.sin(7 * a) - 0.012 * math.sin(12 * a + 1)) / 0.07)
            t = min(1.0, 0.7 * curl + 0.9 * edge)
            dark = 1 - 0.35 * max(0.0, out - 0.94) / 0.06 - 0.12 * (1 - out)
            corner[layer] = [(SAGE[k] + (FROTH[k] - SAGE[k]) * t) * dark for k in range(3)] + [1]
            rows[-1].append(corner)
    for one, two in zip(rows, rows[1:]):
        for i in range(sides):
            shape.faces.new(dict.fromkeys((one[i % len(one)], two[i], two[(i + 1) % sides], one[(i + 1) % len(one)])))
    mesh = bpy.data.meshes.new("brew")
    shape.to_mesh(mesh)
    shape.free()
    top = bpy.data.objects.new("brew", mesh)
    bpy.context.collection.objects.link(top)
    mesh.color_attributes.active_color_index = mesh.color_attributes.render_color_index = 0
    glaze = glazed(blob((0, 0, 0), (0.01, 0.01, 0.01), "ffffff", 6, 4), SAGE)
    mesh.materials.append(glaze.data.materials[0])
    bpy.data.objects.remove(glaze)
    for face in mesh.polygons:
        face.use_smooth = True
    bits = []
    for i, (x, y, r) in enumerate(((-0.149, 0.067, 0.028), (-0.136, -0.098, 0.029), (-0.018, 0.142, 0.03), (-0.01, -0.036, 0.028),
                                   (0.104, -0.079, 0.026), (0.147, 0.09, 0.025))):
        for around, size, colour in (((r * 1.45, r * 1.35, 0.0012), 0, FROTH), ((r, r * 0.86, r * 0.62), 1, TERRACOTTA)):
            bit = blob((0, 0, 0), around, "ffffff", 12, 7 if size else 3)
            if size:
                for vertex in bit.data.vertices:   # lumpy, no two alike
                    vertex.co *= 1 + 0.07 * math.sin(vertex.co.x * 160 + i * 2) + 0.06 * math.sin(vertex.co.y * 190 + i * 5)
            bit.data.transform(Matrix.Translation((x, y, 0.004 if size else 0.001)) @ Matrix.Rotation(i * 1.9, 4, "Z"))
            bits.append(glazed(bit, colour))
    return top, bits


bpy.ops.wm.read_factory_settings(use_empty=True)
body = join([pot(), *hoop(), *[part for k in range(4) for part in foot(math.pi * (k / 2 + 0.25))], *handle(-1), *handle(1)])
modify(body, "WEIGHTED_NORMAL", weight=50, keep_sharp=False)
shade(body, [])
surface, bits = brew()
floating = join(bits)
shade(floating, [surface], floor=False)
surface = join([surface, floating])
for thing, name, at in ((body, "Pot", 0), (surface, "Brew", BREW)):
    thing.name = thing.data.name = name
    thing.data.transform(Matrix.Scale(UNIT, 4))
    thing.location.z = at * UNIT
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_vertex_color="ACTIVE",
                          export_materials="EXPORT", export_texcoords=False, export_animations=False)
for thing in (body, surface):
    low, high = (Vector([pick(v.co[i] for v in thing.data.vertices) for i in range(3)]) for pick in (min, max))
    print(f"CAULDRON {thing.name}: {sum(len(f.vertices) - 2 for f in thing.data.polygons)} triangles, {tuple(round(v, 4) for v in low)} to {tuple(round(v, 4) for v in high)}")
print(f"CAULDRON {OUT.stat().st_size // 1024} KB")
