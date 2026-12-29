# ARVision

AR vision training for children who gained sight late (Project Prakash, ages 8–18). Measured trials run over the Quest 3's passthrough: virtual stimuli on the real table, real objects found by computer vision, and the real world itself filtered (contrast, greyscale, edges, dimming).

Godot **4.7.2**, GDScript, Mobile renderer, OpenXR, Godot OpenXR Vendors **5.1.0**, Meta Quest 3.

## Run it

- **Quest 3:** put the Vendors plugin in `addons/godotopenxrvendors/` and install the Android build template, then run the **Meta Quest 3** export preset. No room scan is needed: games use one level plane in front of the child, set to the table by their hands or by staff. Reading real tables is [off for now](docs/staff-page.md#table-and-seat).
- **PC, no headset:** run the project. A simulated living room stands in for the real one. Mouse: right-drag looks, left click points and pinches, left-drag sweeps (wheel: nearer / farther). **H** raises a hand (help), **M** the staff page's address.
- **Meta XR Simulator:** runs as XR; without passthrough it uses the simulated room.
- Options after `--`: `--profile=<id>` (this save for this run only; tests), `--plan=res://content/sessions/<plan>.tres`, `--sim` (simulated room even with passthrough).

Put the headset on and hold still: the opening starts by itself, with no setup and nobody needed.

**[Staff page](docs/staff-page.md):** a web page the headset serves on its own Wi-Fi address. Any phone follows and steers the session from it: pause, hints, difficulty, table height, games, how things look, saves, data download. The left-palm menu pinch or **Menu → Staff tools** shows the address and code.

**Quest controls (hands, no controllers)**. Aim the hand ray at UI and pinch to confirm. UI rays appear for open panels and aimed side entries. In [Ready to Study](docs/study-desk.md), follow the teaching hand. Pinch the large notebook, carry it to its outline and release. The next round adds the pencil. For the dots, rest a hand briefly on the ball, watch the dots and push the ball their way. No pinch or wait for a signal is needed. The steps above the round dots show the current wall difficulty. For butterflies, pinch the net on the table, then swing it to meet them. In Play Ball, put a hand on the ball to take or catch it and push it away to throw. Raise a hand above your eyes to ask for help. At the end, point at the yellow ball and pinch to play again.

In standalone games, point and pinch **Menu**. **Close** (×) resumes the same round. **Stop this game** returns to the levels. Dots at the upper right show a level's rounds (gold done, ringed now). The guide says "Last one!" before the last. **Games** offers Find the object and Global motion.

If the child misses a step, give them time. In most practice rounds the guide repeats the current action once after six quiet seconds without progress. Where a gesture can be shown without giving away the answer, a hand can demonstrate it after another six quiet seconds. Picking something up, carrying it or moving to the next step stops the old reminder. Staff can also use [Repeat instruction](docs/staff-page.md#if-the-child-missed-an-instruction) during practice. Repetition costs no points and needs no gesture from the child.

The [workshop](docs/workshop.md) opens with Everyday Objects, followed by The Dots, Hidden Shapes, Butterflies, [Play Ball](docs/play-ball.md) and Turn to Fit. The child can look after [a pet](docs/pet.md) and call it with an open palm. The headset asks whose turn it is when it changes heads.

Use [Research mode](docs/staff-page.md#research-mode) to assign repeated rounds at a fixed step, including geometric shelf tasks and Odd Color. Each experiment has its own record under the selected child and leaves workshop progress unchanged.

In workshop games, pinch the cauldron and let go in place to pause. Drag it to move it along the tabletop plane. Pinch ▶ to go on or × to leave. See [workshop](docs/workshop.md).

Run a fixed session with `--plan=res://content/sessions/tech_demo.tres` or `demo.tres`.

## Test

```bash
python tools/test.py
```

Run before submitting changes. For visual changes, also run `python tools/sim/walkthrough.py` and review `build/walkthrough/review.html`. See [testing](docs/testing.md) for targeted checks.

## Where things are

**Research trajectories:** Measured rounds record compact hand and object trajectories to MCAP by default. The staff page (Data → Hand recording) selects Off, Compact or Full. [Format, replay and export](docs/trajectory.md).

```text
core/      Events (signal bus), App, Profile, Save, Log, Module
rig/       head and hands, Pointer, Target, SimInput, DesktopDriver
reality/   Reality API: PassthroughReality (Quest), SimReality + rooms/ (no headset), View, Surface
modules/   voice, feedback, sound, music, cv (Detector), facilitator (staff page), magic (effects), companion (the pet), handover (whose turn), home...: each one unpluggable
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
- **Task:** a `Task` `.tres` in `content/tasks/`. Each level has a plan, short title, picture (`tools/card_pictures.py`), project, wish and thanks. [Level configuration](docs/world.md).
- **Saved state:** `save_state()` / `load_state()` on a node ([Save](core/save.gd), as in XRVision).
- **Guide speech:** write the line in `say(...)`; the editor bakes the audio. See [baked speech](docs/baked-speech.md).
- **Models:** `tools/models/` (Blender scripts, one plain rounded style): pets, presents, the net, desk, sandwich, gear and bubble pictures.
- **Sound effect:** add a recipe to `tools/sound/design.py`, the cue to `modules/sound/sound.gd`, then `Events.play(&"cue", at)`. [Mix](modules/sound/README.md).
- **Module:** a node under `Main/Modules` extending `Module`, talking through `Events`. Delete the node to unplug it.
- **Simulated room:** a scene in `reality/rooms/` with `SimSurface` markers and `RealObject`s.
- **Quest code without a headset:** `python tools/xrsim.py test` (Meta XR Simulator rooms); camera frames: `python tools/frames.py pull` / `check` (see docs/testing.md).
- **Progress report:** `python3 tools/progress.py pull` (Quest) or `local` → `build/progress/index.html`: each child's levels, practice and past check-ins over time. Check-ins are parked for maintenance ([check-ins](docs/check-ins.md)).
- **Research data:** staff page → **Data**: results, head and hands (CSV), or everything, for all children or one. No scripts. [Columns and how to read them](docs/data.md).
- **CV on a Quest:** YOLO11n runs on the headset (`addons/yolo`, ONNX Runtime; about 0.3 s a look), no PC needed. The committed `addons/yolo/yolo.aar` is built from `addons/yolo/android/`; after changing the Kotlin, rebuild it with `./gradlew assembleRelease` there (JDK 17, `ANDROID_HOME`). Another model: export it with `yolo export model=<pt> format=onnx imgsz=640` to `modules/cv/yolo11n.onnx`.
