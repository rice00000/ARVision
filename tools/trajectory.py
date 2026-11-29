"""Collect and inspect ARVision trajectory recordings."""

import argparse
from collections import Counter
from contextlib import ExitStack
import csv
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile

import godot
from frames import adb

MAGIC = b"ARVTRJ01"
VERSION = 1
EXTENSION = ".arvtrj"
PACKAGE = "edu.mit.arvision"
OUT = godot.ROOT / "build" / "trajectory"
MAX_BLOCK_BYTES = 4 * 1024 * 1024
BLOCK_HEADER = struct.Struct("<I")
RECORD_HEADER = struct.Struct("<BI")
FRAME_HEADER = struct.Struct("<QI21f2B")
JOINT = struct.Struct("<B7f")
OBJECT_COUNT = struct.Struct("<H")
OBJECT = struct.Struct("<I7f")
COMPACT_FRAME_HEADER = struct.Struct("<QI3h")
COMPACT_JOINT = struct.Struct("<B3h")
COMPACT_OBJECT = struct.Struct("<I3h")
JOINTS_PER_HAND = 26
JOINT_BYTES = 2 * JOINTS_PER_HAND * JOINT.size
COMPACT_JOINTS = (0, 10, 5)
POSITION_ABSENT = -32768
JOINT_POSITION_VALID = 4
JOINT_ORIENTATION_VALID = 1
AIM_VALID = 4
POSE_COLUMNS = ("x", "y", "z", "qx", "qy", "qz", "qw")
SIDES = ("left", "right")
COMPONENT = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.-]*")


def decode_frame(payload):
    object_count_offset = FRAME_HEADER.size + JOINT_BYTES
    object_offset = object_count_offset + OBJECT_COUNT.size
    if len(payload) < object_offset:
        raise ValueError("short frame")
    object_count, = OBJECT_COUNT.unpack_from(payload, object_count_offset)
    if len(payload) != object_offset + object_count * OBJECT.size:
        raise ValueError("frame size disagrees with its object count")
    header = FRAME_HEADER.unpack_from(payload)
    joints = list(JOINT.iter_unpack(payload[FRAME_HEADER.size:object_count_offset]))
    return {
        "event": "frame",
        "t_us": header[0],
        "seq": header[1],
        "head": header[2:9],
        "aim": (header[9:16], header[16:23]),
        "input": header[23:25],
        "hands": (joints[:JOINTS_PER_HAND], joints[JOINTS_PER_HAND:]),
        "objects": list(OBJECT.iter_unpack(payload[object_offset:])),
    }


def _metres(coordinates):
    return tuple(None if value == POSITION_ABSENT else value / 1000 for value in coordinates)


def decode_compact_frame(payload):
    hand_size = len(COMPACT_JOINTS)
    count_offset = COMPACT_FRAME_HEADER.size + 2 * hand_size * COMPACT_JOINT.size
    object_offset = count_offset + OBJECT_COUNT.size
    if len(payload) < object_offset:
        raise ValueError("short compact frame")
    object_count, = OBJECT_COUNT.unpack_from(payload, count_offset)
    if len(payload) != object_offset + object_count * COMPACT_OBJECT.size:
        raise ValueError("compact frame size disagrees with its object count")
    t_us, seq, *head = COMPACT_FRAME_HEADER.unpack_from(payload)
    joints = [(flags, *_metres(position))
              for flags, *position in COMPACT_JOINT.iter_unpack(payload[COMPACT_FRAME_HEADER.size:count_offset])]
    return {
        "event": "frame",
        "encoding": "compact",
        "t_us": t_us,
        "seq": seq,
        "head": _metres(head),
        "hands": (joints[:hand_size], joints[hand_size:]),
        "objects": [(object_id, *_metres(position))
                    for object_id, *position in COMPACT_OBJECT.iter_unpack(payload[object_offset:])],
    }


def decode_block(data):
    block = memoryview(data)
    cursor = 0
    while cursor < len(block):
        if len(block) - cursor < RECORD_HEADER.size:
            raise ValueError("short record header")
        kind, size = RECORD_HEADER.unpack_from(block, cursor)
        cursor += RECORD_HEADER.size
        end = cursor + size
        if end > len(block):
            raise ValueError("record extends beyond its block")
        payload = block[cursor:end]
        cursor = end
        if kind == 2:
            yield decode_frame(payload)
        elif kind == 3:
            yield decode_compact_frame(payload)
        elif kind == 1:
            event = json.loads(payload.tobytes().decode("utf-8"))
            if (not isinstance(event, dict) or not isinstance(event.get("event"), str)
                    or type(event.get("t_us")) is not int or event["t_us"] < 0):
                raise ValueError("event lacks a name or timestamp")
            yield event
        else:
            raise ValueError(f"unknown record kind {kind}")


