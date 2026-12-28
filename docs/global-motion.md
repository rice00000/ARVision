# Global motion (RDK in 3D)

`trials/motion/`. Original design and shader by Megan ([Mgharv](https://github.com/Mgharv)), ported from XRVision.

**What it measures:** motion coherence in depth. A cloud of dots floats 2.2 m ahead; a fraction (coherence) moves right, left, toward or away, the rest is noise. The child throws a ball the way the dots go.

**One round**

1. A ball waits in front of the chest. A hand resting on it for 0.5 s takes it (closing the hand takes it at once), and it stays in the hand. No dots until then.
2. The dots start. After 1 s the ball lights up, with a sound and "Throw!".
3. The side the ball leaves by, 15 cm from its place, is the answer. Any movement inside that is free, and nothing before the ball is taken counts.
4. **Right:** the dots align into streaks. **Wrong:** all dots show the true way for 1.5 s, then a new direction is drawn at the same coherence, so trying the other side next is only a guess.

Waving no longer finds the answer: one throw, one answer.

- **Not a wrong answer** (logged apart, no effect on the level): not taking the ball, throwing before it lights up (`motion_early`, it springs back), letting go or throwing between two sides (`motion_dropped`). A round lost without a throw counts as too hard only if the ball had lit up.
- **Defs:** `motion.tres` (random-direction noise, skill `global_motion`), `motion_competing.tres` (noise is one opposite flow, skill `global_motion_competing`, coherence never below 0.55), `motion_demo.tres` (Break the wall). Plan: `-- --plan=res://content/sessions/motion.tres`.
- **Break the wall:** three right throws break a wall (two cracks, then it shatters); a wrong one mends nothing and breaks nothing. The cracks hide while the dots are read. Nine rounds.
- **First time** (`entry/motion_tutorial.gd`): a hand shows one throw, then unscored practice: the ball alone, any way; then every dot one way until two throws in a row are right, one to each side. Nothing is logged.
- **Returning players** skip the lesson in both the workshop and the standalone game. Each save records completion on the second correct throw, before the closing line. Leaving earlier keeps the lesson available for the next visit.
- **Axes:** coherence (driven, 0.9 to 0.15), then fixed: `direction` (0 random, 1-4 right, left, toward, away, 5 random lateral; the tech demo uses 5), `dots`, `dot_radius`, `speed`, `dot_lifetime`, cloud `half_*`, `distance`, `tolerance` (how far off a side still counts, in the cloud's frame frozen at round start).
- **Logged per round** (`log_version` 4): `heading`, `plane`, `flow`, `seed`, `tries`, `hint`, `first_attempt_correct`, `grabs`, `early_throws`, `drops`, `attempts` (side, angle, hand, help, coherence shown, `look_seconds`, `answer_seconds` after the ball lit, the seed of its dots). Earlier versions were swept, not thrown: the results page keeps them apart as older logs.
- **Dots:** fully lit inside `half_*`; a 0.12 m shell around it fades each dot at its own depth, with extra dots at the same density (200 lit dots → 328 in all, same signal share). Dots also fade over 0.08 s around each lifetime jump. Their shimmer (`sounds/dots_shimmer.ogg`) loops from the cloud while it shows.
- **Help:** one level, every dot follows the flow. It comes when the child raises a hand, and by itself on the first steps of the menu games' [ladders](adaptive-levels.md). Never in probes.
- **Time limit:** 45 s without a right throw ends the round as a miss (`timed_out`).
- **Tried before:** pinch-sweep-release (Quest drops the pinch as the hand moves); open-hand sweeps (reaching over looked like an answer, and waving left and right soon hit the right one).
- **Staircase** (session plans): moves on `first_try` (solved with no wrong try, no help), like every trial. Pin a level on the staff page or with `Block.difficulty`; pin a direction with `Block.pins`.

**Limits:** coherence is a stimulus parameter, not a clinical threshold; the geometry differs from a calibrated 2D RDK, and toward / away may rest on size and binocular cues. Left or right by chance is right half the time. Thresholds and the 0.8 s dot lifetime are provisional. "Throw!" and the reminders are heard in check-ins too. Noise directions are redrawn each lifetime.

**Still to check on a headset** (team first, then children): the ball's place, size and 15 cm edge, whether it stays in the hand, both hands and all four directions, tracking loss, system-menu pause, dot visibility over passthrough at 2.2 m, frame rate. The practice works if a child then throws right several times running at full coherence without prompting.
