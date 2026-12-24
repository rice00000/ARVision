"""Live 26-joint skeleton injection (Sim.xr_frames + JointActor) and fault scenarios."""

import math
import shutil
import unittest

from support import Child, SimCase, block, plan
from client import SimError
from human_hand import FaultConfig, JointActor
import playtest


class XRHands(SimCase):
    def test_xr_frames_validates_inputs_and_drives_tracked_hand_joints(self):
        sim = self.launch(plan(block("find", rounds=1, ray=False)))
        self.assertIsNotNone(sim.run_until("trial_started", timeout=10))
        with self.assertRaisesRegex(SimError, "invalid button edge"):
            sim.xr_frames([{"buttons": [["bad_hand", "trigger_click", True]]}])
        with self.assertRaisesRegex(SimError, "invalid button edge"):
            sim.xr_frames([{"buttons": [["right", "trigger_click", "yes"]]}])
        with self.assertRaisesRegex(SimError, "invalid left joints"):
            sim.xr_frames([{"hands": [[[15, 0, 0, 0, 0, 0, 0, 1]], []]}])

        actor = JointActor(sim, body="medium", faults=FaultConfig(inferred_joints=True), seed=1)
        obs = actor.observe()
        for side in ("left", "right"):
            hand = obs["hands"][side]
            self.assertTrue(hand["tracked"])
            self.assertTrue(hand["joints_tracked"], "OpenXR inferred flags (VALID=5) remain tracked")
            self.assertGreater(math.dist(hand["tip"], hand["grip"]), 0.015,
                               "open index tip and thumb-index pinch midpoint are distinct")
        sim.clear_replay()
        self.assertFalse(sim.observe()["hands"]["right"]["joints_tracked"], "clear_replay releases joint trackers")

    def test_stop_on_keeps_actor_state_synchronized_with_applied_frames(self):
        sim = self.launch(plan(block("find", rounds=1, ray=True)))
        started = sim.run_until("trial_started", timeout=10)
        actor = JointActor(sim, body="medium", seed=2)
        target = next(t for t in sim.observe()["stimuli"]["targets"]
                      if t["id"].endswith("_" + started["condition"]["values"]["target"]))
        actor.point("right", tuple(target["centre"]), expect=target["id"])
        # Ask for a 1.0 s wait with stop_on="trial_started" after round 0 ends -> should stop early and stay in sync.
        res = actor.wait(2.0, stop_on=["trial_started", "session_finished"])
        self.assertIsNotNone(res["matched"])
        self.assertLess(res["frames"], 120)
        obs = actor.observe()
        actual_tip = obs["hands"]["right"]["tip"]
        # Re-querying a 1-frame hold must not jump the fingertip.
        actor.wait(1 / 60)
        next_tip = actor.observe()["hands"]["right"]["tip"]
        self.assertLess(math.dist(actual_tip, next_tip), 1e-4, "no jump after early stop_on")

    def test_carry_survives_brief_pinch_blip_and_returns_on_tracking_loss(self):
        # 60 ms pinch blip (< RELEASE_DELAY 120 ms) during carry must not drop the object.
        sim = self.launch(plan(block("tidy", rounds=1, difficulty=0.0, ray=False)))
        started = sim.run_until("trial_started", timeout=10)
        actor = JointActor(sim, body="medium", faults=FaultConfig(carry_pinch_blip_s=0.06), seed=3)
        child = Child(sim, body="medium", seed=3, actor=actor)
        child.play_round(started, ["right"] * 3)
        self.assertGreater(actor.pinch_blips, 0, "brief pinch dropout was injected during carry")
        end = self.round_ends(sim)[0]
        self.assertTrue(end["success"] and end["data"]["first_try"])

        # Independent joint-only loss cancels an active carry unscored.
        sim2 = self.launch(plan(block("tidy", rounds=1, difficulty=0.0, ray=False)),
                           profile="test_xr_hands_joint_loss")
        sim2.run_until("trial_started", timeout=10)
        actor2 = JointActor(sim2, body="medium", seed=4)
        actor2.wait(0.6)  # let tidy pieces finish dropping onto the bench
        thing = sim2.observe()["stimuli"]["layout"]["things"][0]
        side = "left" if actor2.body.local(tuple(thing["centre"]))[0] < 0 else "right"
        pinch_local = actor2.template.local_pinch_mid(side, pinch=0.85, scale=actor2.hand_scale)
        pick_palm, pick_rot = actor2.solve_palm_for_contact(side, tuple(thing["centre"]), pinch_local)
        actor2.move_hand(side, pick_palm, end_rot=pick_rot, at=tuple(thing["centre"]))
        actor2.set_pinch(side, True, hold_after=0.05)
        self.assertEqual(sim2.observe()["stimuli"]["layout"]["things"][0]["carried"], side)
        actor2.lose_tracking(side, aim=False, joints=True)
        actor2.wait(0.05)
        self.assertFalse(sim2.observe()["hands"][side]["joints_tracked"])
        self.assertTrue(sim2.observe()["hands"][side]["tracked"], "aim stayed tracked while joints dropped")
        self.assertEqual(sim2.observe()["stimuli"]["layout"]["things"][0]["carried"], "", "joint loss returns object")

    def test_fixed_seed_butterfly_catch_with_26_joints_and_valid_full_mcap(self):
        spec = plan(block("butterfly", rounds=1, difficulty=0.0, ray=False,
                          pins={"seed": 42, "butterflies": 1, "speed": 0.25}))
        sim = self.launch(spec, profile="test_xr_hands_butterfly", trajectory=True)
        started = sim.run_until("trial_started", timeout=10)
        actor = JointActor(sim, body="medium", seed=5)
        child = Child(sim, body="medium", seed=5, actor=actor)
        child.play_round(started, ["right"] * 6)
        end = self.round_ends(sim)[0]
        self.assertTrue(end["success"])
        self.assertEqual(end["data"]["caught"], 1)
        profile_dir = sim.profile_dir
        self.addCleanup(shutil.rmtree, profile_dir, True)
        sim.close(keep_profile=True)
        mcaps = list((profile_dir / "trajectory").glob("*.mcap"))
        self.assertEqual(len(mcaps), 1)
        audit = playtest.audit_mcap(mcaps[0])
        self.assertEqual(audit["issues"], [])
        self.assertEqual(audit["mode"], "full")
        self.assertGreater(audit["both_hands_valid_ratio"], 0.99)
        self.assertGreaterEqual(audit["markers"], 2)


if __name__ == "__main__":
    unittest.main()
