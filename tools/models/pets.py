"""Builds the pets (content/pets/<name>.glb) in Blender: one soft skinned body each, with its clips.

    blender --background --factory-startup --python-exit-code 1 --python tools/models/pets.py -- [--only dog] [--preview]

Rounded and evenly lit on purpose: children who gained sight late can take each differently lit face, or each
patch of a pattern, for a thing of its own. So: one main colour, big shapes, large high-contrast eyes, and life
from movement. Units: the feet at 0, about 1.7 high (CompanionPet.SIZE scales it); front is -Y here, +Z in Godot.
--preview also renders build/models/<name>_<clip>.png.
"""

import argparse
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).parent))
from clay import Ball, active, ellipsoid, join, linear, modify, paint

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "content" / "pets"
PREVIEW = ROOT / "build" / "models"
FPS = 24
SKIN_TRIANGLES = 2200

# Where the bones start: name -> (parent, joint).
BONES = {
    "root": (None, (0, 0, 0)),
    "body": ("root", (0, 0.05, 0.34)),
    "head": ("body", (0, -0.1, 0.86)),
    "ear.L": ("head", (0.36, -0.08, 1.5)),
    "ear.R": ("head", (-0.36, -0.08, 1.5)),
    "eyes": ("head", (0, -0.55, 1.2)),
    "shut": ("head", (0, -0.55, 1.2)),
    "tongue": ("head", (0, -0.62, 0.93)),
    "tail": ("body", (0, 0.5, 0.5)),
    "tail.tip": ("tail", (0, 0.66, 0.82)),
    "leg.FL": ("root", (0.25, -0.2, 0.36)),
    "leg.FR": ("root", (-0.25, -0.2, 0.36)),
    "leg.BL": ("root", (0.28, 0.27, 0.36)),
    "leg.BR": ("root", (-0.28, 0.27, 0.36)),
}


def both(bone, at, size, colour="main", turn=(0, 0, 0)):
    """The left one and its mirror image."""
    yield Ball(bone + ("L" if bone.endswith((".", "F", "B")) else ""), at, size, colour, turn)
    yield Ball(bone + ("R" if bone.endswith((".", "F", "B")) else ""), (-at[0], at[1], at[2]), size, colour,
               (turn[0], -turn[1], -turn[2]))


def trunk(body=(0.4, 0.45, 0.4), head=(0.56, 0.49, 0.48)):
    return [
        Ball("body", (0, 0.1, 0.52), body),
        Ball("body", (0, -0.06, 0.78), (0.3, 0.3, 0.26)),
        Ball("head", (0, -0.12, 1.16), head),
        *both("leg.F", (0.24, -0.22, 0.27), (0.145, 0.15, 0.2)),
        *both("leg.B", (0.28, 0.26, 0.27), (0.165, 0.18, 0.2)),
    ]


def paws(colour):
    return [*both("leg.F", (0.24, -0.26, 0.115), (0.165, 0.19, 0.115), colour),
            *both("leg.B", (0.28, 0.21, 0.115), (0.18, 0.21, 0.115), colour)]


