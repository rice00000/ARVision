"""Builds the workshop's things in Blender, in the pets' style (clay.py):

    blender --background --factory-startup --python-exit-code 1 --python tools/models/props.py -- [--only lamp] [--preview]

The presents (content/items/models/), the pet's mat (content/pets/mat.glb) and the butterfly net (trials/butterfly/).
Each is a silhouette of its own in one or two plain colours. The game scales the presents; mat and net are in metres. Front is -Y here, +Z in Godot. --preview
also renders build/models/prop_<name>.png.
"""

import argparse
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
from clay import blob, box, join, linear, material, paint, ring, rounded, solid, turned

ROOT = Path(__file__).resolve().parents[2]
PREVIEW = ROOT / "build" / "models"

RED, ORANGE, YELLOW, GREEN = "e84a4a", "f28a3c", "ffc93c", "3fae5a"
TEAL, BLUE = "1b8fa6", "4a78e0"
CREAM, BROWN, NIGHT = "fff0d8", "7a4326", "173a45"


def ball():
    """A wide pale band, tipped up to the child: a plain ball is only a red dot."""
    def zone(low, high, colour):
        angles = (math.radians(low + (high - low) * i / 8) for i in range(9))
        return turned([(0.5 * math.cos(a) if abs(a) < 1.57 else 0, 0.5 * math.sin(a)) for a in angles], colour)

    zones = [zone(-90, -21, RED), zone(-21, 21, CREAM), zone(21, 90, RED)]
    for part in zones:
        part.data.transform(Matrix.Translation((0, 0, 0.5)) @ Euler((-0.35, 0.4, 0)).to_matrix().to_4x4())
    return zones


def bowl():
    outside = [(0, 0), (0.42, 0), (0.5, 0.1), (0.42, 0.4), (0.33, 0.4), (0.3, 0.26), (0, 0.26)]
    return [turned(rounded(outside, 0.05), YELLOW), blob((0, 0, 0.3), (0.33, 0.33, 0.17), BROWN)]


def bed():
    return [ring(0.4, 0.17, (0, 0, 0.17), ORANGE), blob((0, 0, 0.12), (0.36, 0.36, 0.1), CREAM)]


def plant():
    pot = [(0, 0), (0.2, 0), (0.27, 0.32), (0.32, 0.32), (0.32, 0.42), (0.24, 0.42), (0.24, 0.38), (0, 0.38)]
    return [turned(rounded(pot, 0.03), ORANGE), blob((0, 0, 0.76), (0.4, 0.4, 0.42), GREEN, 32, 20)]


def lamp():
    shade = [(0, 0.98), (0.2, 0.98), (0.4, 0.56), (0.36, 0.56), (0, 0.6)]
    return [turned(rounded([(0, 0), (0.28, 0), (0.28, 0.08), (0.06, 0.12), (0.06, 0.62), (0, 0.62)], 0.04), BLUE),
            turned(rounded(shade, 0.03), YELLOW)]


def drum():
    side = [(0, 0.04), (0.42, 0.04), (0.42, 0.52), (0, 0.52)]
    return [turned(rounded(side, 0.02), RED), ring(0.42, 0.05, (0, 0, 0.06), YELLOW), ring(0.42, 0.05, (0, 0, 0.52), YELLOW),
            turned(rounded([(0, 0.5), (0.4, 0.5), (0.4, 0.555), (0, 0.555)], 0.02), CREAM)]


def chest():
    return [box((1.0, 0.64, 0.42), (0, 0, 0.21), RED, 0.06), box((1.06, 0.7, 0.2), (0, 0, 0.5), ORANGE, 0.09),
            box((0.18, 0.1, 0.2), (0, -0.33, 0.4), YELLOW, 0.04)]


def rings():
    return [turned(rounded([(0, 0), (0.4, 0), (0.4, 0.07), (0.07, 0.07), (0.07, 0.8), (0, 0.8)], 0.03), CREAM),
            ring(0.27, 0.13, (0, 0, 0.2), BLUE), ring(0.21, 0.115, (0, 0, 0.43), GREEN), ring(0.16, 0.1, (0, 0, 0.63), YELLOW),
            blob((0, 0, 0.84), (0.13, 0.13, 0.13), RED)]


def blocks():
    return [box((0.44, 0.44, 0.44), (-0.24, 0, 0.22), BLUE, 0.05), box((0.44, 0.44, 0.44), (0.24, 0.02, 0.22), YELLOW, 0.05, (0, 0, 0.2)),
            box((0.44, 0.44, 0.44), (0, 0, 0.66), RED, 0.05, (0, 0, -0.15))]


