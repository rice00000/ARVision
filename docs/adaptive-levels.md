# Difficulty ladders

A **ladder** (`content/ladders/*.tres`) lists the difficulty steps for a level, easiest first. Most start with one or two big things and the answer showing. Help fades as the steps get harder. Turn to Fit has its own sequence outside the ladder system.

A step holds what the round is made of (`values`: the trial's axes) and when help comes (`help_after`: 0 = showing from the start, seconds without progress, or -1 = only when the child asks).

## How a child climbs (`core/ladders.gd`, autoload `Ladders`)

| The round | The child |
|---|---|
| Right first time | up a step at once until the first miss (quick start), then after two in a row |
| Right first time, after help that came by itself | stays (slow is not wrong) |
| A wrong try, help asked for, not solved | down a step |

- Help the step shows from the start counts as part of the step, so solving it with that help is right. The log's strict `first_try` still says there was help.
- **Stuck:** every second wrong try in a round brings help within 3 s.
- **Head start:** a child who has never played a game starts it part of the way up, by how far they got on the others in its `group`.
- After the child finishes a level, the next level is recommended if they have climbed 70% of its ladder or had four rounds scored as neutral or wrong. The [workshop](workshop.md) opens the next game after playing the previous one.
- The workshop counts a full set of rounds as finished. In the standalone level menus, a ladder level earns a medal when the child solves at least half the scored rounds.
- A gold bar on the menu card shows how far up the child is.

## Staff

In ordinary play, use **Easier**, **Harder** or **Lock step** on the [staff page](staff-page.md) during a game. **Setup → Difficulty** also lets staff adjust an ordinary level before play. A step change restarts the current round a second after the last tap.

In [Research mode](staff-page.md#research-mode), staff assign a fixed step and a number of rounds. A step change takes effect on the next round. The child's saved steps and workshop unlocks stay unchanged.

## Ordinary play

| Group | Level | First to last step |
|---|---|---|
| matching | [Ready to Study](study-desk.md) | 2 to 5 props |
| matching | Bookshelf Match | 1 to 5 props |
| matching | [Make a Sandwich](sandwich.md) | 1 to 3 fillings |
| flow | Steady Flow (The Dots) | 100% of dots moving together to 50% |
| flow | Mixed Flow (Global motion menu) | 70% to 15% |
| wholes | Hidden Shapes | 2 toys in clear view to 5 with more overlap |
| catching | Butterfly Circle | 3 slow butterflies to 8 fast ones |
| catching | Both Ways | 4 to 12 butterflies |
| catching | Butterfly Swarm | 100% moving together to 55% |
| catching | Busy Swarm | 70% to 20% |
| ball | [Rolling Ball, Bouncing Ball, Flying Ball](play-ball.md) | 24 cm in 3 seconds to the middle, to 7 cm in 1.2 seconds to either side |

The first ordinary Ready to Study lesson uses one large notebook, then a notebook and pencil. This introduction works even with a head start. A locked step or research assignment uses the chosen step's prop count.

While staff set the ball's size or speed on their page, rounds of Play Ball leave the step where it is.

**Inside a round:** catch-all butterflies also adapt: each catch makes the flock 10% faster, each wrong swing 15% slower.

## Research tasks

Research mode also offers the following [shelf and colour tasks](tidy.md). They stay out of the workshop, standalone level menus and ordinary staff controls.

| Group | Level | First to last step |
|---|---|---|
| matching | Shadow Match | 1 to 5 things |
| matching | Similar Shadows | 2 look-alikes to 6 things |
| matching | Size Match | 2 to 5 sizes |
| matching | Color Match | 2 to 6 colours |
| matching | Clutter Search | 2 things and 1 scrap to 4 things and 12 scraps |
| odd colour | Odd Color | Opposite to near colours |
| odd colour | Odd Color 2 | Different to almost identical colours |

Odd Color Adaptive is an endless plan. It is excluded from both ordinary play and research assignments.

Session blocks without a ladder use a fixed difficulty or a staircase per skill (`Profile.adapt`).

## Changing or adding one

- **Edit steps:** open the ladder in Godot. Add, remove or reorder steps, change `values` and `help_after`, and write a `label` staff can read.
- **New game.** Make a `Ladder` in `content/ladders/` and set it as the block's **Ladder**. Check the task's [ordinary level list](world.md) and the workshop activity before offering a level to children.
- Keep the file name once children have played: it is their place in the save.
- **New kind of difficulty:** add a `TrialAxis` to the trial and use it in `values`.

Tests: `tests/ladder_test.gd` checks every ladder.
