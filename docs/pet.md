# The pet

The child looks after a pet by playing. What the pet needs is the practice, so there is one loop instead of a game beside a shop.

**One visit is complete by itself:** the pet asks → a game → thanks and a present → … → goodbye. It works for one visit in a lab and for a short one every day at home.

- **Choosing:** on the first visit three pets rise from the cauldron. One pinch, no price.
- **Asking:** the pet turns to the bubble straight ahead and calls; Onion says what it needs (`TaskLevel.wish`). The child may play another game. The first three games need no bubble: they come up on the table after the wish.
- **Present:** after a finished game, whatever the score, the pet looks at the bubbling cauldron, Onion says why the pet is happy (`TaskLevel.thanks`) and two presents rise. The chosen one fills an empty place on the mat. If all four places are full, it goes into the cauldron for later. A choice still owed at goodbye waits for the next visit. Leaving a game early brings no present.
- **Looks:** round, one main colour each, big dark eyes, on a quiet sage cushion with a cream edge so it stands out on any table. It breathes, blinks and looks up at the child. The one a hand aims at in its bubble lifts a paw.
- **Hands:** an open palm calls the pet onto it. A fingertip strokes it.
- **During measured play the pet and its presents are gone.** Once the last match on the [study desk](study-desk.md) is scored, the child's own pet studies there. A panda visits if the child plays without a pet.
- **No** money, levels, hunger or guilt: nothing gets worse while the child is away.
- **Study arm without rewards:** staff page → Saves → ⋯ → **Pet**. Off, the same games come in the same order with no pet, wish or present. `pet_arm` in [the data](data.md).

## Arranging presents

When the game bubbles are up and the child has a present, pinch the paw on the front of the mat. The pet makes room, four rings show the places and the cauldron shows up to three kinds of stored presents. The arrow cycles through the rest. With nothing stored yet, a teaching hand shows how to put a present away. Raise a hand to see a demonstration.

- Pinch and carry a present to the cauldron. Release when the brew lights up. Take it back from its bubble the same way, aiming at a ring. Reaching and pointing both work.
- Move a present to another ring to move or swap it. Dropping a bubble on an occupied place puts the previous present back in the cauldron.
- A miss, tracking loss or pause leaves the layout intact. Each valid release saves the four places with this child. Earlier saves keep the positions of their last four presents and all the others are available in the cauldron.
- Pinch the check mark to return to the games. Now pinching a present lets the pet try it. It bats the ball, drinks from the bowl, naps on the bed or cheers for the other presents. A bed left on the mat is where the pet sleeps at goodbye.

## Onion and the pet

| | Onion | The pet |
|---|---|---|
| Is | the guide, the same for everyone | the child's own, chosen by them |
| Helps | the child | nobody: the child helps it |
| Speaks | words | its own sounds only (`pet_<animal>_ask`, `_glad`), always before Onion's words |
| During a measured round | there, with hints | gone |

Onion cannot look after a pet alone, so it needs the child. If children on the headset watch only Onion, make them one character.

## Whose turn is it?

One headset goes round several children. Before the opening, and when the headset was off for 20 s or more, `Handover` shows the last child's pet and asks whether it is theirs. A pinch on the pet or ✓ goes on (a child who has been here goes straight to the workshop); × starts a new child from the opening. Staff can answer on their page, or pick another child there. A headset only one child uses: **Ask who is playing** off.

The question tells the last child from any other, not the others from each other: a child who has played before but was not the last one is picked by staff on their page. So is every child in the arm without a pet, where there is nothing to recognise.

## Code

`modules/companion/` (`Companion`, `CompanionPet`, `PalmOffer`), `modules/handover/`, and the hub ([workshop](workshop.md)). Both are modules: delete the node to unplug it. The table spot is `EntryLayout.pet_spot()`. A new game needs a `wish` and `thanks` on each level. Pets and presents are `ItemDef`s; their models and clips come from `tools/models/` (Blender 5.3; the command is at the top of each script).

Tests in `tests/companion_test.gd`, `tests/present_layout_test.gd`, `tests/pet_use_test.gd`, `tests/desk_test.gd` and `tests/handover_test.gd`. Run `tools/hub_shots.tscn` with `-- --profile=test_capture --mode=play --mat` for pictures.

Headset checks still needed include hopping onto a real palm, reaching the back rings, dragging to the rim and whether children understand the wishes and discover the paw.