def round_cloth(inner, outer, height, tone, colour, rings, sides):
    """A round of cloth on the table, or a ring of it: from inner out to outer(a), its height and its tone (1 = the
    colour) at (r, a)."""
    shape = bmesh.new()
    layer = shape.verts.layers.float_color.new("Color")
    rows = []
    for k in range(rings + 1):
        rows.append([])
        for i in range(sides if k or inner else 1):
            a = 2 * math.pi * i / sides
            r = inner + (outer(a) - inner) * k / rings
            corner = shape.verts.new((r * math.cos(a), r * math.sin(a), height(r, a) if k < rings else 0.0))
            corner[layer] = [c * tone(r, a) for c in linear(colour)[:3]] + [1]
            rows[-1].append(corner)
    for one, two in zip(rows, rows[1:]):
        for i in range(sides):
            shape.faces.new(dict.fromkeys((one[i % len(one)], two[i], two[(i + 1) % sides], one[(i + 1) % len(one)])))
    mesh = bpy.data.meshes.new("cloth")
    shape.to_mesh(mesh)
    shape.free()
    cloth = bpy.data.objects.new("cloth", mesh)
    bpy.context.collection.objects.link(cloth)
    mesh.color_attributes.active_color_index = mesh.color_attributes.render_color_index = 0
    mesh.materials.append(material("soft"))
    for face in mesh.polygons:
        face.use_smooth = True
    return cloth


