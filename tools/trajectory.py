"""Collect and inspect ARVision trajectory recordings."""

import argparse
import base64
from collections import Counter
from contextlib import ExitStack
import csv
from decimal import Decimal
from itertools import chain
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile

from google.protobuf import descriptor_pb2, descriptor_pool, message_factory
from google.protobuf.message import DecodeError
from mcap.exceptions import EndOfFile, McapError
from mcap.records import Channel, Chunk, Message, Schema
from mcap.stream_reader import StreamReader, breakup_chunk
from mcap.writer import Writer

import godot
from frames import adb

MAGIC = b"\x89MCAP0\r\n"
VERSION = 0
EXTENSION = ".mcap"
PACKAGE = "edu.mit.arvision"
OUT = godot.ROOT / "build" / "trajectory"
EVENT_TOPIC = "/arvision/events"
FULL_TOPIC = "/arvision/full"
COMPACT_TOPIC = "/arvision/compact"
FRAME_TYPES = {FULL_TOPIC: "arvision.FullFrame", COMPACT_TOPIC: "arvision.CompactFrame"}
EVENT_SCHEMA = (
    b'{"type":"object","properties":{"event":{"type":"string"},"t_us":{"type":"integer","minimum":0},'
    b'"round_id":{"type":"string"}},"required":["event","t_us"]}'
)
SCHEMA_CONSTANT = godot.ROOT / "modules" / "trajectory" / "mcap_schema.gd"
JOINTS_PER_HAND = 26
COMPACT_JOINTS = (0, 10, 5)
POSITION_ABSENT = -32768
JOINT_POSITION_VALID = 4
JOINT_ORIENTATION_VALID = 1
AIM_VALID = 4
POSE_COLUMNS = ("x", "y", "z", "qx", "qy", "qz", "qw")
SIDES = ("left", "right")
COMPONENT = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.-]*")


class _ExactReads:
    """StreamReader's read adapter requires complete records before decoding."""

    def __init__(self, file):
        self.file = file

    def read(self, size):
        data = self.file.read(size)
        if len(data) != size:
            raise EndOfFile()
        return data


def _schemas(data):
    descriptor = descriptor_pb2.FileDescriptorSet.FromString(data)
    pool = descriptor_pool.DescriptorPool()
    for file in descriptor.file:
        pool.Add(file)
    return pool


def _frame_class(pool, topic):
    return message_factory.GetMessageClass(pool.FindMessageTypeByName(FRAME_TYPES[topic]))


def _descriptor_bytes():
    match = re.search(r'DESCRIPTOR_HEX := "([0-9a-f]+)"', SCHEMA_CONSTANT.read_text(encoding="utf-8"))
    if match is None:
        raise ValueError("Missing compiled trajectory descriptor")
    return bytes.fromhex(match[1])


def _metres(coordinates):
    return tuple(None if value == POSITION_ABSENT else value / 1000 for value in coordinates)


def _coordinates(values, width):
    return [tuple(values[i:i + width]) for i in range(0, len(values), width)]


def _decode_frame(topic, row, t_us, sequence):
    frame = {"event": "frame", "t_us": t_us, "seq": sequence}
    if topic == FULL_TOPIC:
        joint_poses = row.joint_poses
        object_poses = row.object_poses
        head = tuple(row.head)
        aims = (tuple(row.left_aim), tuple(row.right_aim))
        if len(head) != 7 or any(len(aim) != 7 for aim in aims):
            raise ValueError("Full frame head and aim must contain seven values")
        frame.update(head=head, aim=aims, input=(row.left_input, row.right_input))
        hand_size = JOINTS_PER_HAND
        width = 7
    else:
        joint_poses = row.joint_xyz_mm
        object_poses = row.object_xyz_mm
        if len(row.head_mm) != 3:
            raise ValueError("Compact frame head must contain three axes")
        frame.update(encoding="compact", head=_metres(row.head_mm))
        hand_size = len(COMPACT_JOINTS)
        width = 3
    if len(row.joint_flags) != 2 * hand_size or len(joint_poses) != 2 * hand_size * width:
        raise ValueError("Wrong number of joint flags or coordinates")
    if len(object_poses) != len(row.object_ids) * width:
        raise ValueError("Frame coordinates disagree with the object count")
    joints = _coordinates(joint_poses, width)
    objects = _coordinates(object_poses, width)
    if topic == COMPACT_TOPIC:
        joints = [_metres(pose) for pose in joints]
        objects = [_metres(pose) for pose in objects]
    hands = [(flags, *pose) for flags, pose in zip(row.joint_flags, joints)]
    frame.update(hands=(hands[:hand_size], hands[hand_size:]),
                 objects=[(object_id, *pose) for object_id, pose in zip(row.object_ids, objects)])
    return frame


