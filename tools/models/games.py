"""Builds the solid piece in each game's bubble in Blender (clay.py), to content/games/:

    blender --background --factory-startup --python-exit-code 1 --python tools/models/games.py -- [--only shelf]

What the child will handle in that game, 12-16 cm wide, on the bubble's white. Metres, middle at the origin; seen from
-Y (+Z in Godot). A part the game moves is a node of its own (the butterfly's wings, the shelf at 1-4 rows).
"""

import argparse
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
from clay import blob, box, join, linear, modify, paint, rounded, solid, tube, turned

OUT = Path(__file__).resolve().parents[2] / "content" / "games"
WOOD, DARK_WOOD, CREAM, INK = "a8683a", "7c4726", "fff3dc", "23262e"
RED, ORANGE, YELLOW, GREEN, BLUE = "e2453c", "f28a3c", "ffc42e", "3fae5a", "3f7fe0"
CLAY, COCOA, NIGHT, ICE = "dc7a4e", "6b3a22", "222b49", "c9f1ff"


def plate(outline, thick, colour, bevel=0.003, at=(0, 0, 0)):
    """A thick cut-out facing the child: outline in (x, height)."""
    shape = bmesh.new()
    face = shape.faces.new([shape.verts.new((x, thick / 2, z)) for x, z in outline])
    back = bmesh.ops.extrude_face_region(shape, geom=[face])["geom"]
    bmesh.ops.translate(shape, vec=(0, -thick, 0), verts=[v for v in back if isinstance(v, bmesh.types.BMVert)])
    thing = solid("plate", shape)
    modify(thing, "BEVEL", width=bevel, segments=3, limit_method="ANGLE", angle_limit=math.radians(35))
    paint(thing, linear(colour))
    modify(thing, "WEIGHTED_NORMAL", weight=100, keep_sharp=False)
    thing.data.transform(Matrix.Translation(at))
    return thing


def place(things, at=(0, 0, 0), turn=(0, 0, 0), size=1.0):
    thing = join(things)
    thing.data.transform(Matrix.Translation(at) @ Euler(turn).to_matrix().to_4x4() @ Matrix.Diagonal((size, size, size, 1)))
    return thing


def circle(radius, sides=32, at=(0, 0)):
    return [(at[0] + radius * math.cos(2 * math.pi * i / sides), at[1] + radius * math.sin(2 * math.pi * i / sides)) for i in range(sides)]


def cup(body, inside, drink):
    r, h, wall = 0.0435, 0.0835, 0.005
    outer = turned(rounded([(0, 0), (r - 0.004, 0), (r, 0.01), (r, h), (r - wall, h), (r - wall, h * 0.8)], 0.003), body, sides=40)
    inner = turned([(r - wall + 0.0002, h * 0.97), (r - wall - 0.0004, h * 0.6)], inside, sides=40)
    top = turned([(r - wall, h * 0.8), (0, h * 0.8)], drink, sides=40)
    grip = tube([(r - 0.003 + 0.028 * math.sin(a), 0, h * 0.47 - 0.027 * math.cos(a)) for a in (math.pi * i / 16 for i in range(17))], 0.0065, body, 12)
    return [outer, inner, top, grip]


def shelf():
    """One to four rows of cubbies with the dark shapes the things go to."""
    wide, deep, cell, wall = 0.16, 0.07, 0.048, 0.012
    square = [(-0.016, -0.016), (0.016, -0.016), (0.016, 0.016), (-0.016, 0.016)]
    triangle = [(-0.019, -0.016), (0.019, -0.016), (0, 0.018)]
    shapes = [square, triangle, circle(0.017), None, triangle, square, None, circle(0.017)]
    out = {}
    for rows in range(1, 5):
        high = wall + rows * (cell + wall)
        parts = [box((wide, 0.01, high), (0, deep / 2 - 0.005, 0), DARK_WOOD, 0.002)]
        parts += [box((wide, deep, wall), (0, 0, -high / 2 + wall / 2 + i * (cell + wall)), WOOD, 0.003) for i in range(rows + 1)]
        parts += [box((wall, deep, high), (x, 0, 0), WOOD, 0.003) for x in (-wide / 2 + wall / 2, 0, wide / 2 - wall / 2)]
        for row in range(rows):
            for column in range(2):
                x, z = (column - 0.5) * (wide - wall) / 2, high / 2 - wall - cell / 2 - row * (cell + wall)
                parts.append(box((0.062, 0.004, cell), (x, deep / 2 - 0.022, z), CREAM, 0.001))
                if shapes[(row * 2 + column) % 8]:
                    parts.append(plate(shapes[(row * 2 + column) % 8], 0.006, INK, 0.001, (x, deep / 2 - 0.026, z)))
        out[f"Rows{rows}"] = [place(parts, size=min(1.0, 0.19 / math.hypot(wide, high)))]   # all of it in the bubble
    return out


