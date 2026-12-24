# Staff page

One web page to follow and steer a session from a phone, tablet or laptop. The headset serves it itself (`modules/facilitator/`): no computer, cable, cloud or account. **Nobody needs it:** a child alone gets through everything; staff make it fit them better.

## Open it

1. Phone and headset on the same Wi-Fi. A guest network that keeps devices apart does not work; use a phone hotspot.
2. The headset shows an address and a code before the first pairing. Later: left-palm menu pinch, or **Menu → Staff tools** (desktop: **M**, or `http://localhost:8080`; the code is printed in the log).
3. Open the address and type the code. That phone stays paired.

If the phone goes away, play goes on. A staff pause can be ended in the headset too (**Continue**). While the headset sleeps the page cannot reach it.

## What is on it

- **Now:** the child, the game, round, tries and hints, "Asked for help".
- **During a game:** Pause, Give a hint, Stop, Easier / Harder, Stay on this step, Skip. A new step replays the round, unscored.
- **Table height:** Lower / Raise (2 cm), Set from hands (a hand flat on the table), Bring in front.
- **Start a game** at any level, played before or not.
- **More** (folded away): how it looks, children, difficulty and progress of every game, dots results, recording, session, developer.

## Table and seat

Every game uses one level work plane in front of the child, 40 cm below their eyes to start with. The headset finds the seat when the child holds still, then asks for both hands flat on the table: if they do it, the plane goes to that height; if not, play starts anyway. Recentre or taking the headset off and on finds the seat again and keeps the height.

**Reading real tables is off for now** (`Reality.reads_tables`, reasons there): the room scan is refused to builds Meta has not registered, it needs a scanned room, and depth guesses the height wrongly at times. The code and its tests are kept, to be turned on again.

## Change it

- An action: a line in `Facilitator._actions` and a button with `data-do` in `page.html`. The page can do nothing else.
- Shown live: `state()` (asked for all the time, so no file reads). Folded away: `more()`.
- Every action is logged as `facilitator` (`do` and its values, never a name).
- Everything but the empty page needs the code; five wrong ones lock that device out for a minute. It is plain HTTP: use a network you trust.
