# Ready to Study

The first level of Everyday Objects in the workshop. Take a prop from the tray and release it over its outline. A new child starts with the notebook and pencil; its [ladder](adaptive-levels.md) goes up to five props.

- The other props are drawn anew each round, one from each group of look-alikes (`KINDS` in `trials/study_props.gd`): car or glasses; headphones, scissors or banana; plant, mug, kettle or cap. The bookshelf draws the same way, with a spoon for the pencil. The log names what came (`tray_order`, `chosen`).
- The tray and the pictures are each mirrored or not every round, apart, so no place can be learned by heart.
- All matching outlines are visible initially, with identical ink. Help 1 says to look at the whole shape; 2 makes a prop hop and its outline beat on a gold patch (the bookshelf lights the cubby).
- Release: correct snaps upright and hides that outline; wrong returns to the tray with feedback. Off-desk drops, pauses and tracking loss are unscored; a 0.12 s pinch dropout is tolerated.
- Once every prop matches, the child's own pet hops up behind the desk, watches the pencil write and makes its happy sound. A visiting panda appears if the child has yet to choose a pet or pets are off.
- Per-drop picks, `tidy_seconds` and ending phases are logged. Saves retain the level ID `outline`.
- [Model sources and licenses](../trials/desk/assets/CREDITS.md); in-app attribution: staff page, Setup → Developer. Automated interaction and rendered desktop checks; Quest reach and appearance require headset testing.