def dots():
    """The night-blue cloud of the dimmed room, with the game's pale dots in it."""
    parts = [blob((x, 0, z), (r, r * 0.5, r), NIGHT, 28, 18) for x, z, r in
             ((-0.048, -0.006, 0.038), (-0.006, 0.022, 0.05), (0.046, 0.004, 0.04), (0.012, -0.022, 0.042), (-0.022, -0.02, 0.04))]
    for x, z, y in ((-0.05, 0.0, -0.021), (-0.014, 0.04, -0.023), (0.028, 0.022, -0.023), (0.054, -0.006, -0.02), (-0.016, -0.004, -0.0265), (0.012, -0.036, -0.021), (-0.034, -0.032, -0.018)):
        parts.append(blob((x, y, z), (0.0105, 0.005, 0.0105), ICE, 20, 12))
    return {"Dots": parts}


def turn_to_fit():
    return {"Cup": [place(cup(BLUE, CREAM, "2b5cab"), (-0.012, 0, -0.058), (0.42, 0, -0.35), 1.4)]}


def butterflies():
    """A big orange butterfly; the wings hinge on the body."""
    def wing(side):
        upper = [(0.004, 0.006), (0.02, 0.044), (0.05, 0.066), (0.074, 0.062), (0.078, 0.04), (0.066, 0.014), (0.036, -0.004), (0.004, -0.004)]
        lower = [(0.004, 0.0), (0.036, -0.002), (0.058, -0.016), (0.058, -0.042), (0.04, -0.06), (0.02, -0.05), (0.004, -0.018)]
        def soft(points):
            points = [Vector((x, z)) for x, z in points]
            for _ in range(3):   # corners cut: a smooth outline
                points = [p for a, b in zip(points, points[1:] + points[:1]) for p in (a.lerp(b, 0.25), a.lerp(b, 0.75))]
            return points
        parts = []
        for points, y in ((soft(upper), 0.0), (soft(lower), 0.0015)):
            middle = sum(points, Vector((0, 0))) / len(points)
            parts.append(plate([(side * p.x, p.y) for p in points], 0.007, INK, 0.0025, (0, y, 0)))
            parts.append(plate([(side * q.x, q.y) for q in (middle + (p - middle) * 0.82 for p in points)], 0.003, ORANGE, 0.001, (0, y - 0.004, 0)))
        parts += [plate(circle(r, 20, (side * x, z)), 0.002, YELLOW, 0.0008, (0, -0.0058, 0)) for x, z, r in ((0.054, 0.044, 0.0085), (0.038, -0.034, 0.0075))]
        return parts
    body = [blob((0, -0.004, 0.0), (0.0075, 0.0075, 0.042), INK, 20, 16), blob((0, -0.005, 0.044), (0.0105, 0.0105, 0.0105), INK, 20, 14)]
    body += [tube([(s * 0.004, -0.005, 0.05), (s * 0.012, -0.007, 0.064), (s * 0.024, -0.008, 0.073)], 0.0016, INK, 8) for s in (-1, 1)]
    body += [blob((s * 0.024, -0.008, 0.073), (0.0034, 0.0034, 0.0034), INK, 12, 8) for s in (-1, 1)]
    return {"Body": body, "Left": wing(-1), "Right": wing(1)}


def real_life():
    """The desk's own things: a notebook standing, the mug and the pencil before it."""
    book = [box((0.082, 0.004, 0.112), (0, 0.007, 0), RED, 0.002), box((0.079, 0.008, 0.108), (0.001, 0, 0), CREAM, 0.001),
            box((0.082, 0.004, 0.112), (0, -0.007, 0), RED, 0.002), box((0.044, 0.002, 0.026), (0.004, -0.0095, 0.024), CREAM, 0.0006)]
    book += [tube([(-0.041 + 0.0068 * math.cos(a), 0.0105 * math.sin(a), -0.044 + i * 0.0125) for a in (2 * math.pi * k / 12 for k in range(13))], 0.0014, "dfe5e8", 6) for i in range(8)]
    pencil = [turned([(0, 0), (0.0062, 0), (0.0062, 0.1), (0.002, 0.118)], YELLOW, sides=12), turned([(0.0064, 0.0985), (0.0021, 0.1176)], "e6bd86", sides=12),
              turned([(0.0023, 0.1165), (0, 0.1235)], INK, sides=12), turned(rounded([(0, -0.012), (0.0062, -0.012), (0.0066, 0.004), (0, 0.004)], 0.002), "ee8a8a", sides=12)]
    return {"Desk": [place(book, (0.018, 0.02, 0.006), (0, 0.1, 0)), place(cup(CLAY, CREAM, COCOA), (-0.03, -0.014, -0.057), (0.35, 0, 2.7), 0.8),
                     place(pencil, (0.026, -0.03, -0.054), (0.1, 0.45, 0), 0.9)]}