PETS = {
    "dog": {
        "colours": {"main": "ee7f38", "light": "fff0d8", "dark": "8f3f1e", "collar": "1b8fa6", "tag": "ffd046", "inner": "ff8f9c"},
        "skin": [*trunk(), Ball("tail", (0, 0.55, 0.68), (0.09, 0.1, 0.2), turn=(-0.5, 0, 0)),
                 Ball("tail.tip", (0, 0.66, 0.9), (0.085, 0.09, 0.17), turn=(-0.3, 0, 0))],
        "shells": [
            *paws("light"),
            Ball("body", (0, -0.21, 0.62), (0.23, 0.2, 0.28), "light"),
            Ball("head", (0, -0.52, 1.02), (0.27, 0.2, 0.19), "light"),
            *both("ear.", (0.55, -0.1, 1.17), (0.13, 0.22, 0.38), "dark", (0, -0.2, 0)),
            Ball("tail.tip", (0, 0.68, 1.01), (0.075, 0.08, 0.1), "light"),
        ],
        "ears": (0.44, -0.08, 1.45), "nose": (0.1, 0.07, 0.07), "nose_at": 1.1,
    },
    "cat": {
        "colours": {"main": "8fa8ea", "light": "fbfaff", "collar": "e8455a", "tag": "ffd046", "inner": "ff9fb0"},
        "skin": [*trunk((0.37, 0.43, 0.39), (0.57, 0.47, 0.46)),
                 *both("ear.", (0.33, -0.06, 1.47), (0.2, 0.13, 0.2)), *both("ear.", (0.385, -0.06, 1.62), (0.12, 0.09, 0.17), turn=(0, 0.3, 0)),
                 *both("ear.", (0.425, -0.06, 1.75), (0.06, 0.06, 0.12), turn=(0, 0.3, 0)),
                 Ball("tail", (0, 0.58, 0.62), (0.075, 0.1, 0.26), turn=(-0.45, 0, 0)),
                 Ball("tail.tip", (0, 0.7, 0.98), (0.075, 0.08, 0.26), turn=(0.1, 0, 0))],
        "shells": [
            *paws("light"),
            Ball("body", (0, -0.2, 0.62), (0.21, 0.19, 0.27), "light"),
            *both("head", (0.09, -0.545, 0.99), (0.14, 0.11, 0.11), "light"),
            *both("ear.", (0.365, -0.135, 1.56), (0.09, 0.05, 0.13), "inner", (0, 0.3, 0)),
            Ball("tail.tip", (0, 0.695, 1.14), (0.085, 0.09, 0.13), "light"),
        ],
        "ears": (0.3, -0.06, 1.42), "nose": (0.07, 0.05, 0.05), "nose_at": 1.08, "nose_colour": "inner",
    },
    "panda": {
        "colours": {"main": "fbf7ef", "light": "fbf7ef", "dark": "262a38", "collar": "3aa657", "tag": "ffd046", "inner": "ff9fb0"},
        "skin": [*trunk((0.45, 0.46, 0.42), (0.6, 0.5, 0.49)),
                 Ball("tail", (0, 0.55, 0.52), (0.12, 0.11, 0.12)), Ball("tail.tip", (0, 0.56, 0.54), (0.1, 0.1, 0.1))],
        "shells": [
            *both("leg.F", (0.25, -0.23, 0.22), (0.185, 0.2, 0.22), "dark"),
            *both("leg.B", (0.29, 0.24, 0.2), (0.2, 0.22, 0.2), "dark"),
            *both("ear.", (0.42, -0.06, 1.55), (0.19, 0.12, 0.19), "dark"),
            *both("head", (0.235, -0.5, 1.17), (0.18, 0.1, 0.2), "dark", (0, 0.45, 0)),
        ],
        "ears": (0.38, -0.06, 1.42), "nose": (0.08, 0.055, 0.05), "nose_at": 1.04, "shut_colour": "main",
    },
}


def arc(at, turn, radius=0.095, thick=0.022, steps=10, sides=6):
    """A curved line like the top of a circle: an eye shut and smiling."""
    mesh = bpy.data.meshes.new("arc")
    shape = bmesh.new()
    rings = []
    for step in range(steps + 1):
        angle = math.radians(20 + 140 * step / steps)
        out = Vector((math.cos(angle), 0, math.sin(angle)))
        middle = out * radius - Vector((0, 0, radius * 0.6))
        width = thick * (0.55 + 0.45 * math.sin(math.pi * step / steps))
        rings.append([shape.verts.new(at + turn @ (middle + (out * math.cos(a) + Vector((0, 1, 0)) * math.sin(a)) * width))
                      for a in (2 * math.pi * side / sides for side in range(sides))])
    for one, two in zip(rings, rings[1:]):
        for side in range(sides):
            shape.faces.new((one[side], one[(side + 1) % sides], two[(side + 1) % sides], two[side]))
    for ring in (rings[0], rings[-1]):
        shape.faces.new(ring)
    bmesh.ops.recalc_face_normals(shape, faces=shape.faces)
    shape.to_mesh(mesh)
    shape.free()
    thing = bpy.data.objects.new("arc", mesh)
    bpy.context.collection.objects.link(thing)
    return thing


