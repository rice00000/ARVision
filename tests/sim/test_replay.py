"""Recorded input drives the live app through the simulated XR trackers."""

import json
import math

from support import SimCase, block, plan
from client import SimError


IDENTITY = [0, 0, 0, 0, 0, 0, 1]
YAW = [0, math.sqrt(0.5), 0, math.sqrt(0.5)]


def row(event, t_us, **fields):
    return {"event": event, "t_us": t_us, **fields}


def sample(t_us, *, head=IDENTITY, aim=IDENTITY, joints=(), bits=4, objects=()):
    return row("frame", t_us, head=head, aim=[IDENTITY, aim], input=[0, bits],
               hands=[[], joints], objects=objects)


def recording(sim, rows):
    path = sim.out / "input.jsonl"
    path.write_text("".join(json.dumps(item) + "\n" for item in rows), encoding="utf-8")
    return path


class ReplayTest(SimCase):
    def test_edge_aim_selects_live_target_and_ignores_recorded_result(self):
        sim = self.launch(plan(block("find")))
        self.assertIsNotNone(sim.run_until("trial_started", timeout=10))
        sim.wait(0.05)
        stimuli = sim.observe()["stimuli"]
        target = next(target for target in stimuli["targets"] if target["id"].endswith("_" + stimuli["named"]))
        x, y, z = target["position"]
        miss = [x, y + 0.4, z, *YAW]
        aim = [x, y + 0.4, z, -math.sqrt(0.5), 0, 0, math.sqrt(0.5)]
        events = [
            row("start", 0, source="sim"),
            row("segment", 0, pose=IDENTITY),
            sample(10_000, aim=miss, objects=[[0, 30, 50, 70, 0, 0, 0, 1]]),
            row("round_end", 18_000, success=False),
            row("button", 29_000, hand="right", action="trigger_click", pressed=True, aim=aim),
            row("button", 31_000, hand="right", action="trigger_click", pressed=False, aim=aim),
            sample(47_000, aim=aim),
            row("stop", 60_000),
        ]
        report = sim.replay(recording(sim, events))
        self.assertEqual(report, {"frames": 2, "gaps": 0, "segments": 1, "source": "sim",
                                  "complete": True, "duration_us": 60_000})
        self.assertEqual([event["target"] for event in sim.events("selected")], [target["id"]])
        self.assertEqual([event["success"] for event in self.round_ends(sim)], [True])

    def test_transformed_skeleton_and_invalid_frame_after_gap(self):
        sim = self.launch(plan(block("find")), seat=(0.55, 0.35, 40))
        sim.wait(0.1)
        joints = [[0, *IDENTITY] for _ in range(26)]
        for joint, x in [(0, 0.1), (5, 0.2), (10, 0.4)]:
            joints[joint] = [5, x, 0.8, -0.2, 0, 0, 0, 1]
        events = [
            row("start", 4_000, source="openxr"),
            row("segment", 4_000, pose=IDENTITY),
            sample(4_000, aim=[0.2, 0.8, -0.5, 0, 0, 0, 1], joints=joints),
            row("pause", 54_000, reason="headset", paused=True, held=True),
            row("gap", 144_000, since_us=70_000, count=4),
            row("segment", 144_000, pose=[1.0, 0.2, -2.0, *YAW]),
            sample(144_000, head=[0.0, 1.2, 0.0, 0, 0, 0, 1], joints=joints, bits=0),
            row("pause", 160_000, reason="headset", paused=False, held=False),
            row("stop", 176_000),
        ]
        report = sim.replay(recording(sim, events), world_from_recording=[0.0, 0.0, 2.0, 0, 0, 0, 1])
        self.assertEqual(report["segments"], 2)
        self.assertEqual(report["gaps"], 1)
        self.assertEqual(report["duration_us"], 172_000)
        observed = sim.observe()
        self.assertFalse(observed["paused"])
        self.assertFalse(observed["hands"]["right"]["tracked"])
        for actual, expected in zip(observed["hands"]["right"]["tip"], [0.8, 1.0, -0.4]):
            self.assertAlmostEqual(actual, expected, places=5)
        for actual, expected in zip(observed["head"]["position"], [1.0, 1.4, 0.0]):
            self.assertAlmostEqual(actual, expected, places=5)
        sim.clear_replay()
        hand = sim.observe()["hands"]["right"]
        self.assertTrue(hand["tracked"])
        self.assertNotEqual(hand["tip"], observed["hands"]["right"]["tip"])

    def test_parse_failure_releases_replay_tracking_and_pause(self):
        sim = self.launch(plan(block("find")))
        path = recording(sim, [
            row("start", 0, source="openxr", pause_reasons=["headset"]),
            sample(10_000),
            row("frame", 25_000),
        ])
        with self.assertRaisesRegex(SimError, "invalid trajectory frame at line 3"):
            sim.replay(path)
        sim.wait(0.03)
        observed = sim.observe()
        self.assertFalse(observed["paused"])
        self.assertTrue(observed["hands"]["left"]["tracked"])
        self.assertTrue(observed["hands"]["right"]["tracked"])
