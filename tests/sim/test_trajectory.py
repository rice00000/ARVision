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
import trajectory  # noqa: E402


MAGIC = b"ARVTRJ01"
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
    return MAGIC + block(
        event("start", 0, sample_hz=60),
        event("segment", 0, segment=0, pose=POSE),
        event("register", 1, key="sticker", id=4, dynamic=False, meta={"label": "蓝色"}, pose=POSE),
        event("register", 2, key="toy", id=107, dynamic=True, meta={}),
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


class Trajectory(unittest.TestCase):
    def test_binary_frame_is_decoded_in_wire_order(self):
        records = list(trajectory.records(io.BytesIO(capture()), self.fail))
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

    def test_short_tail_recovers_all_complete_blocks(self):
        good = capture()
        final = block(event("new_event", 55_000))
        for length in (1, 3, 4, len(final) - 1):
            with self.subTest(trailing_bytes=length):
                truncated = []
                recovered = list(trajectory.records(io.BytesIO(good + final[:length]), truncated.append))
                self.assertEqual(truncated, [len(good)])
                self.assertEqual(recovered[-1]["event"], "stop")
                self.assertEqual(len(recovered), 9)

    def test_bad_header_and_malformed_complete_block_fail(self):
        bad_files = (
            (b"ARVTRJ00" + capture()[8:], "unsupported trajectory header"),
            (MAGIC + struct.pack("<I", 0), "invalid block size"),
            (MAGIC + block(b"\x01\x2a\x00\x00\x00"), "record extends beyond its block"),
            (MAGIC + block(record(2, b"abc")), "short frame"),
            (MAGIC + block(record(3, b"abc")), "short compact frame"),
        )
        for data, message in bad_files:
            with self.subTest(message=message), self.assertRaisesRegex(ValueError, message):
                list(trajectory.records(io.BytesIO(data), self.fail))

    def test_inspect_csv_replay_and_local_collection(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = root / "profiles" / "s1" / "trajectory" / "one.arvtrj"
            source.parent.mkdir(parents=True)
            source.write_bytes(capture())
            targets = list(trajectory.collect_local(root / "profiles", root / "copy", "s1"))
            self.assertEqual(targets, [root / "copy" / "s1" / "trajectory" / source.name])
            self.assertEqual(targets[0].read_bytes(), source.read_bytes())
            self.assertEqual(list(trajectory.collect_local(root / "profiles", root / "copy", "s2")), [])

            summary = trajectory.inspect(targets[0])
            self.assertEqual(summary["version"], 1)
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
            source = root / "compact.arvtrj"
            source.write_bytes(MAGIC + block(event("start", 0, mode="compact"),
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
            source = root / "compact.arvtrj"
            destination = root / "replay.jsonl"
            destination.write_text("previous transfer", encoding="utf-8")
            for payload in (block(compact_frame(0, 0)), block(event("start", 0, mode="compact"))):
                with self.subTest(payload_size=len(payload)):
                    source.write_bytes(MAGIC + payload)
                    with self.assertRaisesRegex(ValueError, "Record in full mode for replay"):
                        trajectory.export_replay(source, destination)
                    self.assertEqual(destination.read_text(encoding="utf-8"), "previous transfer")

    def test_quest_collection_streams_only_selected_recordings(self):
        data = capture()
        stream = io.BytesIO()
        with tarfile.open(fileobj=stream, mode="w") as archive:
            for name in ("s1/trajectory/session.arvtrj", "s2/trajectory/other.arvtrj",
                         "s1/trajectory/ignore.txt", "../outside.arvtrj"):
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
            wanted = destination / "s1" / "trajectory" / "session.arvtrj"
            self.assertEqual(list(trajectory.collect_quest(destination, "s1")), [wanted])
            self.assertEqual(wanted.read_bytes(), data)
            self.assertEqual(list(destination.rglob("*.*")), [wanted])
            self.assertEqual(popen.call_args.args[0][-1], "s1/trajectory")


if __name__ == "__main__":
    unittest.main()
