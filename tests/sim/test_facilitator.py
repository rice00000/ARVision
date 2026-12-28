"""Staff steering a running session from their web page (modules/facilitator), on the real app."""

import unittest

from support import Actor, Child, SimCase, block, plan


class StaffPage(SimCase):
    def start(self, spec, **options):
        sim = self.launch(spec, **options)
        self.child = Child(sim, seed=1)
        return sim

    def test_a_pause_stops_play_and_every_clock(self):
        sim = self.start(plan(block("find", rounds=1)))
        started = sim.run_until("trial_started")
        self.child.actor.wait(2.0)
        self.assertTrue(sim.staff("pause")["paused"])
        observation = sim.observe()
        self.assertTrue(observation["paused"])
        frozen = observation["session"]["trial"]["seconds"]
        self.child.actor.wait(60.0)  # longer than the hint delay and the time limit
        named = [t for t in sim.observe()["stimuli"]["targets"] if t["id"].endswith("_" + observation["stimuli"]["named"])][0]
        self.child.actor.point("right", tuple(named["centre"]))
        observation = sim.observe()
        self.assertEqual(observation["session"]["trial"]["seconds"], frozen, "paused time does not count")
        self.assertTrue(observation["session"]["trial"]["running"])
        self.assertTrue(sim.events("selected", since=started["seq"]), "the pointer still points")
        self.assertEqual(sim.events("feedback"), [], "but the trial does not judge")
        self.assertEqual(self.reports(sim, "hint"), [])
        self.assertFalse(sim.staff("resume")["paused"])
        self.assertFalse(sim.observe()["paused"])
        resumed = sim.events("pause_changed")[-1]
        hint = sim.run_until(("reported", "hint"), timeout=10)
        self.assert_close(hint["t"] - resumed["t"], 7.0 - frozen, 3 / 60, "the hint clock carries on where it stopped")

    def test_easier_harder_and_adapting_again_steer_the_level(self):
        sim = self.start(plan(block("find", rounds=4)))
        self.child.play_round(sim.run_until("trial_started"), ["wait:1"])
        self.assertTrue(sim.staff("harder")["game"]["held"])
        self.child.play_round(sim.events("trial_started")[0], ["right"])
        self.assertEqual(self.reports(sim, "level"), [], "no staircase while set by hand")
        second = sim.run_until("trial_started")
        self.assertAlmostEqual(second["condition"]["level"], 0.4)
        self.assertAlmostEqual(second["condition"]["values"]["clutter"], 2 + 7 * 0.4)
        sim.staff("easier")
        sim.staff("easier")
        self.assertAlmostEqual(sim.observe()["session"]["pinned"], 0.2)
        self.child.play_round(second, ["right"])
        third = sim.run_until("trial_started")
        self.assertAlmostEqual(third["condition"]["level"], 0.2)
        self.assertFalse(sim.staff("adapt")["game"]["held"])
        self.assertIsNone(sim.observe()["session"]["pinned"])
        self.child.play_round(third, ["right"])
        fourth = sim.run_until("trial_started")
        self.assertAlmostEqual(fourth["condition"]["level"], 0.3, msg="back on the staircase where it was")
        self.child.play_round(fourth, ["right"])
        self.assertEqual(len(self.reports(sim, "level")), 2, "rounds after that move the staircase")
        self.assertEqual([r["do"] for r in self.reports(sim, "facilitator")], ["harder", "easier", "easier", "adapt"])
        self.assertEqual([round(r["level"], 6) for r in self.reports(sim, "level_pinned")], [0.4, 0.3, 0.2])
        self.assertEqual(len(self.reports(sim, "level_unpinned")), 1)
        self.assert_log_ok(sim)

    def test_skip_drops_the_round_and_moves_on(self):
        sim = self.start(plan(block("find", rounds=3), block("motion", rounds=1)))
        self.child.play_round(sim.run_until("trial_started"), ["right"])
        sim.run_until("trial_started")
        sim.staff("skip")
        sim.wait(0.1)
        self.assertEqual([(r["trial"], r["round"], r["answers"]) for r in self.reports(sim, "round_abandoned")], [("find", 1, 0)])
        self.assertEqual(sim.events("block_started")[-1]["index"], 1, "the next block starts")
        self.assertEqual(sim.observe()["staff"]["game"]["title"], "Read the flow")
        self.child.play()
        ends = self.round_ends(sim)
        self.assertEqual([(e["data"]["trial"], e["data"]["round"]) for e in ends], [("find", 0), ("motion", 0)])
        self.assertEqual(len(self.reports(sim, "level")), 2, "the dropped round is unscored")
        lines = self.assert_log_ok(sim)
        self.assertTrue(any(line.get("what") == "round_abandoned" for line in lines))

    def test_round_controls_do_nothing_outside_a_block(self):
        sim = self.start(plan(block("find", rounds=2), greeting="Hello! Today we look for toys on the table."))
        self.assertIsNone(sim.staff("harder")["game"], "the greeting: no block yet")
        sim.staff("skip")
        self.assertIsNone(sim.observe()["session"]["pinned"])
        self.child.play(scripts={"find": ["right"]})
        self.assertEqual(len(self.round_ends(sim)), 2, "the block still runs every round")
        self.assertEqual(self.reports(sim, "round_abandoned"), [])
        self.assertIsNone(sim.staff("harder")["game"], "after the session")
        self.assertEqual(len(sim.events("session_finished")), 1)
        self.assertEqual(self.reports(sim, "level_pinned"), [])
        self.assertEqual(self.reports(sim, "facilitator"), [], "and are not logged as done")

    def test_skip_at_an_optional_intro_skips_the_whole_block(self):
        sim = self.start(plan(block("find", rounds=2, intro="Now we find toys. Look at the table, please."),
                              block("find", rounds=1, view="edges")))
        sim.run_until("block_started")
        sim.staff("skip")
        self.child.play(scripts={"find": ["right"]})
        ends = self.round_ends(sim)
        self.assertEqual([e["data"]["view"]["title"] for e in ends], ["Edges"])
        self.assertEqual(len(self.reports(sim, "round_abandoned")), 1, "the immediately playable round was abandoned")

    def test_each_child_keeps_their_own_progress(self):
        sim = self.start(None, profile="test_sim_saves")
        actor = Actor(sim)
        menu = self.menu(sim)
        buttons = {b["id"]: b["position"] for b in menu["buttons"]}
        self.assertNotIn("task_tidy_shelf_shadow", buttons)
        actor.point("left", tuple(buttons["task_tidy_shelf_outline"]), expect="task_tidy_shelf_outline")
        Child(sim, seed=3).play()
        self.assertTrue(sim.run_until(("reported", "task_done"), timeout=10))
        self.menu(sim)
        sim.staff("new_child", name="Ben")
        sim.wait(0.5)
        observation = sim.observe()
        ben = observation["profile"]
        self.assertRegex(ben, r"^test_sim_saves_s[1-9]\d*$")  # An earlier run may still own s1 on disk.
        self.assertEqual((observation["staff"]["profile"], observation["paused"], observation["staff"]["child"], observation["scene"]),
                         (ben, False, "Ben", "intro"), "the new child's opening starts at once")
        self.assertEqual((set(observation["steps"].values()), observation["view"]["title"]), ({1}, "Normal"), "from the start")
        sim.staff("child", id="test_sim_saves")
        sim.wait(0.5)
        observation = sim.observe()
        self.assertEqual((observation["profile"], observation["staff"]["child"]), ("test_sim_saves", "test_sim_saves"))
        self.assertEqual([(r["from"], r["to"]) for r in self.reports(sim, "save_switched")],
                         [("test_sim_saves", ben), (ben, "test_sim_saves")])
        self.assert_log_ok(sim)

    def menu(self, sim):
        """Faces the table and waits for its menu."""
        Actor(sim).look_at(tuple(sim.observe()["work_surface"]["position"]))
        for _ in range(40):
            menu = sim.observe()["world"]["menu"]
            if menu and menu["open"]:
                return menu
            sim.wait(0.5)
        self.fail(f"no menu: {sim.observe()['world']} {[e['text'] for e in sim.events('said')][-4:]}")


if __name__ == "__main__":
    unittest.main()
