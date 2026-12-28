# Ready to Study

Ready to Study opens **Everyday Objects** in the [workshop](workshop.md). Pinch a prop, carry it to its outline and open your fingers.

## First desk lesson

1. A single notebook and its outline appear at 135% of their usual size. Onion watches as a teaching hand shows how to pick up the notebook, move it and let go. The child can take over during the demonstration.
2. When the child takes the notebook, the guide asks them to open their fingers over the picture. Only the child's placement counts as a pick. A correct placement finishes the first round and Onion cheers.
3. The next round adds the pencil, even if previous matching games gave the child a head start. Later rounds follow the [ladder](adaptive-levels.md) from two to five props.

The lesson runs on the child's first ordinary desk round unless staff have locked the step. [Research mode](staff-page.md#research-mode) uses the assigned step and leaves the child's first lesson available for ordinary play. In `rounds.csv`, look for `v_desk_lesson = 1`, `v_props = 1` and `v_prop_scale = 1.35` to identify the lesson.

## Matching several props

- The other props are drawn anew each round, one from each group of look-alikes (`KINDS` in `trials/study_props.gd`): car or glasses; headphones, scissors or banana; plant, mug, kettle or cap. The bookshelf draws the same way, with a spoon for the pencil. The log names what came (`tray_order`, `chosen`).
- The tray and the pictures are each mirrored or not every round, apart, so no place can be learned by heart.
- All matching outlines are visible initially, with identical ink. Help 1 says to look at the whole shape; 2 makes a prop hop and its outline beat on a gold patch (the bookshelf lights the cubby).
- Release: correct snaps upright and hides that outline; wrong returns to the tray with feedback. Off-desk drops, pauses and tracking loss are unscored; a 0.12 s pinch dropout is tolerated.
- Once every prop matches, the child's own pet hops up behind the desk, watches the pencil write and makes its happy sound. A visiting panda appears if the child has yet to choose a pet or pets are off.
- Per-drop picks, `tidy_seconds` and ending phases are logged. Saves retain the level ID `outline`.
- [Model sources and licenses](../trials/desk/assets/CREDITS.md); in-app attribution: staff page, Setup → Developer. Automated interaction and rendered desktop checks; Quest reach and appearance require headset testing.
