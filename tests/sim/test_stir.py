"""Hidden Shapes: all the toys can be brought within reach of each seated body."""
from support import Child, SimCase, block, plan


class HiddenShapes(SimCase):
    def reach_and_play(self, body):
        pins = {"things": 5, "sway": 0.01}
        sim = self.launch(plan(block("stir", pins=pins, probe=True, ray=False),
                               block("stir", pins=pins, ray=False)), body=body)
        child = Child(sim, body=body, seed=3)
        started = sim.run_until("trial_started")
        actor = child.actor
        actor.wait(0.7)
        seen = []
        for turns in range(pins["things"] + 1):
            if turns:
                actor.sweep("right", actor.body.direction((1, 0, 0)), length=0.20)
                actor.wait(0.7)
            layout = actor.observe()["stimuli"]["layout"]
            self.assertFalse(layout["turning"])
            self.assertEqual(layout["waves"], turns)
            front, = [t for t in layout["things"] if t["front"]]
            seen.append(front["key"])
            point = tuple(front["clear"])
            side = "left" if actor.body.local(point)[0] < 0 else "right"
            actor.body.check_reach(side, point, comfortable=True)
        self.assertEqual(seen[-1], seen[0])
        self.assertCountEqual(seen[:-1], [t["key"] for t in layout["things"]])
        child.play_round(started, ["wrong", "right"])
        child.play_round(sim.run_until("trial_started"), ["right"])
        first, second = [end["data"] for end in self.round_ends(sim)]
        self.assertEqual((first["tries"], first["first_try"], len(first["picks"])), (1, False, 2))
        self.assertGreaterEqual(first["waves"], pins["things"])
        self.assertTrue(second["first_try"])
        self.assert_log_ok(sim)

    def test_small_child(self):
        self.reach_and_play("small")

    def test_medium_child(self):
        self.reach_and_play("medium")

    def test_large_child(self):
        self.reach_and_play("large")
