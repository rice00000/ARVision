# Staff page

One web page to follow and steer a session from a phone, tablet or laptop. The headset serves it itself (`modules/facilitator/`): no computer, cable, cloud or account. **Nobody needs it:** a child alone gets through everything; staff make it fit them better.

## Open it

1. Phone and headset on the same Wi-Fi. A guest network that keeps devices apart does not work; use a phone hotspot.
2. The headset shows an address and a code at the start, by itself, while no phone has connected at that address.
3. Open the address, type the code. The link then holds the code, which never changes (only reinstalling the app makes a new one): bookmark it, or open it on any other phone.

The address belongs to the Wi-Fi. If the router gives the headset another one, the headset shows it at the next start: open it, and bookmark that. To rule this out, reserve the headset's address in the router. To see the card at any time: left-palm menu pinch, or **Menu → Staff tools** (desktop: **M**, or `http://localhost:8080`; the code is printed in the log).

If the phone goes away, play goes on. A staff pause can be ended in the headset too (**Continue**).

## Headset view on Quest

Use a trusted local network. The staff page and its images travel over HTTP. Keep the pairing code and bookmarked link private. The computer needs only a browser.

1. Open the game and pair the browser as above. Before starting a research session, keep the page visible and accept the system screen-sharing prompt **inside the headset**. The view may include the room and system overlays.
2. Look for **Live** beside **Headset view**. Choose **Full screen** to enlarge it or **Stop preview** to end sharing. Declining leaves the controls available. Use **Start preview** to try again, or if you opened the page during research.
3. Stop the preview before changing participants. Only the requesting tab receives images. Closing the page ends sharing. If the connection drops or the tab stays hidden, an active projection expires after 15 seconds without a frame request. A new projection needs fresh approval.

The preview is silent and targets 10 frames per second. ARVision keeps the latest frame in memory and excludes it from saves and exports. Keep the staff tab visible during research. Preview traffic alone cannot prevent a disconnect pause.

## What is on it

On every page: the child, Pause, "Asked for help", and **Still P07?** while the headset asks who is playing ([handover](pet.md#whose-turn-is-it)).

- **Now** shows the game, round, tries and hints. Use Repeat instruction, Hint, Skip or Stop during play. Finish starts the goodbye. Easier / Harder changes the difficulty. On a ladder a new step restarts the round without scoring it. Lock step holds the difficulty. Table controls include Lower / Raise (2 cm), Set by hands (both flat on the table) and Bring in front.
  In [Play Ball](play-ball.md#changing-the-ball), **Ball** also sets its size, colour, pattern, speed and sound from the next round on.
- **Games** starts any ordinary game, including ones the child has yet to unlock.
- **Saves:** tap one to load it. **⋯**: rename, remove, pet on or off. A removed save can be restored, and stays in the data.
- **Data:** [downloads](data.md), dots results, hand recording.
- **Setup** controls appearance, ordinary game difficulty, participant selection, session settings, developer tools and Research mode.

## Research mode

1. Select the child's existing study code in **Saves**. Check their language and vision settings before starting. Entering research closes the current activity.
2. Open **Setup → Research mode → Start experiment** and confirm the participant. The headset shows a waiting sign and speaks once. The child has no game picker or replay button.
3. Choose a task, 1 to 100 rounds and a fixed step. **Send group** starts it. During play, **Easier** and **Harder** change the next round. They leave the round in progress intact. The game's usual step-specific help still applies.
4. After the group the child waits. **Repeat group** sends the same settings again. You can also edit the task or dose first. **Stop group** keeps finished rounds and stops the current one.
5. **New experiment** uses the same child with a fresh experiment ID. It preserves the previous record. **End experiment** leaves the headset on its final screen. Choose **Return to normal play** to use **Data** or select the next child in **Saves**.

The child's pause button, a staff pause, removing the headset or losing contact with the staff page pauses the group. Confirm who is wearing the headset before resuming. Keep the staff page open on the network while playing. If the app quits, the saved rounds remain in [the export](data.md#research-mode). Start a new experiment after relaunch.

Choose **Basic vision tasks** in the task list for the geometric matching games and Odd Color. They are available only here. [Make a Sandwich](sandwich.md) adds two choices to the form. **Sample** selects separated layers, a whole sandwich or multiple angles. **Observation** defaults to a fixed sample. Select preset rotation for an automatic tour or free exploration for a turn button. The child can move their head in every condition. Repeat group preserves both choices. The three Play Ball tasks add [the ball](play-ball.md#changing-the-ball): size, colour, pattern, speed and sound hold for the whole group.

Research uses its own fixed steps and skips workshop unlocks, pets, rewards and the introductory notebook and wall lessons. A child who needs these lessons can practise in normal play first. Turn to Fit runs separately and is unavailable here.

## If the child missed an instruction

In **Now**, tap **Repeat instruction** to hear the current step again in the headset. The game keeps the same round and score. Only **Hint** counts as staff help. Repeat is available during practice when play is running, the guide is quiet and there is an instruction to give. Check-ins omit it. A tap that arrives after the round changes has no effect.

## Save errors

If **Save error** appears, check the active player and the free space on the headset. A failed save or load leaves the current player selected. Keep the app open while you resolve a storage problem, then retry the action. If the warning persists, preserve the files and their `.bak` copies for recovery.

If a save is unreadable at startup, the page warns that new progress will be lost. Select a working save before playing. The unreadable files stay on the headset.

## Off the head

Play pauses when the headset comes off and goes on when it is back. The page works until the headset sleeps; no app can stop that, so **once per headset** set *Settings → General → Power*: **Sleep mode** and **Display off** to the longest time (names vary by version). The power button always sleeps it.

Not yet checked on a Quest: how long it then stays reachable. Some versions are reported to sleep early anyway.

## Table and seat

Every game uses one level work plane in front of the child, 40 cm below their eyes to start with. The headset finds the seat when the child holds still, then asks for both hands flat on the table: if they do it, the plane goes to that height; if not, play starts anyway and the page says the height is a guess. Recentre or taking the headset off and on finds the seat again and keeps the height.

**Reading real tables is off for now** (`Reality.reads_tables`, reasons there): the room scan is refused to builds Meta has not registered, it needs a scanned room, and depth guesses the height wrongly at times. The code and its tests are kept, to be turned on again.

## Change it

- An action: a line in `Facilitator._actions` and a button with `data-do` in `page.html`. The page can do nothing else.
- Shown live: `state()` (asked for all the time, so no file reads). Folded away: `more()`.
- Every action is logged as `facilitator` (`do` and its values, never a name).
- Everything but the empty page needs the code; five wrong ones lock that device out for a minute. A link with the code in it lets anyone on that Wi-Fi in, so share it with staff only. It is plain HTTP: use a network you trust.
