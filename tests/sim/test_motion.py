"""Throw the ball the way the dots go, with seated bodies: directions, hands, early and wrong throws. (The lesson and the wall: test_world.py)"""

import unittest

from support import Child, SimCase, block, plan

HEADINGS = ["right", "left", "toward", "away"]


class Motion(SimCase):
    def test_every_direction_with_both_hands(self):
        for body in ("small", "large"):
            sim = self.launch(plan(*[block("motion", rounds=2, pins={"direction": d}, pause_between=2.0)
                                     for d in (1, 2, 3, 4)]), profile=f"test_sim_motion_{body}", body=body)
            Child(sim, body=body, seed=1).play(scripts={"motion": ["right"]})
            ends = self.round_ends(sim)
            self.assertEqual([e["data"]["values"]["heading"] for e in ends], [h for h in HEADINGS for _ in (0, 1)])
            self.assertEqual([e["data"]["attempts"][0]["hand"] for e in ends], ["right", "left"] * 4)
            for end in ends:
                data = end["data"]
                self.assertTrue(end["success"] and data["first_attempt_correct"] and data["first_try"])
                self.assertEqual((len(data["attempts"]), data["grabs"], data["early_throws"]), (1, 1, 0))
                self.assertLess(data["attempts"][0]["angle_degrees"], 15.0)
                self.assertGreaterEqual(data["attempts"][0]["look_seconds"], 1.0)
            self.assert_log_ok(sim)

    def test_a_wrong_throw_draws_new_dots_at_the_same_coherence(self):
        sim = self.launch(plan(block("motion", difficulty=0.6, pins={"direction": 5}, pause_between=2.0)))
        child = Child(sim, seed=3)
        started = sim.run_until("trial_started")
        shown = sim.observe()["stimuli"]["cloud"]["signal_count"]
        child.play_round(started, ["wrong"])
        trial, cloud = sim.observe()["session"]["trial"], sim.observe()["stimuli"]["cloud"]
        self.assertTrue(trial["running"])
        self.assertEqual(trial["tries"], 1)
        self.assertNotEqual(trial["condition"]["values"]["seed"], started["condition"]["values"]["seed"])
        self.assertEqual(cloud["signal_count"], shown)
        child.play_round(started, ["right"])
        end = self.round_ends(sim)[0]
        self.assertEqual([a["correct"] for a in end["data"]["attempts"]], [False, True])
        self.assertEqual([f["kind"] for f in sim.events("feedback")], ["bad", "good"])
        self.assertFalse(end["data"]["first_try"])
        sim.wait(0.7)
        self.assertEqual(sim.observe()["stimuli"]["cloud"]["alignment"], 1.0, "success: the dots align into streaks")

    def test_an_early_throw_counts_no_try(self):
        sim = self.launch(plan(block("motion", pins={"direction": 1})))
        child = Child(sim, seed=7)
        child.play_round(sim.run_until("trial_started"), ["early", "right"])
        end = self.round_ends(sim)[0]
        self.assertTrue(end["success"] and end["data"]["first_try"])
        self.assertEqual((end["data"]["early_throws"], end["data"]["grabs"]), (1, 2))
        self.assertEqual(len(self.reports(sim, "motion_early")), 1)


if __name__ == "__main__":
    unittest.main()