def records(file, on_truncated):
    """Read ordered records, recovering the complete blocks before a short tail."""
    if file.read(len(MAGIC)) != MAGIC:
        raise ValueError("unsupported trajectory header (expected ARVTRJ01)")
    while True:
        offset = file.tell()
        prefix = file.read(BLOCK_HEADER.size)
        if not prefix:
            return
        if len(prefix) != BLOCK_HEADER.size:
            on_truncated(offset)
            return
        size, = BLOCK_HEADER.unpack(prefix)
        if not 0 < size <= MAX_BLOCK_BYTES:
            raise ValueError(f"invalid block size {size} at byte {offset}")
        block = file.read(size)
        if len(block) != size:
            on_truncated(offset)
            return
        try:
            yield from decode_block(block)
        except ValueError as exc:
            raise ValueError(f"block at byte {offset}: {exc}") from exc


def read_capture(path, on_truncated=None):
    def warn(offset):
        print(f"Incomplete final block at byte {offset} of {path}. Recovered complete blocks.", file=sys.stderr)

    with path.open("rb") as file:
        yield from records(file, on_truncated or warn)


def inspect(path):
    counts = Counter()
    encodings = Counter()
    mode = None
    first_frame = last_frame = last_seq = None
    gaps = 0
    truncated = []
    for record in read_capture(path, truncated.append):
        name = record["event"]
        counts[name] += 1
        if name == "start":
            mode = record.get("mode")
        if name == "frame":
            encodings[record.get("encoding", "full")] += 1
            if first_frame is None:
                first_frame = record["t_us"]
            if last_seq is not None:
                gaps += max(0, record["seq"] - last_seq - 1)
            last_frame = record["t_us"]
            last_seq = record["seq"]
    return {
        "version": VERSION,
        "mode": mode,
        "bytes": path.stat().st_size,
        "frames": counts.pop("frame", 0),
        "frame_encodings": dict(sorted(encodings.items())),
        "frame_span_us": None if first_frame is None else last_frame - first_frame,
        "missing_frame_sequences": gaps,
        "events": dict(sorted(counts.items())),
        "truncated_at_byte": truncated[0] if truncated else None,
    }


def export_replay(path, destination):
    if path.resolve() == destination.resolve():
        raise ValueError("replay output must differ from the recording")
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as folder:
        staged = Path(folder) / destination.name
        with staged.open("w", encoding="utf-8", newline="\n") as output:
            for record in read_capture(path):
                if (record.get("encoding") == "compact"
                        or (record["event"] == "start" and record.get("mode") == "compact")):
                    raise ValueError("Compact trajectories omit aim and rotations. Record in full mode for replay.")
                output.write(json.dumps(record, ensure_ascii=False, allow_nan=False, separators=(",", ":")) + "\n")
        staged.replace(destination)


def export_csv(path, destination):
    destination.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination) as folder:
        staged = Path(folder)
        _write_tables(read_capture(path), staged)
        tables = list(staged.iterdir())
        if any((destination / table.name).resolve() == path.resolve() for table in tables):
            raise ValueError("CSV output must differ from the recording")
        for table in tables:
            table.replace(destination / table.name)


def _pose_cells(pose, position_valid=True, orientation_valid=True):
    position = pose[:3] if position_valid else (None,) * 3
    orientation = pose[3:] if orientation_valid and len(pose) == 7 else (None,) * 4
    return (*position, *orientation)


def _write_tables(capture, directory):
    sample_columns = ("t_us", "segment", "seq")
    with ExitStack() as files:
        def table(name, header):
            file = files.enter_context((directory / f"{name}.csv").open("w", newline="", encoding="utf-8-sig"))
            writer = csv.writer(file)
            writer.writerow(header)
            return writer

        poses = tuple(f"{name}_{axis}" for name in ("head", "left_aim", "right_aim") for axis in POSE_COLUMNS)
        frames = table("frames", (*sample_columns, "left_input", "right_input", *poses))
        joints = table("joints", (*sample_columns, "hand", "joint", "flags", *POSE_COLUMNS))
        objects = table("objects", (*sample_columns, "id", "key", "dynamic", *POSE_COLUMNS))
        events = table("events", ("t_us", "segment", "event", "data_json"))
        segment = ""
        registry = {}
        for entry in capture:
            name = entry["event"]
            time = entry["t_us"]
            if name == "frame":
                common = (time, segment, entry["seq"])
                inputs = entry.get("input", (None, None))
                aims = [aim if bits and bits & AIM_VALID else (None,) * 7
                        for aim, bits in zip(entry.get("aim", ((), ())), inputs)]
                frames.writerow((*common, *inputs, *_pose_cells(entry["head"]), *aims[0], *aims[1]))
                joint_ids = COMPACT_JOINTS if entry.get("encoding") == "compact" else range(JOINTS_PER_HAND)
                for side, hand in zip(SIDES, entry["hands"]):
                    joints.writerows(
                        (*common, side, joint, flags,
                         *_pose_cells(pose, flags & JOINT_POSITION_VALID, flags & JOINT_ORIENTATION_VALID))
                        for joint, (flags, *pose) in zip(joint_ids, hand)
                    )
                objects.writerows((*common, object_id, registry.get(object_id, ""), 1, *_pose_cells(pose))
                                  for object_id, *pose in entry["objects"])
                continue
            if name == "segment":
                segment = entry["segment"]
            if name == "register":
                object_id = entry["id"]
                registry[object_id] = entry["key"]
                if not entry["dynamic"] and "pose" in entry:
                    objects.writerow((time, segment, "", object_id, entry["key"], 0, *entry["pose"]))
            elif name == "remove":
                registry.pop(entry["id"], None)
            data = {key: value for key, value in entry.items() if key not in ("event", "t_us")}
            events.writerow((time, segment, name, json.dumps(data, ensure_ascii=False, separators=(",", ":"))))


