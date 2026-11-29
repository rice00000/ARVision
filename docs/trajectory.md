# Research trajectories

Staff tools → Tools → Trajectory selects Off, Compact (default), or Full for this save. Both formats write binary files in `user://profiles/<id>/trajectory/`. Use Python on a computer to export CSV.

- **Compact** writes one file per measured round. At 12 Hz during active play it stores head position and each hand's palm, index tip and thumb tip in signed millimetres. CSV converts to metres and leaves unavailable measurements blank. No aim or rotations. A 30-minute round with one moving object uses about 1.66 MB plus events.
- **Full** continuously stores head, aim and all joint poses every app frame, including menus. Select Full for input replay or rapid movement. `-- --trajectory` selects Full for the run.
- **Events** use monotonic microseconds. Each segment fixes a coordinate frame until recenter. A round ID links the research log. In Compact, button edges, judgments and tracking changes retain their event times. Marker hand snapshots use millimetres in left/right palm, index, thumb order. Each key_point_tracking hand mask uses two bits per point (valid, tracked). Gap events mark writer backpressure.

In a trial's `_setup` register only useful objects:

```gdscript
Events.trajectory_static.emit(&"net", net.global_transform, {height_m = 2.1})
Events.trajectory_dynamic.emit(&"ball", ball.get_global_transform, {radius_m = 0.1, compact = true})
```

Compact includes static objects unless marked `compact = false`, and moving objects marked `compact = true`. Use world poses. A dynamic callback may return a position or pose. An infinite origin skips a temporarily absent object. Re-register a key to update it, or remove it with `Events.trajectory_remove`. Round/scene cleanup is automatic. Use `trajectory_marker` for game verdicts. Top-level Transform3D fields are stored in segment coordinates.

```sh
python tools/trajectory.py pull
python tools/trajectory.py inspect capture.arvtrj
python tools/trajectory.py csv capture.arvtrj
python tools/sim/replay.py capture.arvtrj --trial butterfly --until-trial
```

Use `local` instead of `pull` for desktop files. Replay injects head, joints and button edges into a live 60 Hz simulation. Match the original initial state, plan and butterfly seed when comparing catches. Mid-round recordings do not restore a running game's state.

**Headset injection test.** Duplicate the Quest debug export preset with a separate package ID, add the `trajectoryqa` feature and include `tools/trajectory_lab/` in the export. The QA scene drives both skeletons, a moving ball, a partial tracking loss and a reference-frame reset. Install that package over ADB and launch it. After `TRAJECTORY_QA_END` in logcat, use `pull --package <id>` and run `python tools/trajectory_lab/verify.py <file>`. An XR-off Android export can run on a virtual display for unattended device timing.