def rigid(thing, bone):
    thing.vertex_groups.new(name=bone).add(range(len(thing.data.vertices)), 1.0, "REPLACE")


def soft_skin(balls, colour):
    """The balls melted into one body, each vertex following the balls it is nearest to."""
    skin = join([ellipsoid(ball, 32, 20) for ball in balls])
    modify(skin, "REMESH", mode="VOXEL", voxel_size=0.035)
    modify(skin, "SMOOTH", factor=0.5, iterations=10)
    faces = sum(len(face.vertices) - 2 for face in skin.data.polygons)
    modify(skin, "DECIMATE", ratio=min(1.0, SKIN_TRIANGLES / faces))
    groups = {}
    for vertex in skin.data.vertices:
        pull = {}
        for ball in balls:
            pull[ball.bone] = max(pull.get(ball.bone, 0.0), math.exp(-7.0 * ball.distance(vertex.co)))
        whole = sum(pull.values())
        for bone, weight in pull.items():
            if weight / whole > 0.02:
                groups.setdefault(bone, skin.vertex_groups.new(name=bone) if bone not in skin.vertex_groups
                                  else skin.vertex_groups[bone]).add([vertex.index], weight / whole, "REPLACE")
    paint(skin, colour)
    return skin


def on_face(faces, x, z):
    """The point of the face at this place, seen from the front, and which way it faces there."""
    best = None
    for thing in faces:
        hit, at, normal, _ = thing.ray_cast(Vector((x, -3.0, z)), Vector((0, 1, 0)))
        if hit and (best is None or at.y < best[0].y):
            best = (at.copy(), normal.copy())
    return best


def build(name):
    pet = PETS[name]
    colours = {key: linear(value) for key, value in pet["colours"].items()}
    skin = soft_skin(pet["skin"], colours["main"])
    parts, faces = [skin], [skin]
    for ball in pet["shells"]:
        shell = ellipsoid(ball)
        paint(shell, colours[ball.colour])
        rigid(shell, ball.bone)
        parts.append(shell)
        if ball.bone == "head":
            faces.append(shell)

    # Big eyes: a white ring, a dark middle and a glint, so they still read when the picture is a blur.
    for side in (1, -1):
        at, normal = on_face(faces, side * 0.225, 1.2)
        facing = Vector((0, -1, 0)).lerp(normal, 0.5).normalized()
        turn = facing.to_track_quat("-Y", "Z").to_matrix()
        for out, size, colour in ((0.0, (0.135, 0.05, 0.155), (1, 1, 1, 1)), (0.03, (0.1, 0.045, 0.122), linear("14161f")),
                                  (0.066, (0.032, 0.02, 0.036), (1, 1, 1, 1))):
            ball = Ball("eyes", at + facing * out, size)
            if size[0] < 0.05:
                ball.at += turn @ Vector((-0.032, 0, 0.045))   # light from the same side in both eyes
            ball.turn = turn
            eye = ellipsoid(ball, 16, 10)
            paint(eye, colour, "eye")
            rigid(eye, "eyes")
            parts.append(eye)
        lid = arc(at + facing * 0.012, turn)
        paint(lid, colours[pet["shut_colour"]] if "shut_colour" in pet else linear("14161f"))
        rigid(lid, "shut")
        parts.append(lid)

    at, _ = on_face(faces, 0.0, pet["nose_at"])
    nose = ellipsoid(Ball("head", at, pet["nose"]), 14, 8)
    paint(nose, colours[pet["nose_colour"]] if "nose_colour" in pet else linear("14161f"), "eye")
    rigid(nose, "head")
    mouth, _ = on_face(faces, 0.0, pet["nose_at"] - 0.16)
    BONES["tongue"] = ("head", (0, mouth.y + 0.03, mouth.z + 0.03))
    tongue = ellipsoid(Ball("tongue", mouth + Vector((0, -0.015, -0.05)), (0.075, 0.04, 0.09)), 12, 8)
    paint(tongue, colours["inner"])
    rigid(tongue, "tongue")

    bpy.ops.mesh.primitive_torus_add(major_radius=0.315, minor_radius=0.05, major_segments=24, minor_segments=8,
                                     location=(0, -0.075, 0.79), rotation=(0.18, 0, 0))
    collar = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    paint(collar, colours["collar"])
    rigid(collar, "body")
    tag = ellipsoid(Ball("body", (0, -0.41, 0.7), (0.075, 0.03, 0.075)), 14, 8)
    paint(tag, colours["tag"])
    rigid(tag, "body")

    whole = join(parts + [nose, tongue, collar, tag])
    whole.name = whole.data.name = name
    x, y, z = pet["ears"]
    BONES["ear.L"], BONES["ear.R"] = ("head", (x, y, z)), ("head", (-x, y, z))
    rig = skeleton()
    whole.parent = rig
    whole.modifiers.new("rig", "ARMATURE").object = rig
    return whole, rig


