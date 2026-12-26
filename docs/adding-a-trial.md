# Adding a trial

`trials/find/` is the worked example.

1. **Folder** `trials/<kind>/` holding `<kind>_trial.gd`, `<kind>.tscn`, `<kind>.tres`.
2. **Script** `extends Trial`:
   - `_setup(condition)`: build the round from `condition.value(&"axis")`; `condition.set_value()` anything else you choose (target, seed) so the log can replay it; `say()` the instruction. Never `finish()` here.
   - Judge input in `_on_selected(hand, target, origin, direction)`, `_on_touched(hand, target)`, `_on_sweeping(hand, from, to, seconds)` (every tick of a sweep), `_on_button(hand, action, pressed)` or `_on_tracking(hand, tracked)`. They only run during a live, unpaused round, so drop half-done gestures in `_notification(NOTIFICATION_PAUSED)`.
   - Right: `judge(&"good", at)` then `finish(true, extra)`. Wrong: `judge(&"bad", at)` and `count_try()`. Only rounds solved on the first try without help count as right. Override `too_hard()` when a miss may not mean the step was too hard (the child never began).
   - `_hint(level)`: help from gentlest (1) to `max_hint` (a thing that hops: `Hop`, which a hand can catch anywhere on its way). `_teardown()`: stop what the round started.
   - Use `App.reality.work_surface()` for tabletop layouts, `App.reality.on_work_plane(distance)` for a prop at table height, and `App.reality.in_front(distance)` for an airborne stimulus. Game objects use `Target`. UI buttons use `UITarget` (ray and pinch). Things pinched without a `Target` override `at_hand()`, so no button behind them answers.
   - Override `focus_point()` when the action is not on the work surface (spotlight views centre there).
3. **Scene** whose root has the script. Child nodes are fine; the instance lives for one block. Mark materials the script changes `resource_local_to_scene`.
4. **TrialDef** `.tres`: `scene`, `skill`, `axes` (one `driven`), help timing, `time_limit`, and `requires` (e.g. `&"Detector"`).
5. **Plan:** add a `Block` to a `content/sessions/` plan (`Block.pins` fixes axes for that block), or test it alone with `TestCase.plan_of(def, rounds, ...)`. As a menu game, give its block a [ladder](adaptive-levels.md).
6. **Test:** a `tests/<kind>_test.gd` extending `TestCase` that plays rounds through `input` (SimInput). For whole sessions, teach `tools/sim/child.py` how to answer it and add a scenario in `tests/sim/` ([testing](testing.md)).

Use only `Events`, `App` and the Reality API. No headset checks, no input polling, no own logging.

In workshop games, the cauldron uses tabletop mesh bounds to find space. Keep placement guides in the trial scene so their space is included.
