"""Binary trajectory layout, incomplete writes and offline exports."""

import csv
import io
import json
from pathlib import Path
import struct
import sys
import tarfile
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
from mcap.reader import make_reader
from mcap.writer import Writer

import trajectory  # noqa: E402
import trajectory_legacy  # noqa: E402


LEGACY_MAGIC = b"ARVTRJ01"
UTC = 1795993799.824122
POSE = (1.25, -2.5, 3.75, 0.0, 0.0, 0.0, 1.0)


def block(*items):
    data = b"".join(items)
    return struct.pack("<I", len(data)) + data


def record(kind, payload):
    return struct.pack("<BI", kind, len(payload)) + payload


def event(name, t_us, **fields):
    return record(1, json.dumps(dict(event=name, t_us=t_us, **fields)).encode("utf-8"))


def frame(t_us, seq, object_id=None, input_bits=(5, 6)):
    data = struct.pack("<QI", t_us, seq)
    data += struct.pack("<7f", *POSE) * 3
    data += bytes(input_bits)
    for index in range(52):
        data += struct.pack("<B7f", index % 16, index, *POSE[1:])
    data += struct.pack("<H", int(object_id is not None))
    if object_id is not None:
        data += struct.pack("<I7f", object_id, *POSE)
    return record(2, data)


def capture():
    return LEGACY_MAGIC + block(
        event("start", 181, utc_unix=UTC, mode="full", sample_hz=60),
        event("segment", 181, segment=0, pose=POSE),
        event("register", 182, key="sticker", id=4, dynamic=False, meta={"label": "蓝色"}, pose=POSE),
        event("register", 183, key="toy", id=107, dynamic=True, meta={}),
        frame(16_667, 1, 107),
    ) + block(
        event("segment", 30_000, segment=1, pose=POSE),
        event("remove", 32_000, id=4),
        frame(50_000, 3, 107, (1, 6)),
        event("stop", 51_000),
    )


def compact_frame(t_us, seq):
    absent = (-32768,) * 3
    data = struct.pack("<QI3h", t_us, seq, 1234, -2500, 300)
    for flags, position in ((12, (0, 12, -46)), (4, (17, -65, 3)), (0, absent),
                            (4, (100, 200, -300)), (12, (11, -21, 31)), (12, absent)):
        data += struct.pack("<B3h", flags, *position)
    data += struct.pack("<H", 2)
    data += struct.pack("<I3h", 3, 450, -190, 0)
    data += struct.pack("<I3h", 9, *absent)
    return record(3, data)


def csv_rows(directory, name):
    with (directory / f"{name}.csv").open(newline="", encoding="utf-8-sig") as file:
        return list(csv.DictReader(file))


def converted(path, data):
    legacy = path.with_suffix(".arvtrj")
    legacy.parent.mkdir(parents=True, exist_ok=True)
    legacy.write_bytes(data)
    trajectory.migrate(legacy, path)
    return legacy


