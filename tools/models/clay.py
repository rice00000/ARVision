"""Shapes and paint shared by the scripts here: smooth, one plain colour a part, no textures. The game gives the
materials their look by name: "soft" and "eye" (content/pets/), "metal" (entry/fx/metal.gdshader)."""

import math

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector


class Ball:
    """An ellipsoid of the soft body, or a coloured shell on it."""

    def __init__(self, bone, at, size, colour="main", turn=(0, 0, 0)):
        self.bone, self.at, self.size, self.colour = bone, Vector(at), Vector(size), colour
        self.turn = Matrix.Rotation(turn[2], 3, "Z") @ Matrix.Rotation(turn[1], 3, "Y") @ Matrix.Rotation(turn[0], 3, "X")

    def distance(self, point):
        """How far out the point lies: 1 on the surface."""
        local = self.turn.transposed() @ (point - self.at)
        return math.sqrt(sum((local[i] / self.size[i]) ** 2 for i in range(3)))


def linear(hex_colour):
    channels = [int(hex_colour[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return (*[c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels], 1.0)


def ellipsoid(ball, segments=16, rings=10):
    mesh = bpy.data.meshes.new("ball")
    shape = bmesh.new()
    bmesh.ops.create_uvsphere(shape, u_segments=segments, v_segments=rings, radius=1.0)
    bmesh.ops.transform(shape, matrix=Matrix.LocRotScale(ball.at, ball.turn.to_quaternion(), ball.size), verts=shape.verts)
    shape.to_mesh(mesh)
    shape.free()
    thing = bpy.data.objects.new("ball", mesh)
    bpy.context.collection.objects.link(thing)
    return thing


def active(thing):
    bpy.ops.object.select_all(action="DESELECT")
    thing.select_set(True)
    bpy.context.view_layer.objects.active = thing


def join(things):
    active(things[0])
    for thing in things:
        thing.select_set(True)
    bpy.ops.object.join()
    return bpy.context.view_layer.objects.active


def modify(thing, kind, **settings):
    active(thing)
    modifier = thing.modifiers.new(kind, kind)
    for key, value in settings.items():
        setattr(modifier, key, value)
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def paint(thing, colour, look="soft"):
    mesh = thing.data
    layer = mesh.color_attributes.get("Color") or mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    layer.data.foreach_set("color", list(colour) * len(mesh.vertices))
    mesh.materials.clear()
    mesh.materials.append(material(look))
    for face in mesh.polygons:
        face.use_smooth = True


def material(name):
    known = bpy.data.materials.get(name)
    if known:
        return known
    made = bpy.data.materials.new(name)
    made.use_nodes = True
    made.use_backface_culling = True
    shader = next(node for node in made.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    shader.inputs["Roughness"].default_value = 0.18 if name == "eye" else 0.8
    colour = made.node_tree.nodes.new("ShaderNodeVertexColor")
    colour.layer_name = "Color"
    made.node_tree.links.new(colour.outputs["Color"], shader.inputs["Base Color"])
    return made


def solid(name, shape):
    mesh = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(shape, faces=shape.faces)
    shape.to_mesh(mesh)
    shape.free()
    thing = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(thing)
    return thing


def turned(profile, colour, at=(0, 0, 0), sides=40):
    """What a potter's wheel makes: (radius, height) points from the axis round and back to it."""
    shape = bmesh.new()
    rings = [[shape.verts.new((r * math.cos(a), r * math.sin(a), z)) for a in (2 * math.pi * i / sides for i in range(sides))]
             if r > 0 else [shape.verts.new((0, 0, z))] for r, z in profile]
    for one, two in zip(rings, rings[1:]):
        for i in range(sides):
            corners = dict.fromkeys((one[i % len(one)], one[(i + 1) % len(one)], two[(i + 1) % len(two)], two[i % len(two)]))
            shape.faces.new(corners)
    thing = solid("turned", shape)
    thing.data.transform(Matrix.Translation(at))
    paint(thing, linear(colour))
    return thing


def rounded(points, radius=0.02, steps=4):
    """The profile with its corners rounded (the first and last points stay)."""
    out = [points[0]]
    for before, here, after in zip(points, points[1:], points[2:]):
        a, b, c = Vector(before), Vector(here), Vector(after)
        cut_a = b + (a - b).normalized() * min(radius, (a - b).length * 0.49)
        cut_c = b + (c - b).normalized() * min(radius, (c - b).length * 0.49)
        for step in range(steps + 1):
            t = step / steps
            out.append(tuple((1 - t) ** 2 * cut_a + 2 * t * (1 - t) * b + t * t * cut_c))
    return out + [points[-1]]


def box(size, at, colour, round_by=0.03, turn=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1)
    thing = bpy.context.view_layer.objects.active
    thing.data.transform(Matrix.Diagonal((*size, 1)))
    modify(thing, "BEVEL", width=round_by, segments=4)
    thing.data.transform(Matrix.Translation(at) @ Euler(turn).to_matrix().to_4x4())
    paint(thing, linear(colour))
    return thing


def ring(major, minor, at, colour, squash=1.0, turn=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=36, minor_segments=12)
    thing = bpy.context.view_layer.objects.active
    thing.data.transform(Matrix.Translation(at) @ Euler(turn).to_matrix().to_4x4() @ Matrix.Diagonal((1, 1, squash, 1)))
    paint(thing, linear(colour))
    return thing


def blob(at, size, colour, segments=24, rings=16):
    thing = ellipsoid(Ball("", at, size), segments, rings)
    paint(thing, linear(colour))
    return thing


def tube(points, radius, colour, sides=10, flat=1.0):
    """A bent rod along points; flat < 1 squeezes it across its height."""
    shape = bmesh.new()
    points = [Vector(p) for p in points]
    rows, side = [], None
    for i, point in enumerate(points):
        along = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        if i == 0:
            side = along.cross(Vector((0, 0, 1))) if abs(along.z) < 0.95 else Vector((0, 1, 0))
        side = (side - along * side.dot(along)).normalized()   # carried along the bend, so it never twists
        up = side.cross(along)
        r = radius(i / (len(points) - 1)) if callable(radius) else radius
        rows.append([shape.verts.new(point + side * r * math.cos(a) + up * r * flat * math.sin(a))
                     for a in (2 * math.pi * k / sides for k in range(sides))])
    for one, two in zip(rows, rows[1:]):
        for k in range(sides):
            shape.faces.new((one[k], one[(k + 1) % sides], two[(k + 1) % sides], two[k]))
    shape.faces.new(rows[0])
    shape.faces.new(rows[-1])
    thing = solid("tube", shape)
    paint(thing, linear(colour))
    return thing


def fit(parts, size):
    """Exactly the game's size (its x, y up, z), resting on zero, centred."""
    corners = [v.co for part in parts for v in part.data.vertices]
    low, high = (Vector([pick(corner[i] for corner in corners) for i in range(3)]) for pick in (min, max))
    wanted = (size[0], size[2], size[1])
    middle = Vector(((low[0] + high[0]) / 2, (low[1] + high[1]) / 2, low[2]))
    for part in parts:
        part.data.transform(Matrix.Diagonal((*(wanted[i] / (high[i] - low[i]) for i in range(3)), 1)) @ Matrix.Translation(-middle))
