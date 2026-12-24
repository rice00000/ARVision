# Difficulty ladders

Every menu game has its own **ladder** (`content/ladders/*.tres`): a list of steps, easiest first. The first step is one a child who has just gained sight can do, usually one or two big things with the answer showing. Each next step changes one thing, and help fades along the way.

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
- **Next game:** recommended once the child is 70% up the ladder, or after 4 rounds that were not right (the ladder has found their step).
- **Finished** (reward, medal) when at least half the rounds were solved.
- A gold bar on the menu card shows how far up the child is.

## Staff

On the [staff page](staff-page.md): **Easier** / **Harder** (one step) and **Stay on this step** during a game, and the same for any game under More → Difficulty and progress, before it is played too. In play, the round starts again on the new step a second after the last tap. `tools/progress.py` draws the games by day.

## The games

| Group | Ladder: first step → last step |
|---|---|
| matching | Shadow Match 1 big thing → 5 · Size Match 2 big → 5 · Color Match 2 big → 6 · Similar Shadows 2 big look-alikes → 6 things · Clutter Search 2 big things, 1 scrap → 4 things, 12 scraps · Ready to Study 2 → 5 · Bookshelf Match 1 → 5 · Make a Sandwich 1 → 3 fillings |
| odd colour | Odd Color opposite → near colors · Odd Color 2 → almost the same · Odd Color Adaptive, endless |
| wholes | Hidden Shapes 2 shapes, big sway → 5 shapes, tiny sway |
| flow | Steady Flow 100% big dots → 50% · Mixed Flow 70% → 15% |
| catching | Butterfly Circle 3 slow → 8 fast · Both Ways 4 → 12 · Butterfly Swarm 100% → 55% · Busy Swarm 70% → 20% |

**Inside a round:** catch-all butterflies also adapt: each catch makes the flock 10% faster, each wrong swing 15% slower.

Session plans (`content/sessions/`) have no ladder: they keep a fixed level or the textbook 2-up / 1-down staircase per skill (`Profile.adapt`), so research data stays comparable.

## Changing or adding one

- **Edit steps:** open the ladder in Godot. Add, remove or reorder steps, change `values` and `help_after`, and write a `label` staff can read.
- **New game:** make a `Ladder` in `content/ladders/` and set it as the block's **Ladder**. The panel, menu, save, log and report pick it up.
- Keep the file name once children have played: it is their place in the save.
- **New kind of difficulty:** add a `TrialAxis` to the trial and use it in `values`.

Tests: `tests/ladder_test.gd` checks every ladder.
