"""Hidden shapes: every body can reach the whole heap, wave it and pinch the asked shape."""
from support import Child, ConstraintError, SimCase, block, plan


class HiddenShapes(SimCase):
    def reach_and_play(self, body):
        sim = self.launch(plan(block("stir", rounds=2, pins={"things": 5, "sway": 0.01}, ray=False)), body=body)
        child = Child(sim, body=body, seed=3)
        started = sim.run_until("trial_started")
        for thing in sim.observe()["stimuli"]["layout"]["things"]:
            reachable = False
            for side in ("left", "right"):
                try:
                    child.actor.body.check_reach(side, tuple(thing["centre"]), comfortable=True)
                    reachable = True
                except ConstraintError:
                    pass
            self.assertTrue(reachable, f"{body}: comfortable reach to the {thing['key']}")
        child.play_round(started, ["wrong", "right"])
        child.play_round(sim.run_until("trial_started"), ["right"])
        first, second = [end["data"] for end in self.round_ends(sim)]
        self.assertEqual((first["tries"], first["first_try"], len(first["picks"])), (1, False, 2))
        self.assertTrue(second["first_try"])
        self.assertGreaterEqual(second["waves"], 1)
        self.assert_log_ok(sim)

    def test_small_child(self):
        self.reach_and_play("small")

    def test_medium_child(self):
        self.reach_and_play("medium")

    def test_large_child(self):
        self.reach_and_play("large")