def skeleton():
    data = bpy.data.armatures.new("rig")
    rig = bpy.data.objects.new("rig", data)
    bpy.context.collection.objects.link(rig)
    active(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (parent, at) in BONES.items():
        bone = data.edit_bones.new(name)
        bone.head = Vector(at)
        bone.tail = Vector(at) + Vector((0, 0, 0.15))   # all upright: every bone's axes are the pet's own
        bone.roll = 0.0
        if parent:
            bone.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="POSE")
    for bone in rig.pose.bones:
        bone.rotation_mode = "XYZ"
    return rig


# -- moving -----------------------------------------------------------------------------
#
# A bone's own axes (upright bones, roll 0): x = the pet's left, y = up, z = its front.
# So turning about x nods, about y looks aside, about z tilts.

def wave(t, seconds, times=1, late=0.0):
    """A loop: `times` swings in the clip, starting `late` of a swing later."""
    return math.sin(2 * math.pi * (t / seconds * times - late))


def bump(t, at, wide):
    """0, up to 1 at `at`, and back to 0."""
    return math.cos(min(1.0, abs(t - at) / wide) * math.pi / 2) ** 2 if abs(t - at) < wide else 0.0


def blink(t, *moments):
    return 1.0 - 0.92 * max(bump(t, moment, 0.11) for moment in moments)


AWAY = {"scale": (0.01, 0.01, 0.01)}
SMILE = {"eyes": AWAY, "shut": {"scale": (1, 1, 1)}}
ASLEEP = {"eyes": AWAY, "shut": {"scale": (1, 1, 1), "turn": (0, 0, math.pi)}}   # the curve hangs down


def idle(t, seconds):
    breath = wave(t, seconds, 2)
    look = bump(t, 3.3, 1.1)   # now and then its head goes to one side, as if listening
    return {
        "body": {"scale": (1 - 0.008 * breath, 1 + 0.022 * breath, 1 - 0.008 * breath)},
        "head": {"turn": (0.025 * wave(t, seconds, 2, 0.12), 0.05 * wave(t, seconds), 0.16 * look), "move": (0, 0.008 * breath, 0)},
        "ear.L": {"turn": (0, 0, 0.03 * wave(t, seconds, 2, 0.2) - 0.35 * bump(t, 2.55, 0.16))},
        "ear.R": {"turn": (0, 0, -0.03 * wave(t, seconds, 2, 0.2) + 0.2 * look)},
        "eyes": {"scale": (1, blink(t, 1.2, 4.2), 1)},
        "tail": {"turn": (0, 0, 0.22 * wave(t, seconds, 3))},
        "tail.tip": {"turn": (0, 0, 0.26 * wave(t, seconds, 3, 0.12))},
    }


