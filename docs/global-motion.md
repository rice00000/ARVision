# Global motion (RDK in 3D)

`trials/motion/`. Original design and shader by Megan ([Mgharv](https://github.com/Mgharv)), ported from XRVision.

**What it measures:** motion coherence in depth. A cloud of dots floats 2.2 m ahead; a fraction (coherence) moves right, left, toward or away, the rest is noise. The child throws a ball the way the dots go.

**One round**

1. The ball waits in front of the chest. A hand resting on it for about 0.12 s takes it. The palm can move within 3.5 cm during that time. Closing the hand on it takes it immediately.
2. Pickup starts the dots, lights the ball and sounds a chime. The child can throw straight away or watch longer. In Break the wall the chime is enough for a fluent throw. The four-way task and check-ins keep their “Throw!” reminder after 2 s.
3. Only palm movement since pickup counts. A sideways push of 11.5 cm is enough in Break the wall. Every mode also checks the throw at 15 cm of travel in any direction. Movement while reaching for the ball and the ball settling into the palm are excluded.
4. **Right:** the dots align into streaks. **Wrong:** all dots show the true way for 1.5 s, then a new direction is drawn at the same coherence, so trying the other side next is only a guess.

Waving no longer finds the answer: one throw, one answer.

- A lost hand or a throw outside the allowed directions returns the ball with the same dots. It logs `motion_dropped` and uses no attempt. A round lost without an answer counts as too hard only if the child still holds the ball.
- **Defs:** `motion.tres` (random-direction noise, skill `global_motion`), `motion_competing.tres` (noise is one opposite flow, skill `global_motion_competing`, coherence never below 0.55), `motion_demo.tres` (Break the wall). Plan: `-- --plan=res://content/sessions/motion.tres`.
- **Break the wall** takes three correct throws. The ball and dots hit the same side of the wall, about 30° off centre on a facing wall. Two hits grow cracks and the third sends the pieces in the thrown direction. A miss leaves earned hits intact. Cracks clear before the next dots appear.
- **Difficulty** appears above the nine round markers. The number and rising bars show the actual ladder step, including changes in dot size at the same coherence. Steady Flow has seven steps and Mixed Flow has eight. Help leaves the step unchanged. Practice, probes and rounds without a ladder step have no difficulty display. The dev controls show current coherence and dot radius separately from the next round's setting.
- **First visit** uses an unscored demonstration and practice in `entry/motion_tutorial.gd`. Throw the ball alone any way, then correctly follow fully coherent dots once to each side. A miss repeats just that side. The hand demonstrates again every second miss.
- **Spoken guidance in Break the wall** uses the same pickup chime in the demo and in play. The first practice prompt locates the ball in front of the chest. After pickup the child hears how to move their hand to either side only if they still hold it after the chime. During play the ball hums for 6 s before a spoken location reminder. After 4 s holding the ball, a single reminder links hand movement to the dots. An off-axis throw gets a sideways movement cue. None of these cues names the correct side or requires reading the difficulty.
- **Waiting for pickup in practice** allows at most two automatic requests per ball, at least 10 s apart. After 12 s a hand can show how to rest on the ball. Pickup stops that demonstration and its reminder. The hand never shows the throw direction.
- **Returning players** skip the lesson in both the workshop and the standalone game. Each save records completion on the second correct throw, before the closing line. Leaving earlier keeps the lesson available for the next visit.
- **Axes:** coherence (driven, 0.9 to 0.15), then fixed: `direction` (0 random, 1-4 right, left, toward, away, 5 random lateral; the tech demo uses 5), `dots`, `dot_radius`, `speed`, `dot_lifetime`, cloud `half_*`, `distance`, `tolerance` (how far off a side still counts, in the cloud's frame frozen at round start).
- **Motion logs** use version 5. The round records heading, plane, flow, seed, tries, hints, first-attempt correctness, grabs, drops and attempts. Each attempt includes the thrown side, palm direction, distance and angle, hand, help, coherence and seed. `look_seconds` runs from the dots appearing, `answer_seconds` from the latest pickup. They can differ after a drop. The legacy `early_throws` field stays zero. Results separate immediate throws, version 4 throws with a mandatory wait, and earlier hand sweeps.
- **Dots:** fully lit inside `half_*`; a 0.12 m shell around it fades each dot at its own depth, with extra dots at the same density (200 lit dots → 328 in all, same signal share). Dots also fade over 0.08 s around each lifetime jump. Their shimmer (`sounds/dots_shimmer.ogg`) loops from the cloud while it shows.
- **Help:** one level, every dot follows the flow. It comes when the child raises a hand, and by itself on the first steps of the menu games' [ladders](adaptive-levels.md). Never in probes.
- **Time limit:** 45 s without a right throw ends the round as a miss (`timed_out`).
- **Tried before:** pinch-sweep-release (Quest drops the pinch as the hand moves); open-hand sweeps (reaching over looked like an answer, and waving left and right soon hit the right one).
- **Staircase** (session plans): moves on `first_try` (solved with no wrong try, no help), like every trial. Pin a level on the staff page or with `Block.difficulty`; pin a direction with `Block.pins`.

**Limits:** coherence is a stimulus parameter, not a clinical threshold; the geometry differs from a calibrated 2D RDK, and toward / away may rest on size and binocular cues. Left or right by chance is right half the time. Thresholds and the 0.8 s dot lifetime are provisional. "Throw!" and the reminders are heard in check-ins too. Noise directions are redrawn each lifetime.

**Reach check.** In the small seated [simulation profile](../tools/sim/profiles.json), the opposite shoulder is 13 cm across and 2 cm above the ball, which sits 32 cm ahead. Moving from the ball centre 12 cm across the body puts the hand about 40.7 cm from that shoulder. The previous 15 cm required about 42.6 cm. The profile assumes 42 cm of comfortable reach. These synthetic dimensions cannot establish how easy the task feels for a child.

**Headset check.** Use [the seated checklist](../entry/HEADSET_TEST.md#10-motion-the-example-and-your-own-throw) to separate difficulty seeing the dots from difficulty holding or throwing the ball. Start with all dots together. Check pickup, small adjustments, directed throws, tracking loss, pause and the child's ability to recognise a change of step without a colour cue.