def _mcap_records(file, on_truncated):
    if file.read(len(MAGIC)) != MAGIC:
        raise ValueError("Expected an MCAP recording. Run migrate to convert a legacy .arvtrj recording.")
    file.seek(0)
    stream = StreamReader(_ExactReads(file), emit_chunks=True, validate_crcs=True,
                          record_size_limit=64 * 1024 * 1024).records
    while True:
        offset = file.tell()
        try:
            record = next(stream)
        except StopIteration:
            return
        except EndOfFile:
            on_truncated(offset)
            return
        if isinstance(record, Chunk):
            yield from breakup_chunk(record, validate_crc=True)
        else:
            yield record


def records(file, on_truncated):
    """Read complete MCAP records in physical order, including equal-time records."""
    channels = {}
    schemas = {}
    decoders = {}
    epoch = None
    for record in _mcap_records(file, on_truncated):
        if isinstance(record, Schema):
            schemas[record.id] = record
        elif isinstance(record, Channel):
            channels[record.id] = record
        elif isinstance(record, Message):
            channel = channels[record.channel_id]
            if channel.topic == EVENT_TOPIC:
                event = json.loads(record.data)
                if (not isinstance(event, dict) or not isinstance(event.get("event"), str)
                        or type(event.get("t_us")) is not int or event["t_us"] < 0):
                    raise ValueError("Trajectory event lacks a name or relative timestamp")
                if event["event"] == "start":
                    epoch = record.log_time - event["t_us"] * 1000
                yield event
            elif channel.topic in FRAME_TYPES:
                if epoch is None:
                    raise ValueError("Trajectory frame precedes its start event")
                if channel.id not in decoders:
                    schema = schemas[channel.schema_id]
                    if (schema.encoding != "protobuf" or channel.message_encoding != "protobuf"
                            or schema.name != FRAME_TYPES[channel.topic]):
                        raise ValueError(f"Unexpected protobuf schema for {channel.topic}")
                    decoders[channel.id] = _frame_class(_schemas(schema.data), channel.topic)
                row = decoders[channel.id].FromString(record.data)
                yield _decode_frame(channel.topic, row, (record.log_time - epoch) // 1000, record.sequence)


def read_capture(path, on_truncated=None):
    def warn(offset):
        print(f"Incomplete MCAP tail at byte {offset} of {path}. Recovered complete records.", file=sys.stderr)

    with path.open("rb") as file:
        yield from records(file, on_truncated or warn)


def _millimetres(coordinates):
    return (POSITION_ABSENT if value is None else round(value * 1000) for value in coordinates)


def _encode_frame(frame, frame_class):
    joints = [joint for hand in frame["hands"] for joint in hand]
    objects = frame["objects"]
    shared = {"joint_flags": bytes(joint[0] for joint in joints), "object_ids": [obj[0] for obj in objects]}
    if frame.get("encoding") == "compact":
        legacy_joints = (value for joint in joints for value in joint[1:])
        legacy_objects = (value for obj in objects for value in obj[1:])
        message = frame_class(head_mm=_millimetres(frame["head"]),
                              joint_xyz_mm=_millimetres(legacy_joints),
                              object_xyz_mm=_millimetres(legacy_objects), **shared)
    else:
        message = frame_class(head=frame["head"], left_aim=frame["aim"][0], right_aim=frame["aim"][1],
                              left_input=frame["input"][0], right_input=frame["input"][1],
                              joint_poses=(value for joint in joints for value in joint[1:]),
                              object_poses=(value for obj in objects for value in obj[1:]), **shared)
    return message.SerializeToString()


def migrate(path, destination):
    from trajectory_legacy import read_capture as read_legacy

    if path.resolve() == destination.resolve():
        raise ValueError("MCAP output must differ from the legacy recording")
    source = read_legacy(path)
    start = next(source, None)
    if start is None or start["event"] != "start" or "utc_unix" not in start:
        raise ValueError("Legacy recording must begin with a dated start event")
    start_ns = round(Decimal(str(start["utc_unix"])) * 1_000_000_000)
    epoch = start_ns - start["t_us"] * 1000
    descriptor = _descriptor_bytes()
    pool = _schemas(descriptor)
    types = {topic: _frame_class(pool, topic) for topic in FRAME_TYPES}
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as folder:
        staged = Path(folder) / destination.name
        with staged.open("wb") as output:
            writer = Writer(output, chunk_size=64 * 1024)
            writer.start(library="ARVision trajectory migration")
            event_schema = writer.register_schema("arvision.Event", "jsonschema", EVENT_SCHEMA)
            channels = {EVENT_TOPIC: writer.register_channel(EVENT_TOPIC, "json", event_schema)}
            for topic, name in FRAME_TYPES.items():
                schema = writer.register_schema(name, "protobuf", descriptor)
                channels[topic] = writer.register_channel(topic, "protobuf", schema)
            event_sequence = 0
            for row in chain((start,), source):
                log_time = epoch + row["t_us"] * 1000
                if row["event"] == "frame":
                    topic = COMPACT_TOPIC if row.get("encoding") == "compact" else FULL_TOPIC
                    payload = _encode_frame(row, types[topic])
                    sequence = row["seq"]
                else:
                    topic = EVENT_TOPIC
                    payload = json.dumps(row, ensure_ascii=False, allow_nan=False, separators=(",", ":")).encode("utf-8")
                    sequence = event_sequence
                    event_sequence += 1
                writer.add_message(channels[topic], log_time, payload, log_time, sequence)
            writer.finish()
        staged.replace(destination)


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
        "format": "mcap",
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


def collect_quest_latest(destination, profile=None, package=PACKAGE):
    if not COMPONENT.fullmatch(package):
        raise ValueError("invalid Android package name")
    command = [adb(), "exec-out", "run-as", package]
    root = PurePosixPath("files/profiles")
    listed = subprocess.run(
        [*command, "sh", "-c", f'find {root} -type f -name "*{EXTENSION}" -exec stat -c "%Y %n" {{}} + 2>/dev/null || true'],
        stdout=subprocess.PIPE, check=True, encoding="utf-8",
    ).stdout
    best = None
    for line in listed.splitlines():
        parts = line.strip().split(" ", 1)
        if len(parts) != 2 or not parts[0].isdigit():
            continue
        mtime, raw_path = int(parts[0]), PurePosixPath(parts[1])
        if raw_path.parent.name != "trajectory" or raw_path.parent.parent.parent != root:
            continue
        owner = raw_path.parent.parent.name
        if COMPONENT.fullmatch(owner) and COMPONENT.fullmatch(raw_path.name) and (profile is None or owner == profile):
            rel = raw_path.relative_to(root)
            if best is None or mtime > best[0]:
                best = (mtime, rel)
    if best is None:
        return []
    rel = best[1]
    target = destination.joinpath(*rel.parts)
    with subprocess.Popen([*command, "tar", "-C", str(root), "-cf", "-", str(rel)],
                          stdout=subprocess.PIPE) as process, process.stdout as output:
        with tarfile.open(fileobj=output, mode="r|") as archive:
            for member in archive:
                if member.isfile():
                    with archive.extractfile(member) as source:
                        _copy_record(source, target)
        if process.wait():
            raise subprocess.CalledProcessError(process.returncode, process.args)
    return [target]


def write_latest_js(paths, output=OUT / "latest.js"):
    files = [Path(p) for p in paths if Path(p).is_file()]
    if not files:
        return None
    newest = max(files, key=lambda p: p.stat().st_mtime)
    payload = json.dumps({
        "name": newest.name,
        "base64": base64.b64encode(newest.read_bytes()).decode("ascii"),
    })
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as folder:
        staged = Path(folder) / output.name
        staged.write_text(f"window.__ARVISION_LATEST_MCAP = {payload};\n", encoding="utf-8")
        staged.replace(output)
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=False)
    commands.add_parser("inspect", help="count frames and events, and report recovered tails")
    commands.add_parser("csv", help="export frames, joints, objects and events as CSV")
    commands.add_parser("replay", help="convert a recording to replay JSONL")
    commands.add_parser("migrate", help="convert a legacy .arvtrj recording to MCAP")
    for name in ("inspect", "csv", "replay", "migrate"):
        commands.choices[name].add_argument("file", type=Path)
    for name in ("csv", "replay", "migrate"):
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
        elif args.command == "migrate":
            destination = args.out or args.file.with_suffix(EXTENSION)
            migrate(args.file, destination)
            print(destination)
        elif args.command == "csv":
            destination = args.out or args.file.with_suffix("")
            export_csv(args.file, destination)
            print(destination)
        elif args.command == "replay":
            destination = args.out or args.file.with_suffix(".jsonl")
            export_replay(args.file, destination)
            print(destination)
        elif args.command is None:
            copied = collect_quest_latest(OUT / "quest")
            for path in copied:
                print(path)
            write_latest_js(copied)
        else:
            copied = list(collect_local(local_profiles(), args.out, args.profile) if args.command == "local"
                          else collect_quest(args.out, args.profile, args.package))
            for path in copied:
                print(path)
            write_latest_js(copied)
    except (OSError, ValueError, KeyError, DecodeError, McapError, subprocess.CalledProcessError, tarfile.TarError) as exc:
        parser.exit(1, f"{exc}\n")


if __name__ == "__main__":
    main()
