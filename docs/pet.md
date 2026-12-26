# The pet

The child looks after a pet by playing. What the pet needs is the practice, so there is one loop instead of a game beside a shop.

**One visit is complete by itself:** the pet asks → a game → thanks and a present → … → goodbye. It works for one visit in a lab and for a short one every day at home.

- **Choosing:** on the first visit three pets rise from the cauldron. One pinch, no price.
- **Asking:** the pet turns to the bubble straight ahead and calls; Onion says what it needs (`TaskLevel.wish`). The child may play another game. The first three games need no bubble: they come up on the table after the wish.
- **Present:** after a finished game, whatever the score, the pet is happy, Onion says why (`TaskLevel.thanks`) and there are two presents to choose from. The last four stand around the pet. One not chosen before the child had to go is offered at the start of the next visit. Leaving early brings none and nobody mentions it.
- **Looks:** round, one main colour each, big dark eyes, on a quiet sage cushion with a cream edge so it stands out on any table. It breathes, blinks and looks up at the child. The one a hand aims at in its bubble lifts a paw.
- **Hands:** an open palm calls the pet onto it. A fingertip strokes it.
- **During a game the pet and its presents are gone,** so what the child sees in a measured round never depends on them.
- **No** money, levels, hunger or guilt: nothing gets worse while the child is away.
- **Study arm without rewards:** staff page → Saves → ⋯ → **Pet**. Off, the same games come in the same order with no pet, wish or present. `pet_arm` in [the data](data.md).

## Onion and the pet

| | Onion | The pet |
|---|---|---|
| Is | the guide, the same for everyone | the child's own, chosen by them |
| Helps | the child | nobody: the child helps it |
| Speaks | words | its own sounds only (`pet_<animal>_ask`, `_glad`), always before Onion's words |
| In a game | there, with hints | gone |

Onion cannot look after a pet alone, so it needs the child. If children on the headset watch only Onion, make them one character.

## Whose turn is it?

One headset goes round several children. Before the opening, and when the headset was off for 20 s or more, `Handover` shows the last child's pet and asks whether it is theirs. A pinch on the pet or ✓ goes on (a child who has been here goes straight to the workshop); × starts a new child from the opening. Staff can answer on their page, or pick another child there. A headset only one child uses: **Ask who is playing** off.

The question tells the last child from any other, not the others from each other: a child who has played before but was not the last one is picked by staff on their page. So is every child in the arm without a pet, where there is nothing to recognise.

## Code

`modules/companion/` (`Companion`, `CompanionPet`, `PalmOffer`), `modules/handover/`, and the hub ([workshop](workshop.md)). Both are modules: delete the node to unplug it. The table spot is `EntryLayout.pet_spot()`. A new game needs a `wish` and `thanks` on each level. Pets and presents are `ItemDef`s; their models and clips come from `tools/models/` (Blender 5.3; the command is at the top of each script).

Tests: `tests/companion_test.gd`, `tests/handover_test.gd`. Pictures: `tools/hub_shots.tscn`.

**Not checked on a headset:** hopping onto a real palm, and whether children understand the wishes.