def odd_color():
    return {"Blocks": [box((0.056, 0.056, 0.056), at, colour, 0.008, turn) for at, colour, turn in
                       (((-0.036, 0, -0.03), BLUE, (0.3, 0, 0.35)), ((0.036, 0, -0.03), BLUE, (0.3, 0, -0.2)), ((0.0, -0.004, 0.034), ORANGE, (0.3, 0.12, 0.5)))]}


def stir():
    """Two shapes over each other: the yellow moon the game starts with, before a blue square."""
    outer = [(0.052 * math.cos(math.radians(a)), 0.052 * math.sin(math.radians(a))) for a in range(52, 309, 8)]
    inner = [(0.022 + 0.041 * math.cos(math.radians(a)), 0.041 * math.sin(math.radians(a))) for a in range(286, 73, -8)]
    square = [(-0.043, -0.043), (0.043, -0.043), (0.043, 0.043), (-0.043, 0.043)]
    return {"Shapes": [plate(square, 0.016, BLUE, 0.004, (0.024, 0.01, -0.018)), plate(outer + inner, 0.016, YELLOW, 0.004, (-0.012, -0.012, 0.014))]}


def beach_ball(r, colours, slices=6):
    """A ball of slices from pole to pole, in turn in each of the colours."""
    made, wide, high = [], 8, 24
    for i in range(slices):
        shape = bmesh.new()
        grid = []
        for row in range(high + 1):
            up = math.pi * (row / high - 0.5)
            ring = [2 * math.pi * (i + k / wide) / slices for k in range(wide + 1)] if 0 < row < high else [0.0]
            grid.append([shape.verts.new((r * math.cos(up) * math.cos(t), r * math.cos(up) * math.sin(t), r * math.sin(up))) for t in ring])
        for one, two in zip(grid, grid[1:]):
            for k in range(wide):
                shape.faces.new(dict.fromkeys((one[k % len(one)], one[(k + 1) % len(one)], two[(k + 1) % len(two)], two[k % len(two)])))
        made.append(solid("slice", shape))
        paint(made[-1], linear(colours[i % len(colours)]))
    return made


def play_ball():
    """The ball before the seven stones it is thrown at. Red and yellow both stand out from the bubble's white."""
    ball = beach_ball(0.0415, [RED, YELLOW])
    stones = []
    for i in range(7):
        wide = 0.04 - 0.003 * i
        stones.append(turned(rounded([(0, i * 0.0165), (wide, i * 0.0165), (wide, (i + 1) * 0.0165), (0, (i + 1) * 0.0165)], 0.0072, 3), "41559c" if i % 2 else CREAM, sides=28))
    return {"Ball": [place(ball, (-0.029, -0.026, -0.021), (0.75, 0.45, 0.2))], "Stones": [place(stones, (0.034, 0.012, -0.062))]}


def swept(corners, radius):
    """The outline of a disc rolled round the corners (anticlockwise)."""
    points = []
    for before, here, after in zip(corners[-1:] + corners, corners, corners[1:] + corners[:1]):
        first = math.atan2(here[1] - before[1], here[0] - before[0]) - math.pi / 2
        last = math.atan2(after[1] - here[1], after[0] - here[0]) - math.pi / 2
        last += 2 * math.pi if last < first else 0
        steps = max(2, round((last - first) / 0.2))
        points += [(here[0] + radius * math.cos(a), here[1] + radius * math.sin(a)) for a in (first + (last - first) * i / steps for i in range(steps + 1))]
    return points


def stop():
    """The paused game's cross."""
    return {"Cross": [place([plate(swept([(-0.058, 0), (0.058, 0)], 0.02), 0.022, INK, 0.008)], turn=(0, turn, 0)) for turn in (math.pi / 4, -math.pi / 4)]}


def resume():
    """Its play arrow, its weight in the middle."""
    return {"Arrow": [plate(swept([(-0.029, -0.044), (0.055, 0), (-0.029, 0.044)], 0.016), 0.022, INK, 0.008)]}


GAMES = {make.__name__: make for make in (shelf, dots, turn_to_fit, butterflies, real_life, odd_color, stir, play_ball, stop, resume)}
parser = argparse.ArgumentParser()
parser.add_argument("--only", choices=GAMES)
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
for name in [args.only] if args.only else GAMES:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = []
    for part, pieces in GAMES[name]().items():
        parts.append(join(pieces))
        parts[-1].name = parts[-1].data.name = part
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_yup=True, export_vertex_color="ACTIVE",
                              export_materials="EXPORT", export_texcoords=False, export_animations=False)
    print(f"GAME {name}: {[sum(len(f.vertices) - 2 for f in p.data.polygons) for p in parts]} triangles, {[tuple(round(d, 3) for d in p.dimensions) for p in parts]}")
