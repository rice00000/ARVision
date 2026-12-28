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

    def test_a_quick_throw_is_an_answer(self):
        sim = self.launch(plan(block("motion", pins={"direction": 1})))
        child = Child(sim, seed=7)
        child.play_round(sim.run_until("trial_started"), ["early"])
        end = self.round_ends(sim)[0]
        self.assertTrue(end["success"] and end["data"]["first_try"])
        self.assertEqual((end["data"]["early_throws"], end["data"]["grabs"]), (0, 1))
        self.assertLess(end["data"]["attempts"][0]["look_seconds"], 0.5)
        self.assertEqual(self.reports(sim, "motion_early"), [])

    def test_throw_starts_at_the_palm_even_if_the_ball_has_settled_to_one_side(self):
        sim = self.launch(plan(block("motion", pins={"direction": 1})))
        child = Child(sim)
        sim.run_until("trial_started")
        x, y, z = child.ball("waiting")["home"]
        child.actor.move_hand("right", (x + 0.09, y, z), at=(x + 0.09, y, z - 1))
        child.actor.wait(0.5)
        ball = child.ball("armed")
        self.assertGreater(ball["ball"][0] - x, 0.02)
        child.let_fly("right", "armed")
        self.assertTrue(self.round_ends(sim)[0]["data"]["first_try"])

    def test_a_near_side_pickup_leaves_room_to_throw_toward_the_shoulder(self):
        sim = self.launch(plan(block("motion", pins={"direction": 3})))
        child = Child(sim)
        sim.run_until("trial_started")
        x, y, z = child.ball("waiting")["home"]
        child.actor.move_hand("left", (x, y, z + 0.10), at=(x, y, z - 1))
        child.let_fly("toward", "armed")
        data = self.round_ends(sim)[0]["data"]
        self.assertTrue(data["first_try"])
        self.assertEqual(data["attempts"][0]["side"], "toward")

    def test_a_round_can_time_out_while_the_child_is_still_looking(self):
        sim = self.launch(plan(block("motion", pins={"direction": 1})))
        child = Child(sim)
        started = sim.run_until("trial_started")
        child.actor.hold("right", tuple(child.ball("waiting")["ball"]))
        child.ball("armed")
        child.actor.wait(44.4 - (sim.observe()["t"] - started["t"]))
        child.throw("right", "right", started=started)
        self.assertTrue(self.round_ends(sim)[0]["data"]["timed_out"])

    def test_small_seated_child_can_throw_across_the_body_without_leaning(self):
        sim = self.launch(plan(*[block("motion_demo", pins={"direction": d}, pause_between=2.5)
                                 for d in (1, 2)]), body="small")
        child = Child(sim, body="small")
        for index in range(2):
            sim.run_until("trial_started")
            ball = child.ball("waiting")
            right = ball["heading"] == "right"
            hand = "left" if right else "right"
            x, y, z = ball["home"]
            end = (x + (0.12 if right else -0.12), y, z)
            child.actor.body.check_reach(hand, end, comfortable=True)
            child.actor.move_hand(hand, (x, y, z), at=(x, y, z - 1))
            child.actor.wait(0.2)
            self.assertEqual(sim.observe()["stimuli"]["layout"]["state"], "armed")
            child.actor.move_hand(hand, end, at=(end[0], y, z - 1), seconds=0.35)
            child.actor.wait(0.05)
            self.assertEqual(len(self.round_ends(sim)), index + 1)
            attempt = self.round_ends(sim)[-1]["data"]["attempts"][0]
            self.assertEqual((attempt["hand"], attempt["side"]), (hand, ball["heading"]))


if __name__ == "__main__":
    unittest.main()
