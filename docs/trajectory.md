# Research trajectories

The [staff page](staff-page.md) (Data → Hand recording) selects Off, Compact (default), or Full for this save. Recordings use MCAP with Zstandard-compressed chunks in `user://profiles/<id>/trajectory/`. Frames use [Protobuf](../modules/trajectory/trajectory.proto). Events use JSON.

- **Compact** writes one file per measured round. At 12 Hz during active play it stores head position and each hand's palm, index tip and thumb tip in signed millimetres. CSV (Data → Head and hands on the page, or the tool below) converts to metres and leaves unavailable measurements blank. Compact captures positions for analysis. Use Full to replay aim and rotations.
- **Full** continuously stores head, aim and all joint poses every app frame, including menus. Select Full for input replay or rapid movement. `-- --trajectory` selects Full for the run.
- **Events** use monotonic microseconds. Each segment fixes a coordinate frame until recenter. A round ID links the research log. In Compact, button edges, judgments and tracking changes retain their event times. Marker hand snapshots use millimetres in left/right palm, index, thumb order. Each key_point_tracking hand mask uses two bits per point (valid, tracked). Gap events mark writer backpressure.

Compact normally queues a chunk each second and Full every 250 ms. Abrupt shutdown can lose the current chunk and any queued writes.

In a trial's `_setup` register only useful objects:

```gdscript
Events.trajectory_static.emit(&"net", net.global_transform, {height_m = 2.1})
Events.trajectory_dynamic.emit(&"ball", ball.get_global_transform, {radius_m = 0.1, compact = true})
```

Compact includes static objects unless marked `compact = false`, and moving objects marked `compact = true`. Use world poses. A dynamic callback may return a position or pose. An infinite origin skips a temporarily absent object. Re-register a key to update it, or remove it with `Events.trajectory_remove`. Round/scene cleanup is automatic. Use `trajectory_marker` for game verdicts. Top-level Transform3D fields are stored in segment coordinates.

```sh
python -m pip install -r tools/requirements.txt
python tools/trajectory.py pull
python tools/trajectory.py inspect capture.mcap
python tools/trajectory.py csv capture.mcap
python tools/trajectory.py migrate legacy.arvtrj
python tools/sim/replay.py capture.mcap --trial butterfly --until-trial
```

Use `local` instead of `pull` for desktop files. Replay injects head, joints and button edges into a live 60 Hz simulation. Match the original initial state, plan and butterfly seed when comparing catches. Mid-round recordings do not restore a running game's state.

**Device injection test.** Duplicate the Quest debug preset with a separate package ID, add the `trajectoryqa` feature and include `tools/trajectory_lab/`. Pass `-- --qa-device` to exercise Compact and Full with synthetic tracking. After `TRAJECTORY_QA_END` in logcat, pull with `--package <id>` and run `python tools/trajectory_lab/verify.py <file.mcap>` for each file. An XR-off Android export can run on a virtual display. On PC, `--qa-soak` runs a 30-minute Compact round using the simulated clock with `--fixed-fps 60`.
