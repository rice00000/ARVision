"""Record a real catch and replay its hand input into a fresh butterfly round."""

import math

from support import Facilitator, SimCase, block, plan
from body import add, mul, sub, unit
from trajectory import read_capture


class ButterflyTrajectory(SimCase):
    def test_the_catch_and_frame_poses_survive_capture_and_replay(self):
        scenario = plan(block("butterfly", difficulty=0.0, ray=False, pins={"seed": 42, "butterflies": 1}))
        source = self.launch(scenario, profile="test_butterfly_trajectory_source", trajectory=True)
        started = source.run_until("trial_started")
        observation = source.observe()
        hand = observation["hands"]["right"]
        tip_reach = math.dist(hand["position"], hand["tip"])
        eye = observation["head"]["position"]

        def point_tip(point, reach):
            direction = unit(sub(point, eye))
            source.hand("right", sub(point, mul(direction, reach)), at=point)

        grip = next(target["position"] for target in observation["stimuli"]["targets"] if target["id"] == "net")
        point_tip(grip, tip_reach)
        source.click("right", "trigger_click")
        layout = source.observe()["stimuli"]["layout"]
        self.assertTrue(layout["net_held"])
        hoop_reach = layout["hoop_reach"] + tip_reach

        # Move to the front of the butterfly, then swing through it against its flight.
        for step in range(-6, 28):
            layout = source.observe()["stimuli"]["layout"]
            if not layout["flying"]:
                break
            butterfly = layout["flying"][0]
            ahead = 0.32 - max(step, 0) / 60
            point_tip(add(butterfly["position"], mul(unit(butterfly["heading"]), ahead)), hoop_reach)
        verdict = source.run_until("trial_ended", timeout=1)
        self.assertIsNotNone(verdict, source.console())
        expected = {"first_try": True, "caught": 1, "wrong": 0}
        self.assertTrue(verdict["success"])
        self.assertEqual({key: verdict["data"][key] for key in expected}, expected)

        staff = Facilitator(source)
        staff.open()
        for action in ("fac_tools", "fac_trajectory", "fac_trajectory_stop"):
            staff.press(action)
        recording, = (source.profile_dir / "trajectory").glob("*.arvtrj")
        rows = list(read_capture(recording))
        self.assertEqual(rows[-1]["event"], "stop")
        self.assertEqual(rows[-1]["dropped"], 0)
        round_id = started["condition"]["round_id"]
        registered = {row["key"]: row["id"] for row in rows if row["event"] == "register"}
        moving_ids = {registered[key] for key in ("net_hoop", "butterfly_0")}
        self.assertIn("butterfly_orbit", registered)
        pickup, contact = [row for row in rows if row["event"] == "marker"]
        self.assertEqual((pickup["label"], contact["label"]), ("net_taken", "butterfly_contact"))
        self.assertEqual(contact["round_id"], round_id)
        self.assertEqual(contact["data"]["object_id"], "butterfly_0")
        self.assertTrue(contact["data"]["caught"])
        before = [row for row in rows if row["event"] == "frame" and pickup["t_us"] < row["t_us"] < contact["t_us"]]
        self.assertTrue(before)
        self.assertEqual({obj[0] for obj in before[-1]["objects"]}, moving_ids)
        previous_poses = {obj[0]: obj[1:] for obj in before[-1]["objects"]}
        for key, field in (("net_hoop", "hoop_pose"), ("butterfly_0", "butterfly_pose")):
            pose = contact["data"][field]
            self.assertEqual(len(pose), 7)
            self.assertLess(math.dist(pose[:3], previous_poses[registered[key]][:3]), 0.1)
        result, = [row for row in rows if row["event"] == "round_end"]
        self.assertEqual(result["round_id"], round_id)
        self.assertEqual({key: result["result"][key] for key in expected}, expected)

        replay = self.launch(scenario, profile="test_butterfly_trajectory_replay")
        report = replay.replay(recording)
        self.assertTrue(report["complete"])
        replayed, = replay.events("trial_ended")
        self.assertTrue(replayed["success"])
        self.assertEqual({key: replayed["data"][key] for key in expected}, expected)