def ask(t, seconds):
    """It leans up, head on one side, paw lifted: it wants something."""
    call = wave(t, seconds, 2)
    return {
        "body": {"turn": (-0.1, 0, 0), "scale": (0.99, 1.03 + 0.015 * call, 0.99)},
        "head": {"turn": (-0.1 + 0.05 * call, 0, 0.24), "move": (0, 0.03 + 0.012 * call, 0)},
        "ear.L": {"turn": (0, 0, 0.16 + 0.05 * call)},
        "ear.R": {"turn": (0, 0, -0.16 - 0.05 * call)},
        "eyes": {"scale": (1.08, 1.1 * blink(t, 1.1), 1)},
        "leg.FL": {"turn": (-0.75 - 0.3 * call, 0, 0.1), "move": (0, 0.1 + 0.03 * call, 0.06)},
        "tail": {"turn": (0, 0, 0.4 * wave(t, seconds, 4))},
        "tail.tip": {"turn": (0, 0, 0.35 * wave(t, seconds, 4, 0.12))},
    }


def glad(t, seconds):
    """Two hops a clip, squashed when it lands, stretched on the way up."""
    beat = (t / seconds * 2) % 1.0
    air = math.sin(beat / 0.62 * math.pi) if beat < 0.62 else 0.0
    squash = bump(beat, 0.76, 0.16) + bump(beat, 0.0, 0.08) * 0.4
    side = 1 if t < seconds / 2 else -1
    tuck = 0.5 * air
    return {
        "root": {"move": (0, 0.42 * air, 0), "turn": (0, 0, 0.09 * side * air),
                 "scale": (1 + 0.1 * squash - 0.03 * air, 1 - 0.16 * squash + 0.05 * air, 1 + 0.1 * squash - 0.03 * air)},
        "head": {"turn": (-0.16 * air + 0.12 * squash, 0, 0.13 * side * air)},
        "ear.L": {"turn": (0, 0, 0.55 * air - 0.25 * squash)},
        "ear.R": {"turn": (0, 0, -0.55 * air + 0.25 * squash)},
        **(SMILE if air > 0.25 else {}),
        "tongue": {"scale": (1, 1, 1)},
        "leg.FL": {"turn": (-tuck, 0, 0)}, "leg.FR": {"turn": (-tuck, 0, 0)},
        "leg.BL": {"turn": (tuck, 0, 0)}, "leg.BR": {"turn": (tuck, 0, 0)},
        "tail": {"turn": (0, 0, 0.6 * wave(t, seconds, 5))},
        "tail.tip": {"turn": (0, 0, 0.5 * wave(t, seconds, 5, 0.12))},
    }


def stroked(t, seconds):
    """Eyes shut, it pushes its head up into the finger."""
    lean = wave(t, seconds)
    return {
        "body": {"scale": (1.02, 0.97 + 0.012 * lean, 1.02), "turn": (0, 0, 0.05 * lean)},
        "head": {"turn": (-0.2, 0, 0.16 * lean), "move": (0, 0.012 * lean, 0)},
        "ear.L": {"turn": (0, 0, -0.28)}, "ear.R": {"turn": (0, 0, 0.28)},
        **SMILE,
        "tail": {"turn": (0, 0, 0.35 * wave(t, seconds, 2))},
        "tail.tip": {"turn": (0, 0, 0.35 * wave(t, seconds, 2, 0.12))},
    }


