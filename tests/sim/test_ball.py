"""Play Ball: every body can take, catch and throw the ball at every size, speed and way it comes."""
from support import Child, SimCase, block, plan

SIZES = {"big": (0.3, 4.0), "small": (0.05, 1.2)}
WAYS = ["roll", "bounce", "air"]


class PlayBall(SimCase):
    def catch_and_throw(self, body):
        """The biggest slow ball and the smallest fast one staff can choose, each way, to both sides."""
        blocks = [block("ball", rounds=3, ray=False, pins={"way": way, "size": size, "seconds": seconds, "aside": 0.17})
                  for size, seconds in SIZES.values() for way in range(len(WAYS))]
        sim = self.launch(plan(*blocks), body=body)
        child = Child(sim, body=body, seed=5)
        child.play({"ball": ["right"] * 12})
        came = self.reports(sim, "ball_came")
        delivered = [ball for ball in came if ball["kind"] == "delivery"]
        self.assertEqual(len(delivered), 3 * len(blocks), "one ball a round was enough")
        for ball in delivered:
            self.assertTrue(ball["caught"], ball)
            self.assertGreater(ball["hand_travel_m"], 0.03, "no ball comes into a hand at rest")
            self.assertLess(ball["head_off_deg"], 45, "the ball stays in view of a child who looks at the stones")
        self.assertEqual({round(ball["to_x_m"], 2) for ball in delivered}, {-0.17, 0.0, 0.17}, "to both sides and the middle")
        thrown = self.reports(sim, "ball_thrown")
        self.assertEqual(len(thrown), len(came), "every ball was thrown")
        self.assertTrue(all(ball["hit"] for ball in thrown), [ball["aim_off_deg"] for ball in thrown])
        self.assertTrue(all(end["data"]["first_try"] for end in self.round_ends(sim)))
        self.assert_log_ok(sim)

    def test_small_child(self):
        self.catch_and_throw("small")

    def test_medium_child(self):
        self.catch_and_throw("medium")

    def test_large_child(self):
        self.catch_and_throw("large")

    def test_a_child_who_catches_nothing_still_plays(self):
        sim = self.launch(plan(block("ball", rounds=2, ray=False, pins={"seconds": 1.2})), body="small")
        child = Child(sim, body="small", seed=2)
        # The first ball lies there; three go by; the one that is given is thrown past the stones.
        child.play({"ball": ["right", "wrong", "wrong", "wrong", "wide", "wide", "wide"]})
        ends = [end["data"] for end in self.round_ends(sim)]
        self.assertEqual([end["success"] for end in self.round_ends(sim)][0], False)
        self.assertEqual(ends[0]["tries"], 3)
        kinds = [ball["kind"] for ball in self.reports(sim, "ball_came")]
        self.assertEqual(kinds[:5], ["warm_up", "delivery", "delivery", "delivery", "gift"])
        self.assertFalse(self.reports(sim, "ball_thrown")[1]["hit"], "a throw past the stones is only logged")
        self.assert_log_ok(sim)