class Trajectory(unittest.TestCase):
    def test_migration_retains_frames_event_order_and_relative_timestamps(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "capture.mcap"
            original = converted(path, capture())
            with path.open("rb") as file:
                official = list(make_reader(file, validate_crcs=True).iter_messages(log_time_order=False))
            start = official[0][2]
            self.assertEqual(start.log_time, 1795993799824122000)
            self.assertEqual(official[4][2].log_time - start.log_time, (16_667 - 181) * 1000)
            self.assertEqual(official[4][0].name, "arvision.FullFrame")
            self.assertEqual(official[4][1].topic, "/arvision/full")
            self.assertEqual(official[4][2].sequence, 1)
            records = list(trajectory.read_capture(path, self.fail))
            self.assertEqual(records, list(trajectory_legacy.read_capture(original, self.fail)))
        first = records[4]
        self.assertEqual(first["t_us"], 16_667)
        self.assertEqual(first["seq"], 1)
        self.assertEqual(first["head"], POSE)
        self.assertEqual(first["aim"], (POSE, POSE))
        self.assertEqual(first["input"], (5, 6))
        self.assertEqual([len(hand) for hand in first["hands"]], [26, 26])
        self.assertEqual(first["hands"][0][25], (9, 25.0, *POSE[1:]))
        self.assertEqual(first["hands"][1][0], (10, 26.0, *POSE[1:]))
        self.assertEqual(first["objects"], [(107, *POSE)])

    def test_short_mcap_tail_recovers_all_complete_compressed_chunks(self):
        output = io.BytesIO()
        writer = Writer(output, chunk_size=100)
        writer.start()
        channel = writer.register_channel("/arvision/events", "json", 0)
        events = [dict(event=name, t_us=i, long_value="a" * 1000)
                  for i, name in enumerate(("start", "kept", "lost"))]
        for row in events:
            nanoseconds = 1795993799000000000 + row["t_us"] * 1000
            writer.add_message(channel, nanoseconds, json.dumps(row).encode("utf-8"), nanoseconds)
        writer.finish()
        raw = output.getvalue()
        chunks = []
        offset = 8
        while offset + 9 < len(raw):
            opcode, size = struct.unpack_from("<BQ", raw, offset)
            if opcode == 6:
                chunks.append((offset, size))
            offset += 9 + size
        self.assertEqual(len(chunks), 3)
        final_offset, final_size = chunks[-1]
        for length in (0, 1, 8, 9, 9 + final_size - 1):
            with self.subTest(chunk_bytes=length):
                truncated = []
                recovered = list(trajectory.records(io.BytesIO(raw[:final_offset + length]), truncated.append))
                self.assertEqual(truncated, [final_offset])
                self.assertEqual(recovered, events[:2])

    def test_normal_reader_requires_mcap_and_migration_recovers_legacy_prefix(self):
        with self.assertRaisesRegex(ValueError, "Run migrate"):
            list(trajectory.records(io.BytesIO(capture()), self.fail))
        data = capture()
        final = block(event("lost", 55_000))
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "capture.mcap"
            legacy = path.with_suffix(".arvtrj")
            legacy.write_bytes(data + final[:-1])
            with mock.patch("sys.stderr", new=io.StringIO()) as stderr:
                trajectory.migrate(legacy, path)
            self.assertIn(f"at byte {len(data)}", stderr.getvalue())
            self.assertEqual(list(trajectory.read_capture(path, self.fail)),
                             list(trajectory_legacy.records(io.BytesIO(data), self.fail)))

    def test_inspect_csv_replay_and_local_collection(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = root / "profiles" / "s1" / "trajectory" / "one.mcap"
            converted(source, capture())
            targets = list(trajectory.collect_local(root / "profiles", root / "copy", "s1"))
            self.assertEqual(targets, [root / "copy" / "s1" / "trajectory" / source.name])
            self.assertEqual(targets[0].read_bytes(), source.read_bytes())
            self.assertEqual(list(trajectory.collect_local(root / "profiles", root / "copy", "s2")), [])

            summary = trajectory.inspect(targets[0])
            self.assertEqual(summary["version"], 0)
            self.assertEqual(summary["frames"], 2)
            self.assertEqual(summary["missing_frame_sequences"], 1)
            self.assertEqual(summary["events"]["register"], 2)
            self.assertIsNone(summary["truncated_at_byte"])

            replay = root / "replay.jsonl"
            trajectory.export_replay(targets[0], replay)
            lines = [json.loads(line) for line in replay.read_text(encoding="utf-8").splitlines()]
            self.assertEqual(lines[2]["meta"], {"label": "蓝色"})
            self.assertEqual(lines[4]["objects"], [[107, *POSE]])
            self.assertEqual(lines[6], {"event": "remove", "t_us": 32_000, "id": 4})

            trajectory.export_csv(targets[0], root / "tables")

            def rows(name):
                return csv_rows(root / "tables", name)

            self.assertEqual([(row["segment"], row["seq"]) for row in rows("frames")], [("0", "1"), ("1", "3")])
            frames = rows("frames")
            self.assertEqual(tuple(frames[1][f"left_aim_{axis}"] for axis in trajectory.POSE_COLUMNS), ("",) * 7)
            self.assertEqual((frames[1]["left_input"], frames[1]["right_aim_qw"]), ("1", "1.0"))
            joints = rows("joints")
            self.assertEqual(len(joints), 104)
            self.assertEqual((joints[0]["x"], joints[0]["qw"]), ("", ""))
            self.assertEqual((joints[1]["x"], joints[1]["qw"]), ("", "1.0"))
            self.assertEqual((joints[4]["x"], joints[4]["qw"]), ("4.0", ""))
            self.assertEqual([(row["key"], row["dynamic"]) for row in rows("objects")],
                             [("sticker", "0"), ("toy", "1"), ("toy", "1")])
            self.assertEqual(json.loads(rows("events")[2]["data_json"])["meta"], {"label": "蓝色"})

    def test_compact_inspect_and_csv_preserve_position_and_validity(self):
        absent = (None, None, None)
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = root / "compact.mcap"
            converted(source, LEGACY_MAGIC + block(event("start", 0, mode="compact", utc_unix=UTC),
                                                  event("segment", 0, segment=0, pose=POSE),
                                                  compact_frame(12500, 0)))
            entry = list(trajectory.read_capture(source))[-1]
            self.assertEqual(entry["head"], (1.234, -2.5, 0.3))
            self.assertEqual(entry["hands"][0], [(12, 0.0, 0.012, -0.046), (4, 0.017, -0.065, 0.003),
                                                (0, *absent)])
            self.assertEqual(entry["hands"][1][2], (12, *absent))
            self.assertEqual(entry["objects"], [(3, 0.45, -0.19, 0.0), (9, *absent)])
            self.assertEqual(entry["encoding"], "compact")
            self.assertNotIn("aim", entry)
            self.assertNotIn("input", entry)

            summary = trajectory.inspect(source)
            self.assertEqual(summary["mode"], "compact")
            self.assertEqual(summary["frame_encodings"], {"compact": 1})

            out = root / "tables"
            trajectory.export_csv(source, out)
            frame_row, = csv_rows(out, "frames")
            self.assertEqual((frame_row["head_x"], frame_row["head_qw"], frame_row["left_aim_x"],
                              frame_row["right_input"]), ("1.234", "", "", ""))
            joints = csv_rows(out, "joints")
            self.assertEqual([(row["hand"], row["joint"]) for row in joints],
                             [(side, joint) for side in ("left", "right") for joint in ("0", "10", "5")])
            self.assertEqual((joints[1]["x"], joints[1]["qw"]), ("0.017", ""))
            self.assertEqual((joints[2]["flags"], joints[2]["x"]), ("0", ""))
            self.assertEqual((joints[5]["flags"], joints[5]["z"]), ("12", ""))
            objects = csv_rows(out, "objects")
            self.assertEqual((objects[0]["id"], objects[0]["x"], objects[0]["qw"]), ("3", "0.45", ""))
            self.assertEqual((objects[1]["id"], objects[1]["x"]), ("9", ""))

    def test_compact_captures_require_full_mode_for_replay(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = root / "compact.mcap"
            destination = root / "replay.jsonl"
            destination.write_text("previous transfer", encoding="utf-8")
            for payload in (block(event("start", 0, utc_unix=UTC), compact_frame(0, 0)),
                            block(event("start", 0, mode="compact", utc_unix=UTC))):
                with self.subTest(payload_size=len(payload)):
                    converted(source, LEGACY_MAGIC + payload)
                    with self.assertRaisesRegex(ValueError, "Record in full mode for replay"):
                        trajectory.export_replay(source, destination)
                    self.assertEqual(destination.read_text(encoding="utf-8"), "previous transfer")

    def test_quest_collection_streams_only_selected_recordings(self):
        data = trajectory.MAGIC + b"fixture"
        stream = io.BytesIO()
        with tarfile.open(fileobj=stream, mode="w") as archive:
            for name in ("s1/trajectory/session.mcap", "s2/trajectory/other.mcap",
                         "s1/trajectory/legacy.arvtrj", "../outside.mcap"):
                entry = tarfile.TarInfo(name)
                entry.size = len(data)
                archive.addfile(entry, io.BytesIO(data))
        stream.seek(0)
        process = mock.MagicMock()
        process.__enter__.return_value = process
        process.stdout = stream
        process.wait.return_value = 0
        found = "files/profiles/s1/trajectory\nfiles/profiles/s2/trajectory\n"
        with tempfile.TemporaryDirectory() as folder, \
                mock.patch.object(trajectory, "adb", return_value="adb"), \
                mock.patch.object(trajectory.subprocess, "run", return_value=mock.Mock(stdout=found)), \
                mock.patch.object(trajectory.subprocess, "Popen", return_value=process) as popen:
            destination = Path(folder)
            wanted = destination / "s1" / "trajectory" / "session.mcap"
            self.assertEqual(list(trajectory.collect_quest(destination, "s1")), [wanted])
            self.assertEqual(wanted.read_bytes(), data)
            self.assertEqual(list(destination.rglob("*.*")), [wanted])
            self.assertEqual(popen.call_args.args[0][-1], "s1/trajectory")


if __name__ == "__main__":
    unittest.main()
