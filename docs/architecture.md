# Architecture

## One idea

Trials never touch the headset. They ask **`App.reality`** for the real world:

| Reality gives | `PassthroughReality` (Quest) | `SimReality` (no headset, tests) |
|---|---|---|
| Surfaces (`work_surface()`, `surfaces(kind)`) | Meta room scan, else live depth (`DepthSensor`, `TableFinder`: found, then re-checked every look) or both hands flat on the table | `SimSurface` markers in `reality/rooms/` |
| The real thing along a ray (`hit()`) | room-scan colliders, else live depth | room colliders |
| How it looks (`apply_view(View)`, `focus_on()`) | Meta passthrough filter + dim sphere | the same grading as a screen overlay |
| Camera frames (`camera_frame()`) | `QuestCamera` (Passthrough Camera API) | the rendered view |

Input works the same way: on a Quest the headset moves the `Rig`; without one, `SimInput` sets synthetic trackers, so trials get identical hand events. The desktop driver and the tests both use `SimInput`.

UI uses `UITarget`: `Pointer` owns ray focus, pinch confirmation and feedback. Modal panels exclude in-world UI; fingertips touch gameplay targets only.

## Layers

`core` ← `rig`, `reality` ← `modules`, `trials` ← `world` ← `content`. Modules and trials never call each other; they talk through `Events`. `App.module(name)` returns an optional module or null.

## A session

```text
Session ─ waits for App.reality.settled (the child's seat is found) ─ Block ─▶ apply View ─▶ instance trial scene ─▶ per round:
   Block.condition (the child's ladder step, or a level) ─▶ Trial.begin ─▶ child input (Events) ─▶ Trial.finish
   ─▶ Events.trial_ended ─▶ Log line, Ladders.climb (session plans: Profile.adapt, 2-up / 1-down)
```

- **Vision:** the child's profile (`Vision`, [vision profile](vision-profile.md)): their filter is `Session.base_view`, and size axes and help/time limits scale by it.
- **Ladder:** a menu game's steps, easiest first, and each child's place on them (`Ladders`, [difficulty ladders](adaptive-levels.md)).
- **Level:** in session plans, one 0–1 number per skill (`Profile`). `TrialAxis` maps it to real values; keep one driven axis per trial. `Block.pins` fixes other axes per block.
- **Right:** a round counts as right only when solved on the first try without help (`first_try` in the log); retries and help still end in success for the child, and help that came by itself does not count against a slow one.
- **Probe blocks** are unaided and move no level and no ladder: no-help check-ins.
- **Instructions** describe the current action. In practice, `Trial` waits for six quiet seconds without progress before repeating it once. It leaves room for scheduled hints. After six more quiet seconds, a game can demonstrate the gesture if no hint is showing. `SpokenCue` plays only when the guide is free and cancels only its own line. A change of step, a menu or the end of a round discards the old reminder. Check-ins keep their prescribed timing.
- **Help** escalates automatically according to `TrialCondition.help_after` or when the child raises a hand. Every hint is logged. Where a round has several things, help goes after each right one (`help_worked`). Where help only comes when asked (-1), a child who has yet to try can hear how to ask once per block (`help_reminded`). This waits at least 18 s without progress in most games and 8 s after pickup in [Global motion](global-motion.md).
- **Rounds:** `RoundDots` shows a block's rounds; "Last one!" plays in the pause before the last (not in no-pause levels). `Session.stop()` (player menu → Stop this game) ends the whole play unfinished.
- **Log:** `user://profiles/<id>/logs/*.jsonl`, every round with its full condition and view. [What the team gets from it](data.md).
- **Save** keeps ladder places, staircase levels, adventure progress and tutorial completion in `user://profiles/<id>/save.json`. `user://profiles.cfg` lists the saves and the one in use. Both files are replaced through a temporary file, then copied to a sibling `.bak`. Loading tries the backup if the main file is missing or invalid. If neither existing copy is readable, automatic writes to that file stop to preserve the originals.
- **Profile** saves the outgoing player and checks the destination before committing the selection. `Main.restart` then rebuilds the Session, World and stage for the new player. The room, rig and modules stay.

Without a plan the [World](world.md) chooses: it plays one `Task` level (a plan) at a time with `Session.play(plan)`.

`Main` keeps the rig, Reality and modules while loading one activity scene. Scene switches pause, fade, save, clear the outgoing scene and stage, reset the view and load the next scene. `Events.scene_changing` closes menus and clears transient output. Save switches rebuild the current scene.

## Modules

Children of `Main/Modules`; delete a node to unplug it. A trial that needs one lists it in `TrialDef.requires` and the session skips its blocks.

- **Voice:** [baked speech](baked-speech.md) (audio files made ahead of time).
- **Feedback:** positional chimes, a cross for mistakes, a dot for hints, and the level-win flourish.
- **Sound:** named effects (`Events.play(&"place", at)`), from where things happen; menus and scene changes. [Mix and sources](../modules/sound/README.md).
- **Music:** the piano loop under everything; it dips under the voice.
- **Detector:** CV, only while the session plan has a trial that `requires` it (a look takes a Quest about 0.3 s). Sim backend reads `RealObject`s with line of sight; headset backend runs YOLO on the Quest (`addons/yolo` Android plugin, `modules/cv/yolo11n.onnx`); remote backend posts frames to `tools/cv_server.py` (same model on a PC). Labels are COCO names in all.
- **Magic:** gold sparkles on a right pick and a brief transparent trophy animation on a level win.
- **CheckIns:** no-help check-ins; parked for maintenance, not in `main.tscn`. [Check-ins](check-ins.md).
- **Companion:** the child's pet and its presents, between the workshop's games. [The pet](pet.md).
- **Handover:** asks whether the same child is back. [The pet](pet.md#whose-turn-is-it).
- **Home:** the player menu, for the games outside the workshop.
- **Facilitator:** the [staff page](staff-page.md), served by the headset. Optional like every module; a staff pause holds `App.hold_pause(&"facilitator")`.

## Not verified on a headset yet

On a Quest 3 so far: the passthrough camera gives frames (left camera, feed `50`) and the live depth gives points at full frame rate. Not yet checked with the headset worn: that depth points and camera frames line up (the camera pose is the head pose, FOV approximate), passthrough filters.

## The room frame

Reality owns gameplay placement. `placement_frame()` gives the level seat pose, `in_front()` places a stimulus ahead, and `work_surface()` supplies the play plane. `find_seat()` fixes all three once the head holds still, on a plane 40 cm below the eyes; `align_plane()` and `nudge_plane()` move the rig, so the world keeps its place and the plane meets the real table. Room geometry is not used for placement.

After a Quest recentre, or when the headset goes back on, Reality finds the seat again and keeps the height that was set. Real tables are not read for now (`Reality.reads_tables`, [why](staff-page.md#table-and-seat)).
