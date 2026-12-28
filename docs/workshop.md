# Workshop hub

`entry/hub/workshop_controller.gd`, `entry/fx/impression_ring.gd`, `entry/fx/impression.gd`.

The children are learning to see, so the menu is few, big, solid and still.

- **Cauldron:** the menu. A tap opens it. In a game a pinch on it pauses.
- **Games:** at most three. The next one is straight ahead and biggest, the last two played are beside it. A game that is not open yet is not shown. When all have been played, the one left alone longest comes next.
- **The first three games start by themselves,** with or without a pet. Blind tests with AI playing the child: "put each toy in its place" next to bubbles, with no toy or shelf in sight, was the moment they were lost. A tap on the cauldron, or leaving a game early, still brings the menu.
- **One pinch plays.** The level is the child's next one (`Summonable.recommended`). Staff start any other game or level from their page.
- **Bubbles:** white behind games, dark behind pets and presents. Opaque, dark rim, never overlapping, never moving by themselves; the thing inside stirs while a hand is near.
- **Pet:** on the table between games. It asks for the game straight ahead and a finished game brings a present to choose. Pinch the paw to [arrange presents](pet.md#arranging-presents). While arranging, the cauldron offers stored presents, the gear stays seated and the check mark restores the game choices.
- **Pause:** ▶ and ✕ over the cauldron. They wait for the child.
- **Help:** a hand that stays on a bubble without pinching is shown how, and told once. A raised hand, or a pinch on Onion while it is quiet. In the hub Onion shows what the hands can do; in a game it asks for the next hint.
- **Opening** waits for the tap, pickup or placement. A reminder follows the current action. Once the child holds the gear, the guide can ask them to put it in place. Dropping it brings back the pickup instruction. After 45 s Onion completes a stalled action and the log records `entry_helped`.
- **Finish:** lift the gear out and let go. It is the only way out for the child. Staff can end the visit from their page.

`tools/hub_shots.tscn` takes pictures.
