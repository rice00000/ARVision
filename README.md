# ARVision

AR vision training for children who gained sight late (Project Prakash, ages 8–18). Measured trials run over the Quest 3's passthrough: virtual stimuli on the real table, real objects found by computer vision, and the real world itself filtered (contrast, greyscale, edges, dimming).

Godot **4.7.2**, GDScript, Mobile renderer, OpenXR, Godot OpenXR Vendors **5.1.0**, Meta Quest 3.

## Run it

- **Quest 3:** put the Vendors plugin in `addons/godotopenxrvendors/` and install the Android build template, then run the **Meta Quest 3** export preset. No room scan is needed: games use one level plane in front of the child, set to the table by their hands or by staff. Reading real tables is [off for now](docs/staff-page.md#table-and-seat).
- **PC, no headset:** run the project. A simulated living room stands in for the real one. Mouse: right-drag looks, left click points and pinches, left-drag sweeps (wheel: nearer / farther). **H** raises a hand (help), **M** the staff page's address.
- **Meta XR Simulator:** runs as XR; without passthrough it uses the simulated room.
- Options after `--`: `--profile=<id>` (this save for this run only; tests), `--plan=res://content/sessions/<plan>.tres`, `--sim` (simulated room even with passthrough).

Put the headset on and hold still: the opening starts by itself, with no setup and nobody needed.

**[Staff page](docs/staff-page.md):** a web page the headset serves on its own Wi-Fi address. Any phone follows and steers the session from it: pause, hints, difficulty, table height, games, how things look, children. The left-palm menu pinch or **Menu → Staff tools** shows the address and code.

**Quest controls (hands, no controllers):** aim the hand ray at UI and pinch to confirm; touching a button does nothing. UI rays appear for open panels and aimed side entries. In tidy up, reach and pinch a thing, carry it to its sticker, then release. Sweep a hand to answer the dots; no pinch. For butterflies, pinch the net on the table, then swing it to meet them. Raise a hand above your eyes to ask for help. At the end, point at the yellow ball and pinch to play again.

In standalone games, point and pinch **Menu**. **Close** (×) resumes the same round; **Stop this game** (any level) goes back to the levels. Dots at the upper right show a level's rounds (gold done, ringed now); the guide says "Last one!" before the last. In games where help only comes when asked, a child who has not tried for 8 s is told once to raise a hand. **Games** offers Find the object and Global motion. **My room** opens the room to arrange it; its **Shop** sells furniture, pets and rooms. Completed levels and replays earn magic stones. [Home and rewards](docs/home.md).

In workshop games, pinch the cauldron and let go in place to pause. Drag it to move it along the tabletop plane. Pinch ▶ to go on or × to leave. See [workshop](docs/workshop.md).

Run a fixed session with `--plan=res://content/sessions/tech_demo.tres` or `demo.tres`.

## Test

```bash
python tools/test.py
```

Run before submitting changes. For visual changes, also run `python tools/sim/walkthrough.py` and review `build/walkthrough/review.html`. See [testing](docs/testing.md) for targeted checks.

## Where things are

**Research trajectories:** Measured rounds record compact hand and object trajectories to MCAP by default. The staff page (More → Recording) selects Off, Compact or Full. [Format, replay and export](docs/trajectory.md).

```text
core/      Events (signal bus), App, Profile, Save, Log, Module
rig/       head and hands, Pointer, Target, SimInput, DesktopDriver
reality/   Reality API: PassthroughReality (Quest), SimReality + rooms/ (no headset), View, Surface
modules/   voice, feedback, sound, music, cv (Detector), facilitator (staff page), magic (effects), picks (CSV), home, pets...: each one unpluggable
trials/    Trial, TrialDef, Session; one folder per trial
world/     World, Guide, TaskMenu; Adventure, Place, Task
scenes/    Intro, Find the object, Global motion; Main switches the active scene
content/   adventure.tres, places/, tasks/, views/, sessions/
tests/     unit tests, sim/ scenarios      tools/  test runner, sim/ simulated child, CV server
```

See [architecture](docs/architecture.md), [anticipated experiments](docs/experiments.md) and [adding a trial](docs/adding-a-trial.md).

## How to add things

- **Trial:** `trials/<kind>/` with a scene whose root extends `Trial` and a `TrialDef` `.tres`; add a `Block` to a session plan.
- **View preset:** a `View` `.tres` in `content/views/`.
- **Vision preset:** a `VisionPreset` `.tres` in `content/vision/`, listed on the Facilitator node in `main.tscn`.
- **Session:** a `SessionPlan` `.tres` in `content/sessions/`.
- **Difficulty:** edit or add a `Ladder` `.tres` in `content/ladders/` and set it on the game's block; see [ladders](docs/adaptive-levels.md).
- **Task:** a `Task` `.tres` in `content/tasks/`. Each level has a plan, short title, picture (`tools/card_pictures.py`), project and two rewards. [Level configuration](docs/world.md).
- **Saved state:** `save_state()` / `load_state()` on a node ([Save](core/save.gd), as in XRVision).
- **Guide speech:** write the line in `say(...)`; the editor bakes the audio. See [baked speech](docs/baked-speech.md).
- **Sound effect:** add a recipe to `tools/sound/design.py`, the cue to `modules/sound/sound.gd`, then `Events.play(&"cue", at)`. [Mix](modules/sound/README.md).
- **Module:** a node under `Main/Modules` extending `Module`, talking through `Events`. Delete the node to unplug it.
- **Simulated room:** a scene in `reality/rooms/` with `SimSurface` markers and `RealObject`s.
- **Quest code without a headset:** `python tools/xrsim.py test` (Meta XR Simulator rooms); camera frames: `python tools/frames.py pull` / `check` (see docs/testing.md).
- **Progress report:** `python3 tools/progress.py pull` (Quest) or `local` → `build/progress/index.html`: each child's levels, practice and past check-ins over time. Check-ins are parked for maintenance ([check-ins](docs/check-ins.md)).
- **Pick data:** every pick is a row in `<save>/picks.csv` (time, save, game, round, target, picked, correct, seconds, accuracy; see [Picks](modules/picks/picks.gd)). One file for all saves: `python tools/picks.py pull` (Quest) or `local` → `build/picks.csv`.
- **CV on a Quest:** YOLO11n runs on the headset (`addons/yolo`, ONNX Runtime; about 0.3 s a look), no PC needed. The committed `addons/yolo/yolo.aar` is built from `addons/yolo/android/`; after changing the Kotlin, rebuild it with `./gradlew assembleRelease` there (JDK 17, `ANDROID_HOME`). Another model: export it with `yolo export model=<pt> format=onnx imgsz=640` to `modules/cv/yolo11n.onnx`.
