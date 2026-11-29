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


def frame(t_us, seq, object_id=None):
    data = struct.pack("<QI", t_us, seq)
    data += struct.pack("<7f", *POSE) * 3
    data += bytes((5, 6))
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
        frame(50_000, 3, 107),
        event("stop", 51_000),
    )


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
                with (root / "tables" / f"{name}.csv").open(newline="", encoding="utf-8-sig") as file:
                    return list(csv.DictReader(file))

            self.assertEqual([(row["segment"], row["seq"]) for row in rows("frames")], [("0", "1"), ("1", "3")])
            self.assertEqual(len(rows("joints")), 104)
            self.assertEqual([(row["key"], row["dynamic"]) for row in rows("objects")],
                             [("sticker", "0"), ("toy", "1"), ("toy", "1")])
            self.assertEqual(json.loads(rows("events")[2]["data_json"])["meta"], {"label": "蓝色"})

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