def local_profiles():
    if sys.platform == "win32":
        base = Path(os.environ["APPDATA"])
    elif sys.platform == "darwin":
        base = Path.home() / "Library" / "Application Support"
    else:
        base = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local" / "share")
    return base / "Godot" / "app_userdata" / "ARVision" / "profiles"


def _copy_record(source, destination):
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as folder:
        staged = Path(folder) / destination.name
        with staged.open("wb") as output:
            shutil.copyfileobj(source, output)
        staged.replace(destination)


def collect_local(profiles, destination, profile=None):
    for path in sorted(profiles.glob(f"*/trajectory/*{EXTENSION}")):
        origin = path.relative_to(profiles)
        if profile is None or origin.parts[0] == profile:
            target = destination / origin
            if path.resolve() != target.resolve():
                with path.open("rb") as source:
                    _copy_record(source, target)
            yield target


def collect_quest(destination, profile=None, package=PACKAGE):
    if not COMPONENT.fullmatch(package):
        raise ValueError("invalid Android package name")
    command = [adb(), "exec-out", "run-as", package]
    root = PurePosixPath("files/profiles")
    found = subprocess.run([*command, "find", str(root), "-type", "d", "-name", "trajectory"],
                           stdout=subprocess.PIPE, check=True, encoding="utf-8").stdout
    directories = set()
    for line in found.splitlines():
        path = PurePosixPath(line)
        if path.parent.parent != root or path.name != "trajectory":
            continue
        owner = path.parent.name
        if COMPONENT.fullmatch(owner) and (profile is None or owner == profile):
            directories.add(str(path.relative_to(root)))
    if not directories:
        return
    recorded = []
    with subprocess.Popen([*command, "tar", "-C", str(root), "-cf", "-", *sorted(directories)],
                          stdout=subprocess.PIPE) as process, process.stdout as output:
        with tarfile.open(fileobj=output, mode="r|") as archive:
            for member in archive:
                path = PurePosixPath(member.name)
                if (member.isfile() and str(path.parent) in directories and path.suffix == EXTENSION
                        and COMPONENT.fullmatch(path.name)):
                    target = destination.joinpath(*path.parts)
                    with archive.extractfile(member) as source:
                        _copy_record(source, target)
                    recorded.append(target)
        if process.wait():
            raise subprocess.CalledProcessError(process.returncode, process.args)
    yield from sorted(recorded)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("inspect", help="count frames and events, and report recovered tails")
    commands.add_parser("csv", help="export frames, joints, objects and events as CSV")
    commands.add_parser("replay", help="convert a recording to replay JSONL")
    for name in ("inspect", "csv", "replay"):
        commands.choices[name].add_argument("file", type=Path)
    for name in ("csv", "replay"):
        commands.choices[name].add_argument("--out", type=Path)
    for name, help_text in (("local", "copy desktop recordings"), ("pull", "copy Quest recordings over adb")):
        source = commands.add_parser(name, help=help_text)
        source.add_argument("--profile", help="copy only this profile ID")
        source.add_argument("--out", type=Path, default=OUT / ("quest" if name == "pull" else "local"))
    commands.choices["pull"].add_argument("--package", default=PACKAGE)
    args = parser.parse_args()

    try:
        if args.command == "inspect":
            print(json.dumps(inspect(args.file), indent=2))
        elif args.command == "csv":
            destination = args.out or args.file.with_suffix("")
            export_csv(args.file, destination)
            print(destination)
        elif args.command == "replay":
            destination = args.out or args.file.with_suffix(".jsonl")
            export_replay(args.file, destination)
            print(destination)
        else:
            copied = (collect_local(local_profiles(), args.out, args.profile) if args.command == "local"
                      else collect_quest(args.out, args.profile, args.package))
            for path in copied:
                print(path)
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError, tarfile.TarError) as exc:
        parser.exit(1, f"{exc}\n")


if __name__ == "__main__":
    main()
