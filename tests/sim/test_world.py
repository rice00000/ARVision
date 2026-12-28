"""Play the object scene, switch to motion through the menu, and retain both saves."""

import unittest

from support import Actor, Child, SimCase, research_log


class Adventure(SimCase):
    def button(self, sim, button_id):
        menu = sim.observe()["world"]["menu"]
        return next(b for b in menu["buttons"] + menu["scroll"] if b["id"] == button_id)

    def menu_at(self, sim, place, timeout=15.0):
        """Waits until `place`'s menu is open; returns the world observation."""
        for _ in range(int(timeout / 0.5)):
            world = sim.observe()["world"]
            if world["place"] == place and world["menu"] and world["menu"]["open"]:
                return world
            sim.wait(0.5)
        self.fail(f"no open menu at {place}: {sim.observe()['world']}")

    def press(self, sim, actor, button_id):
        point = tuple(self.button(sim, button_id)["position"])
        side = "left" if actor.body.local(point)[0] < 0 else "right"
        actor.point(side, point, expect=button_id)

    def last_said(self, sim):
        return sim.events("said")[-1]["text"]

    def switch_scene(self, sim, actor, scene):
        for button in ("menu_open", "menu_games", "menu_game_" + scene):
            point = tuple(sim.observe()["player_menu_buttons"][button])
            side = "left" if actor.body.local(point)[0] < 0 else "right"
            actor.point(side, point, expect=button)
            sim.wait(0.35)
        sim.wait(0.6)
        self.assertEqual(sim.observe()["scene"], scene)
        self.assertFalse(sim.observe()["paused"])
        actor.look_at(tuple(sim.observe()["work_surface"]["position"]))

    def test_table_then_switch_to_the_wall(self):
        sim = self.launch(None, profile="test_sim_world", seat=(0.0, 0.0, 40))
        actor = Actor(sim)
        self.assertEqual(sim.observe()["view"]["title"], "Normal", "the room starts in normal colour")
        for _ in range(30):
            if sim.observe()["world"]["guide"]["visible"]:
                break
            sim.wait(0.5)
        self.assertTrue(sim.observe()["world"]["guide"]["visible"], "seated 40 degrees away: the guide shows the way")
        self.assertIn("Turn to your alchemy table", self.last_said(sim))

        actor.swivel(-40)  # turns the chair to the table
        world = self.menu_at(sim, "Alchemy table", timeout=5)
        self.assertFalse(world["guide"]["visible"])
        self.assertEqual([(b["id"], b["current"]) for b in world["menu"]["buttons"]],
                         [(f"task_tidy_shelf_{name}", name == "shadow") for name in
                          ("shadow", "similar_shadows", "outline", "bookshelf", "sandwich", "size")], "the first three rows")
        self.assertEqual([b["title"] for b in world["menu"]["buttons"]],
                         ["Shadow Match L1", "Similar Shadows L2", "Ready to Study L1", "Bookshelf Match L1", "Make a Sandwich L1",
                          "Size Match L1"])
        self.press(sim, actor, "task_tidy_shelf_shadow")
        self.assertEqual(sim.events("reported", "task_chosen")[-1]["data"], {"task": "tidy_shelf", "level": 1, "level_id": "shadow"})
        Child(sim, seed=3).play()
        self.assertTrue(sim.run_until(("reported", "task_done"), timeout=10))
        ends = self.round_ends(sim)
        self.assertEqual(len(ends), 5, "five rounds: room to adapt")
        self.assertTrue(all(e["data"]["view"]["title"] == "Normal" for e in ends), "played in normal colour")
        self.assertEqual((ends[0]["data"]["step"], ends[0]["data"]["values"]["things"]), (1, 1), "a new child starts with one thing")
        steps = self.reports(sim, "step")
        self.assertEqual([s["ladder"] for s in steps], ["visual_matching.shadow"] * 5, "every round moves its own ladder")
        self.assertEqual([e["data"]["step"] for e in ends], [s["before"] for s in steps], "each round plays the child's step")
        climbed = (steps[-1]["after"] - 1) / (steps[-1]["steps"] - 1)
        missed = sum(s["outcome"] != "right" for s in steps)
        picks = [line["data"] for line in research_log.read(sim.observe()["log_path"]) if line["type"] == "pick"]
        puts = self.reports(sim, "put")
        self.assertEqual([pick["correct"] for pick in picks], [put["correct"] for put in puts], "a row per put")

        world = self.menu_at(sim, "Alchemy table")
        intro = "Point and pinch a card to play."
        self.assertEqual(sum(e["text"].startswith(intro) for e in sim.events("said")), 2,
                         "the gameplay intro plays on the first open and on return")
        self.assertEqual(sim.observe()["view"]["title"], "Normal", "completing the shelf keeps normal colour")
        self.assertFalse(world["guide"]["visible"], "motion lives in another scene")
        ready = climbed >= 0.7 or missed >= 4  # Ladders.ready
        self.assertEqual([b["current"] for b in world["menu"]["buttons"]], [not ready, ready] + [False] * 4,
                         "level 2 lights up once level 1 is climbed, else level 1 again")

        actor.look_at(tuple(sim.observe()["work_surface"]["position"]))  # back at the menu, not the last toy
        self.switch_scene(sim, actor, "global_motion")
        world = self.menu_at(sim, "Spell wall", timeout=15)
        self.assertFalse(world["guide"]["visible"], "nothing new left elsewhere: the guide rests")
        self.assertEqual([(b["id"], b["current"]) for b in world["menu"]["buttons"]],
                         [("task_break_wall_steady_flow", True), ("task_break_wall_mixed_flow", False)], "the wall's own list")
        self.press(sim, actor, "task_break_wall_steady_flow")
        Child(sim, seed=4).play()
        self.assertTrue(sim.run_until(("reported", "task_done"), timeout=15))
        ends = [e for e in self.round_ends(sim) if e["skill"] != "visual_matching"]
        self.assertEqual(len(ends), 9, "nine wall rounds, after the lesson")
        broken = sum(e["success"] for e in ends) // 3
        self.assertEqual(len(self.reports(sim, "wall_break")), broken, "three right throws to a wall, none from the lesson")
        self.assertTrue(all(e["data"]["view"]["title"] == "Normal" for e in ends))
        world = self.menu_at(sim, "Spell wall")
        self.assertEqual(sim.observe()["view"]["title"], "Normal", "completing the wall keeps normal colour")
        self.assertEqual(len(sim.events("reported", "place_entered")), 2, "one place in each scene")
        self.assert_log_ok(sim)
        sim.close(keep_profile=True)

        again = self.launch(None, profile="test_sim_world", keep_profile=True)
        world = self.menu_at(again, "Alchemy table")
        self.assertEqual(world["done"], {"tidy_shelf": ["shadow"], "break_wall": ["steady_flow"]}, "saved")
        self.assertEqual(again.observe()["view"]["title"], "Normal", "relaunching keeps normal colour")
        self.assertFalse(world["guide"]["visible"], "everything open was seen before: no nagging")
        returning = Actor(again)
        self.switch_scene(again, returning, "global_motion")
        self.menu_at(again, "Spell wall")
        self.press(again, returning, "task_break_wall_steady_flow")
        self.assertTrue(again.run_until("trial_started", timeout=15))
        self.assertFalse(again.observe()["stimuli"]["layout"]["teaching"], "the throw lesson survives a relaunch")

    def test_every_card_can_be_aimed_at_with_every_body(self):
        for body in ("small", "medium", "large"):
            with self.subTest(body=body):
                sim = self.launch(None, profile=f"test_sim_world_reach_{body}", body=body)
                actor = Actor(sim, body)
                for place, scene in (("Alchemy table", "find_object"), ("Spell wall", "global_motion")):
                    if scene == "global_motion":
                        actor.look_at(tuple(sim.observe()["work_surface"]["position"]))
                        self.switch_scene(sim, actor, scene)
                    menu = self.menu_at(sim, place)["menu"]
                    reached = set()
                    while True:
                        points = [tuple(button["position"]) for button in menu["buttons"]]
                        actor.look_at(tuple(sum(axis) / len(points) for axis in zip(*points)))
                        for button, point in zip(menu["buttons"], points):
                            side = "left" if actor.body.local(point)[0] < 0 else "right"
                            actor.body.check_view(sim.observe()["head"], point)
                            actor.move_hand(side, actor.body.ready(side), at=point)
                            self.assertEqual(sim.observe()["hands"][side]["aimed"], button["id"])
                            reached.add(button["id"])
                        if not any(b["id"] == "level_scroll_down" and b["enabled"] for b in menu["scroll"]):
                            break
                        self.press(sim, actor, "level_scroll_down")
                        next_menu = sim.observe()["world"]["menu"]
                        self.assertEqual(next_menu["first_row"], menu["first_row"] + 1, "one row per pinch")
                        menu = next_menu
                    self.assertEqual(len(reached), 11 if scene == "find_object" else 7)
                    if scene == "find_object":
                        self.assertIn("task_tidy_shelf_bookshelf", reached)
                        self.assertIn("task_tidy_shelf_odd_color_adaptive", reached)
                        self.press(sim, actor, "level_scroll_up")
                        self.assertEqual(sim.observe()["world"]["menu"]["first_row"], 2)
                sim.close()


if __name__ == "__main__":
    unittest.main()