def sleep(t, seconds):
    """Down on its belly, chin on its paws, breathing slowly."""
    breath = wave(t, seconds)
    return {
        "root": {"move": (0, -0.17, 0)},
        "body": {"scale": (1.04 + 0.012 * breath, 0.92 + 0.035 * breath, 1.02)},
        "head": {"turn": (-0.3 + 0.012 * breath, 0, 0.14), "move": (0, -0.33, 0.2)},
        "ear.L": {"turn": (0, 0, -0.2)}, "ear.R": {"turn": (0, 0, 0.2)},
        **ASLEEP,
        "leg.FL": {"turn": (-1.35, 0, 0), "move": (0.05, -0.07, 0.12)}, "leg.FR": {"turn": (-1.35, 0, 0), "move": (-0.05, -0.07, 0.12)},
        "leg.BL": {"turn": (-1.2, 0, 0), "move": (0.1, -0.06, 0)}, "leg.BR": {"turn": (-1.2, 0, 0), "move": (-0.1, -0.06, 0)},
        "tail": {"turn": (0.5, 0, 0.5)}, "tail.tip": {"turn": (0, 0, 0.5)},
    }


CLIPS = {"idle": (idle, 5.0), "ask": (ask, 2.0), "glad": (glad, 1.25), "stroked": (stroked, 1.6), "sleep": (sleep, 4.0)}
STILL = {"tongue": AWAY, "shut": AWAY}   # out of sight, unless a clip shows them


def animate(rig):
    rig.animation_data_create()
    for name, (pose, seconds) in CLIPS.items():
        rig.animation_data.action = bpy.data.actions.new(name)
        rig.animation_data.action.use_fake_user = True
        frames = round(seconds * FPS)
        for frame in range(0, frames + 1):
            set_pose(rig, pose(frame / FPS % seconds, seconds))
            for bone in rig.pose.bones:
                for path in ("location", "rotation_euler", "scale"):
                    bone.keyframe_insert(path, frame=frame)
    rig.animation_data.action = None
    set_pose(rig, {})


def set_pose(rig, pose):
    for bone in rig.pose.bones:
        wanted = {**STILL.get(bone.name, {}), **pose.get(bone.name, {})}
        bone.location = wanted.get("move", (0, 0, 0))
        bone.rotation_euler = wanted.get("turn", (0, 0, 0))
        bone.scale = wanted.get("scale", (1, 1, 1))


def export(name):
    """The file's resting pose is the open-eyed one (STILL), so a pet that plays no clip looks right too."""
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_yup=True,
                              export_animation_mode="ACTIONS", export_rest_position_armature=False,
                               export_vertex_color="ACTIVE", export_force_sampling=True,
                              export_optimize_animation_size=True, export_materials="EXPORT", export_texcoords=False)


def preview(name, rig):
    PREVIEW.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.render.resolution_x = scene.render.resolution_y = 420
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("room")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.75, 0.72, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.8
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle = 1.6, 0.6
    sun.rotation_euler = (0.7, -0.5, 0.2)
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.location = (1.7, -4.2, 2.6)
    camera.rotation_euler = (Vector((0, 0, 0.82)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.lens = 58
    bpy.ops.mesh.primitive_plane_add(size=30)
    floor = bpy.context.view_layer.objects.active
    floor.data.materials.append(bpy.data.materials.new("floor"))
    floor.data.materials[0].use_nodes = True
    next(node for node in floor.data.materials[0].node_tree.nodes if node.type == "BSDF_PRINCIPLED") \
        .inputs["Base Color"].default_value = linear("2c5f6b")
    for thing in (sun, camera):
        scene.collection.objects.link(thing)
    scene.camera = camera
    for clip, moment in (("idle", 0.4), ("ask", 0.3), ("glad", 0.2), ("stroked", 0.4), ("sleep", 1.0)):
        pose, seconds = CLIPS[clip]
        set_pose(rig, pose(moment, seconds))
        scene.render.filepath = str(PREVIEW / f"{name}_{clip}.png")
        bpy.ops.render.render(write_still=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", choices=sorted(PETS))
    parser.add_argument("--preview", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    for name in [args.only] if args.only else PETS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.context.scene.render.fps = FPS
        whole, rig = build(name)
        animate(rig)
        export(name)
        whole.data.calc_loop_triangles()
        print(f"PET {name}: {len(whole.data.loop_triangles)} triangles, {(OUT / (name + '.glb')).stat().st_size // 1024} KB")
        if args.preview:
            preview(name, rig)


main()
