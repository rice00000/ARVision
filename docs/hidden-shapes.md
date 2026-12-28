# Hidden Shapes

Match a solid toy to the pale example in the ring above a tabletop carousel. Look around the toys, wave sideways to rotate them one place, then pinch the match. Every toy comes to the front. A quick pinch works. The caught toy follows a short pull before spinning up into the ring. A wrong pick wobbles and can be tried again.

## Play

- Choose **Hidden Shapes** in the workshop. The same six rounds run directly with `-- --plan=res://content/sessions/stir.tres`.
- On a PC, use right drag to look down and A/D to peek sideways. Drag left or right with the left button from empty space to turn. Click a toy to pinch it. H asks for help.
- The first unaided round up through step 3 shows a short sweep. It leaves the original layout in place. Pinching the example prompts the player to look below and counts as a fumble.
- The first hint brings the target to the front and makes it bob. The next turns it gold. Probes have no teaching hand, hover response or hints.
- The nine steps add toys from two to five and increase occlusion. The existing `sway` axis now sets the relative heights of front and back toys. Their height offset in metres is `(0.023 - sway) * cos(angle)`. All toys turn by one slot regardless of the setting.

## Data

The game keeps the `stir` ID, `motion_parsing` skill and ladder so existing saves still work. Use `v_format = carousel_3d` to separate this version in exports. Scores and difficulty steps have different meanings in the old data.

- Each round records the shape order, colours, target, initial angle, orbit radius and rise. Colour is randomized independently of shape. The example has a neutral finish.
- `waves` counts player turns, excluding demonstrations and hints. Zero means the player made no turns. It says nothing about head movement or automatic help. `stir_wave` records direction and hand. The first answer captures the turn count and whether a turn was in progress.
- `picks` holds the chosen shapes in order. A pinch uses distance to the rotated solid in three dimensions, with 22 mm of tolerance. The same rule applies to every toy.
- [Trajectory recording](trajectory.md) stores the example pose, the individual toy poses and a marker per pick.

## Checks

Run `python tools/test.py --only stir`. Use [the headset checklist](../entry/HEADSET_TEST.md#11-the-workshop-menu-and-hidden-shapes) for visibility, gesture control and reach. Synthetic body profiles only check the assumed geometry.

For a rendered walkthrough, run `godot --xr-mode off --path . res://tools/stir_shots.tscn -- --profile=test_stir_shots --mode=play --step=7`. Screenshots go to `build/stir/`.
