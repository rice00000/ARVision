"""Exercise default round-scoped and opt-in full capture through the live app."""

import json
import math

from support import Child, Facilitator, SimCase, block, plan
from trajectory import read_capture


def by_event(rows, name):
    return [row for row in rows if row["event"] == name]


def captures(sim):
    return sorted((sim.profile_dir / "trajectory").glob("*.arvtrj"))


def hands_recording(sim):
    identity = [0, 0, 0, 0, 0, 0, 1]
    joints = [[0, *identity] for _ in range(26)]
    joints[0] = [13, -0.22, 0.75, -0.3, 0, 0, 0, 1]
    joints[10] = [5, -0.21, 0.76, -0.38, 0, 0, 0, 1]
    joints[5] = [1, -0.25, 0.75, -0.36, 0, 0, 0, 1]
    path = sim.out / "hands.jsonl"
    frames = (
        dict(event="frame", t_us=round(i * 1e6 / 60), seq=i,
             head=[0, 1.2, 0, 0, 0, 0, 1], aim=[identity, identity],
             input=[0, 0], hands=[joints, []], objects=[])
        for i in range(50)
    )
    with path.open("w", encoding="utf-8") as file:
        for event in (dict(event="start", t_us=0, source="openxr"), *frames):
            file.write(json.dumps(event) + "\n")
    return path


class CompactTrajectory(SimCase):
    def test_no_trajectory_during_intro_before_a_measured_round(self):
        sim = self.launch(None, entry=True)
        staff = Facilitator(sim)
        staff.open()
        sim.wait(0.5)
        self.assertEqual(captures(sim), [])

    def test_compact_round_files_exclude_menu_frames_and_preserve_joint_validity(self):
        sim = self.launch(plan(block("find", rounds=2, pause_between=2)))
        child = Child(sim)
        first = sim.run_until("trial_started")
        staff = Facilitator(sim)
        sim.wait(2.0)
        staff.open()
        sim.wait(2.0)
        staff.toggle()
        self.assertFalse(sim.observe()["paused"])
        sim.replay(hands_recording(sim))
        sim.clear_replay()
        sim.wait(3.0)
        self.assertTrue(child.play_round(first, ["right"])["success"])
        sim.wait(0.75)

        path, = captures(sim)
        rows = list(read_capture(path))
        frames = by_event(rows, "frame")
        self.assertTrue(frames)
        self.assertTrue(all(frame["encoding"] == "compact" for frame in frames))
        self.assertEqual(rows[-1]["event"], "stop")
        end, = by_event(rows, "round_end")
        self.assertEqual(end["round_id"], first["condition"]["round_id"])
        self.assertTrue(end["success"])
        on, off = [pause["t_us"] for pause in by_event(rows, "pause") if pause["reason"] == "facilitator"]
        self.assertGreater(off - on, 2_000_000)
        self.assertFalse(any(on < frame["t_us"] < off for frame in frames))
        self.assertEqual(rows[-1]["dropped"], 0)
        self.assertEqual(rows[-1]["samples"], len(frames))
        running_seconds = (frames[-1]["t_us"] - frames[0]["t_us"] - (off - on)) / 1e6
        self.assert_close((len(frames) - 1) / running_seconds, 12, 0.4, "capture rate in play")
        self.assertLess(path.stat().st_size / running_seconds * 1800, 2_700_000)

        tracked = [frame for frame in frames if frame["hands"][0][0][0] & 8]
        self.assertGreater(len(tracked), 5)
        for frame in tracked:
            palm, index, thumb = frame["hands"][0]
            self.assertTrue(palm[0] & 4)
            self.assertTrue(index[0] & 4)
            self.assertFalse(index[0] & 8)
            self.assertAlmostEqual(math.dist(palm[1:], index[1:]), 0.081, delta=0.002)
            self.assertEqual(thumb[1:], (None, None, None))
            self.assertTrue(all(joint[1:] == (None, None, None) for joint in frame["hands"][1]))

        second = sim.run_until("trial_started")
        sim.wait(0.3)
        self.assertTrue(child.play_round(second, ["right"])["success"])
        other_path, = [candidate for candidate in captures(sim) if candidate != path]
        end, = by_event(read_capture(other_path), "round_end")
        self.assertEqual(end["round_id"], second["condition"]["round_id"])

    def test_full_command_line_capture_retains_aim_and_menu_frames(self):
        sim = self.launch(plan(block("find")), trajectory=True)
        sim.wait(0.4)
        staff = Facilitator(sim)
        staff.open()
        sim.wait(0.3)
        for action in ("fac_tools", "fac_trajectory", "fac_trajectory_off"):
            staff.press(action)
        path, = captures(sim)
        rows = list(read_capture(path))
        frames = by_event(rows, "frame")
        self.assertGreater(len(frames), 30)
        self.assertTrue(all(len(frame["aim"]) == 2 and len(frame["hands"][0]) == 26 for frame in frames))
        self.assertTrue(any(frame["t_us"] > by_event(rows, "pause")[0]["t_us"] for frame in frames))
        self.assertEqual(rows[-1]["event"], "stop")