def mat():
    """A cushion quilted in a flower, a twisted cord round it and a petal edge, in the cauldron's sage, terracotta and
    cream. The middle is one quiet mid tone: the orange dog, the blue cat, the panda's black and its white all stand out."""
    edge = 0.146

    def petal(a):
        return 0.066 + 0.066 * abs(math.cos(4 * a)) ** 0.75

    def puff(r, a):
        """0 in a seam, 1 on the plump of a patch: eight petals round a middle, and what lies between them."""
        slope = (petal(a + 0.01) - petal(a - 0.01)) / 0.02 / max(r, 0.03)
        seams = [abs(r - petal(a)) / math.sqrt(1 + slope * slope), abs(r - 0.036), edge + 0.002 - r]
        if 0.036 < r < petal(a):
            turn = a * 8 / (2 * math.pi) + 0.5
            seams.append(abs(turn - round(turn)) * 2 * math.pi * r / 8)
        return 1 - math.exp(-max(0.0, min(seams)) / 0.0065)

    def scallop(a):
        return 0.170 + 0.016 * abs(math.cos(9 * a)) ** 0.6

    cushion = round_cloth(0, lambda a: edge, lambda r, a: 0.0010 + 0.0040 * puff(r, a), lambda r, a: 0.66 + 0.40 * puff(r, a), "6f9a74", 26, 112)
    felt = round_cloth(edge, scallop, lambda r, a: 0.0034, lambda r, a: 0.62 + 0.38 * min(1.0, (r - edge) / 0.016), CREAM, 5, 180)
    cord = bmesh.new()
    turns, around, across = 46, 276, 6
    rows = []
    for i in range(around):
        a = 2 * math.pi * i / around
        rows.append([])
        for k in range(across):
            b = 2 * math.pi * k / across
            thick = 0.0052 * (0.8 + 0.2 * abs(math.cos(b + turns * a / 2)) ** 0.7 * 1.25)   # two strands wound round each other
            rows[-1].append(cord.verts.new(((edge + 0.004 + thick * math.cos(b)) * math.cos(a), (edge + 0.004 + thick * math.cos(b)) * math.sin(a), 0.0055 + thick * math.sin(b))))
    for i in range(around):
        for k in range(across):
            cord.faces.new((rows[i][k], rows[(i + 1) % around][k], rows[(i + 1) % around][(k + 1) % across], rows[i][(k + 1) % across]))
    cord = solid("cord", cord)
    paint(cord, linear("c8693f"))
    dark = Vector(linear("7d3a1f"))
    for i, colour in enumerate(cord.data.color_attributes["Color"].data):
        groove = 1 - abs(math.cos(2 * math.pi * (i % across) / across + turns * 2 * math.pi * (i // across) / around / 2))
        colour.color = Vector(colour.color).lerp(dark, 0.85 * groove)
    stitches = []
    for i in range(54):   # along the petals
        a = 2 * math.pi * (i + 0.5) / 54
        r = scallop(a) - 0.0075
        stitches.append(blob((0, 0, 0), (0.0012, 0.0042, 0.0008), "c8693f", 6, 3))
        stitches[-1].data.transform(Matrix.Translation((r * math.cos(a), r * math.sin(a), 0.0032)) @ Matrix.Rotation(a, 4, "Z"))
    return [cushion, felt, cord, *stitches]


def net():
    """Handle (0 = the hoop, 1 = its far end along +Z), Hoop with the bag's cords, and the Bag's cloth. The bag hangs
    from the hoop along -Y. Bold red and white: it has to show on any table."""
    handle = join([turned(rounded([(0, 0), (0.011, 0), (0.011, 0.6), (0, 0.6)], 0.004), RED, sides=16),
                   turned(rounded([(0, 0.55), (0.015, 0.55), (0.016, 0.98), (0.02, 1.0), (0.02, 1.08), (0, 1.08)], 0.008), NIGHT, sides=16),
                   turned(rounded([(0, -0.02), (0.017, -0.02), (0.017, 0.09), (0, 0.09)], 0.006), CREAM, sides=16)])
    deep = 0.24
    shape = [(0.12 * math.cos(math.radians(a)) ** 0.7, deep * math.sin(math.radians(a))) for a in range(0, 90, 6)] + [(0, deep)]
    cloth = turned(shape, CREAM, sides=32)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.12, minor_radius=0.009, major_segments=48, minor_segments=10)
    hoop = [bpy.context.view_layer.objects.active]
    paint(hoop[0], linear(RED))
    for radius, height in shape[4:14:4]:
        hoop.append(ring(radius, 0.0022, (0, 0, height), CREAM))
    for i in range(10):
        side = bmesh.new()
        around = 2 * math.pi * i / 10
        rows = []
        for (r, h), (r2, h2) in zip(shape, shape[1:] + [(-shape[-2][0], deep)]):
            out = Vector((h2 - h, 0, r - r2)).normalized()
            middle = Vector((r, 0, h))
            corners = [middle + out * 0.0022, middle + Vector((0, 0.0022, 0)), middle - out * 0.0022, middle - Vector((0, 0.0022, 0))]
            rows.append([side.verts.new(Matrix.Rotation(around, 3, "Z") @ corner) for corner in corners])
        for one, two in zip(rows, rows[1:]):
            for k in range(4):
                side.faces.new((one[k], one[(k + 1) % 4], two[(k + 1) % 4], two[k]))
        cord = solid("cord", side)
        paint(cord, linear(CREAM))
        hoop.append(cord)
    hoop = join(hoop)
    for thing, name in ((handle, "Handle"), (hoop, "Hoop"), (cloth, "Bag")):
        thing.name = thing.data.name = name
        if name != "Handle":
            thing.data.transform(Matrix.Rotation(math.pi / 2, 4, "X"))
    return [handle, hoop, cloth]


ITEMS = Path("content/items/models")
THINGS = {
    "toy_ball": (ball, ITEMS), "bowl": (bowl, ITEMS), "bed": (bed, ITEMS), "plant": (plant, ITEMS), "lamp": (lamp, ITEMS),
    "toy_drum": (drum, ITEMS), "toy_chest": (chest, ITEMS), "toy_ring": (rings, ITEMS),
    "toy_block": (blocks, ITEMS), "mat": (mat, Path("content/pets")),
    "net": (net, Path("trials/butterfly")),
}


def preview(name, thing):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 16
    scene.render.resolution_x = scene.render.resolution_y = 300
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("room")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.3, 0.42, 0.45, 1)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle, sun.rotation_euler = 2.2, 0.6, (0.7, -0.5, 0.2)
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    middle, size = Vector((0, 0, thing.dimensions.z / 2)), max(thing.dimensions)
    camera.location = middle + Vector((0.7, -2.0, 1.5)) * size
    camera.rotation_euler = (middle - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.clip_start = 0.01
    for extra in (sun, camera):
        scene.collection.objects.link(extra)
    scene.camera = camera
    scene.render.filepath = str(PREVIEW / f"prop_{name}.png")
    bpy.ops.render.render(write_still=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", choices=sorted(THINGS))
    parser.add_argument("--preview", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    for name in [args.only] if args.only else THINGS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        make, folder = THINGS[name]
        parts = make()
        if name != "net":   # its parts move by themselves
            parts = [join(parts)]
            parts[0].name = parts[0].data.name = name
        path = ROOT / folder / f"{name}.glb"
        path.parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_vertex_color="ACTIVE",
                                  export_materials="EXPORT", export_texcoords=False, export_animations=False)
        count = sum(len(face.vertices) - 2 for part in parts for face in part.data.polygons)
        print(f"PROP {name}: {count} triangles, {path.stat().st_size // 1024} KB")
        if args.preview:
            preview(name, parts[0])


main()
