# Lane: firsthour

The first hour of a new player, played whole: Ground Zero from no copper to its capture, the planet map, research, Frozen Forest, and
the launch to Cratered Battleground, which v160.8 has next. A script did what the objectives say through `tools/play`, as the owner of a
campaign on a server (`MODE=campaign OWNERS=Ana STRAIGHT=1`). `STATE=file` goes on with a campaign that `keep(file)` in `server(...)` wrote.

To save time the script had the server put in copper, lead, graphite, ammunition and many of the turrets, and hurry the waves. So what it
shows is that each step can be done and is said right, not that a new player holds the waves.

## Found and fixed

| What a player saw | What it was |
|---|---|
| Frozen Forest never said how: its texts were nowhere on a small window, under the list of blocks on a larger one, and dark where they showed | All of its objectives' texts hang on tile 55,58, 15 right of the core and 12 below, and the sector's light was drawn over them. `src/view/Signs.luau`: with no running objective's text on the screen, the nearest stays on the part that the interface leaves free, and texts are over the dark. Upstream has them under it |
| Who lost Frozen Forest again and again never heard that it can be made easier | Upstream asks it once, from the second loss on, behind "Continue". "Start Again", the first button here, went past it. It asks first now, and the dialog is there again after the answer |

## Looked at and found right

Played at 1280x720 unless it says so.

- **Ground Zero**: each objective ends when its thing is done. The camera's way to the drop zone reaches an owner on a
  server, with its texts. The capture is told.
- **The lock of a sector** names what it waits for: Frozen Forest the junction and the router, Cratered Battleground the mender.
- **The launches**: what is chosen arrives and what is paid is gone, no more. 2,444 copper and 1,603 lead became 1,444 and 803 in Frozen
  Forest, for a core of 1,000 and 800. Both landings have their core, and the dialog says when there is too little.
- **Frozen Forest**: every objective ends when it is done. The waves wait for the arc: then 4:17 to the first, and 15 to win.
- **Leaving and coming back**: twelve moments from the first drill to Frozen Forest's last objective, and one with five enemies on their way.
  Wave, countdown, items, buildings with what they hold, units, objectives, flags and research are the same after a save and a load. A block
  that is a third built is so when its owner is back, and goes on from there. Not looked at: what becomes of the items that a ship carries.
- **A friend who joins in the middle** sees the objective, its text, the items and the countdown. The planet map says "Only the host can view
  sectors", the tree says "Locked", and Abandon does nothing, as for upstream's guests.
- **A phone of 667x375**: the texts of both sectors' first steps are on the screen and name what a finger does. Taps
  mine, choose and build a drill, build a power node, and research: the first shows what it costs, with a button. Not every step was played on one.
- **Hints**: moving ends the first and the wheel the second. Those of a phone name no key. The map that the launch hint means is at the bottom right.

## How long it takes

What the game itself asks for, without the time to read, to look for a button or to make a mistake. A ship mines 6 copper a second, as Java's does.

| Step | At least |
|---|---|
| Ground Zero, to the first drill | 25 s |
| to the copper and lead that it asks for, with a few drills and belts | 2 min 30 s |
| to two duos with ammunition, six walls and the first enemies | 6 min 30 s |
| to the scatter, and its minute of waiting | 7 min 40 s |
| Frozen Forest, to the arc | 3,800 copper and 2,600 lead of research alone, before any building. About 12 min by hand with what is left after the launch |
| Frozen Forest's waves | 4:17, then 130 s each: some 35 min for 15 |

Ground Zero's times are a script's, which knows where everything is and had some of it from the server. Frozen Forest's are reckoned, not played.

- **Frozen Forest's rules** as the server plays them: normal difficulty, which is Java's default too, enemies with their own health and
  damage, 130 s between waves. The first four are a dagger, a dagger, two daggers with a mace, and two daggers.
- **Losing Frozen Forest at wave 4 is upstream's.** With four duos and copper at the core the first mace, of the third group that comes, burns the core down,
  and with no turret one dagger is enough. Real Mindustry has the same, unit by unit: `parity/scenarios/campaign-frozen-forest.json`. Eight duos
  with graphite kill that mace in both. The scenario hurries the waves, and has the turrets' ammunition handed to them.
- **After such a loss** "Start Again" launches from Ground Zero and says "Insufficient Core Resources" if all was taken along. "Continue" leads
  to the map, and "Go" back to Ground Zero with what it has, to mine for another launch.

## Open

- What a game over counts ("Buildings Built") began at 0 for an owner who had left and come back. Why wasn't looked into.
- The tech tree opens at the core, and what an objective asks for is often off the screen: the conveyor 1,469 px to the left, the duo 1,409 to
  the right. It is as in Java. Opening it at that node would be an addition.
- With every duo kept in graphite by the server, 6 lost Frozen Forest at wave 8, and 14 stood at wave 12, where the run was cut off.
  What a new player builds by then hasn't been tried.
- `pass(n)` as a script's first step leaves the owner a guest: their client begins to listen with its first drawn frame. Begin with `play(1)`.
