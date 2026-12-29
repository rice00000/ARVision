# Workshop hub

`entry/hub/workshop_controller.gd`, `entry/fx/impression_ring.gd`, `entry/fx/impression.gd`.

## A child's first visit

The games open in this order. The first three start automatically, with or without a pet. A tap on the cauldron or leaving a game early brings up the menu.

1. **Everyday Objects** opens with [Ready to Study](study-desk.md). The child learns to pinch, carry and release one large notebook. A pencil joins it in the next round. Bookshelf Match and [Make a Sandwich](sandwich.md) are later levels of this same game.
2. **The Dots** teaches the child to send the ball in the direction the dots move.
3. **Hidden Shapes** asks the child to find a toy among overlapping 3D objects.
4. **Butterflies** lets the child catch butterflies with a net.
5. **[Play Ball](play-ball.md)** sends a ball to catch and throw at seven stones.
6. **Turn to Fit** uses a real cup. It appears when the child has a saved cup setup and the computer vision server is reachable.

Playing one game opens the next. A child can reach The Dots before finishing every level of Everyday Objects. Older saves keep their history. The geometric shelf tasks and Odd Color are available through [Research mode](staff-page.md#research-mode) and stay out of the child's menu and ordinary staff game list.

## Using the workshop

- **Cauldron:** the menu. A tap opens it. In a game a pinch on it pauses.
- **Games:** at most three. The next one is straight ahead and biggest, the last two played are beside it. A game that is not open yet is not shown. When all have been played, the one left alone longest comes next.
- **One pinch plays.** The level is the child's next one (`Summonable.recommended`). Staff can start any workshop level from **Games**. The log records a child's own game choice as `hub_game_chosen`.
- **Bubbles:** white behind games, dark behind pets and presents. Opaque, dark rim, never overlapping, never moving by themselves; the thing inside stirs while a hand is near.
- **Pet:** on the table between games. It asks for the game straight ahead and a finished game brings a present to choose. Pinch the paw to [arrange presents](pet.md#arranging-presents). While arranging, the cauldron offers stored presents, the gear stays seated and the check mark restores the game choices.
- **Pause:** ▶ and ✕ over the cauldron. They wait for the child.
- **Help:** a hand that stays on a bubble without pinching is shown how, and told once. A raised hand, or a pinch on Onion while it is quiet. In the hub Onion shows what the hands can do; in a game it asks for the next hint.
- **Opening** waits for the tap, pickup or placement. A reminder follows the current action. Once the child holds the gear, the guide can ask them to put it in place. Dropping it brings back the pickup instruction. After 45 s Onion completes a stalled action and the log records `entry_helped`.
- **Finish:** lift the gear out and let go. It is the only way out for the child. Staff can end the visit from their page.

`tools/hub_shots.tscn` takes pictures.
