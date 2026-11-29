# Research trajectories

Staff tools → Tools → Trajectory → Start recording. Stop there to finish. Recording continues across pauses and rounds, and stops before a save switch. For unattended runs pass `-- --trajectory`. Files live in `user://profiles/<id>/trajectory/*.arvtrj`.

Each app frame stores head, hand aim, pinch/grasp state and 26 joint poses per hand. Joint flags distinguish valid position (4), tracked position (8), valid rotation (1) and tracked rotation (2). Ignore invalid components. Frames timestamp the app read in monotonic microseconds. Rigid poses use metres and quaternion xyzw in a fixed segment frame; multiply by the segment pose for world coordinates. Recenter starts a new segment. Recording and round IDs link the event log. Missing sequences and gap events identify writer backpressure; a missing stop indicates an interrupted file.

In a trial's `_setup` register only useful objects:

```gdscript
Events.trajectory_static.emit(&"net", net.global_transform, {height_m = 2.1})
Events.trajectory_dynamic.emit(&"ball", ball.get_global_transform, {radius_m = 0.1})
```

Use world poses. A dynamic callback may return a position or pose; an infinite origin skips a temporarily absent object. Re-register a key to update it, remove it with `Events.trajectory_remove`. Round/scene cleanup is automatic. Use `trajectory_marker` for game verdicts; top-level Transform3D fields are stored in segment coordinates.

```sh
python tools/trajectory.py pull
python tools/trajectory.py inspect capture.arvtrj
python tools/trajectory.py csv capture.arvtrj
python tools/sim/replay.py capture.arvtrj --trial butterfly --until-trial
```

Use `local` instead of `pull` for desktop files. Replay injects head, joints and button edges into a live 60 Hz simulation. Match the original initial state, plan and butterfly seed when comparing catches. Mid-round recordings do not restore a running game's state.

**Headset injection test.** Duplicate the Quest debug export preset with a separate package ID, add the `trajectoryqa` feature and include `tools/trajectory_lab/` in the export. The QA scene drives both skeletons, a moving ball, a partial tracking loss and a reference-frame reset. Install that package over ADB and launch it. After `TRAJECTORY_QA_END` in logcat, use `pull --package <id>` and run `python tools/trajectory_lab/verify.py <file>`. An XR-off Android export can run on a virtual display for unattended device timing.
