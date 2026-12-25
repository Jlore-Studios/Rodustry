# Lane: recipes

See [LANES.md](../LANES.md). What a client's script does to draw units, turrets and effects, and how to do it for many in one loop. It builds on `Pictures`, `Strides`, `Bodies` and `Bursts`
([retained.md](retained.md), [crowds.md](crowds.md), [sparks.md](sparks.md)).

## What there is to gain

On 2026-12-25, `main` at `ed497b3c`, interpreted, 911 by 416. One run each, in which a kind of thing isn't drawn at all, in turns of 22 frames: that is the most that a cheaper way to draw it can gain.

| not drawn | the fight, 46 units in view at first | the crowd (`tools/crowds/wave.txt`), 198 in view at first |
|---|---|---|
| nothing left out | 7.67 ms a frame, 3.21 of it the picture | 17.84 ms, 7.23 |
| units | 0.85 | 0.81 |
| effects | 0.97 | 0.96 |
| turrets | 1.00 | 1.06, so nothing |
| all of them | 0.79 | 0.75 |

So **units are what is worth it**, at 34 to 49 us for one in a picture, and turrets are not. A unit of a crowd is already two or three cells of sheets, but each cell goes through all that any sprite does: a record in a
buffer, a request, the sort, `SpriteFrame.run`, a place in the levels and a sprite.

In sector 27 (`tools/bases/fight.txt`, one run) leaving out the units was 1.00, the effects 0.89, the turrets 0.97 and all of them 0.68. Its units are flyers, novas and atraxes of several teams, few of each. By kind, what drawing one costs
in a picture (without showing it): a puddle 30 us and there are 54, a zenith 57 (12), a horizon 61 (10), a flare 70 (8), an atrax 87 (8), a nova 81 (6), a fuse's shrapnel 77 (5), a meltdown's laser 290 (1).

## A crowd in one loop

What a unit of a crowd looks like is known already: `Strides` has its legs and `Bodies` its body as cells of sheets, painted from what upstream's own methods draw. That is the recipe. New is how a picture is made of it:

- **Joining.** `Renderer.drawGroup` is `Pictures.group` on a client. It has `Pictures.join` look at each unit first. What is the same for all of a type and team is found once in a picture (`look`), and a unit that is like all others is only noted, or passed over if it
  is out of view. There is no box, no `DrawList.own`, no `draw`.
- **Drawing.** Before the draw list sorts, `Pictures.spread` draws each type and team in one flat loop (`drawCrowd`): the step, the sway, the recoil, how dark the cells are, and a hit's flash.
- **Files.** It writes into a `File` of the draw list: arrays of cells of one layer, without a record, a request or a place in the sort for each. The sort has one command for a file, and `SpriteFrame.showFile` shows it in one loop.
- **Whatever is odd is drawn as ever**: a unit that is dead, flies, drowns, has a shield, an item, a build plan, a payload, a mark of a status, or stands in what is liquid, the player's, and the one that is pointed at. So is a type that has a `draw` of its own.
- `Stage.FILES = false` turns all of it off.

`Bodies` and `Strides` now begin at 4 of a type and team in place of 8, and end below 3 in place of 5, since a crowd costs so much less.

**Nothing goes stale**, since nothing is kept: all that `look` finds is found again for each picture, and `spread` lets go of the units.

### What differs from before

In one layer, a crowd lies by its type's and its team's number, and in it as the group has them. Before, all units of a layer lay as the group has them. So where two units of different types overlap, the other one can be on top. It is the same from
picture to picture, and doesn't flicker.

### What proves it

`tests/view/Crowds.spec.luau` draws each type of unit in a crowd and alone, over random states, and compares the sprites; then types and teams mixed, the layers, the light, a scissor, what is out of view, and a group against `EntityGroup.draw`.

### What it gains

`tools/frame/pair.sh` against `main` at `ed497b3c`, 911 by 416 at 60 frames a second, all three runs. The second began with the new one.

| scene | the middle ratio | by the means | 95 in 100 frames within, ms |
|---|---|---|---|
| the fight | 0.94, 0.95, 0.91 | 0.93, 0.95, 0.91 | 17.6 to 16.2, 12.8 to 12.2, 17.3 to 16.1 |
| the crowd (`tools/crowds/wave.txt`) | 0.88, 0.91, 0.88 | 0.87, 0.91, 0.88 | 37.4 to 31.8, 33.6 to 30.8, 39.8 to 36.4 |

`lune run tools/frame/picture build/before` has the picture alone, some 162 units: 0.40 of the time, 27 to 30 us for a unit before and 12 now.

## Tried and left out

| What | What it gave |
|---|---|
| Files alone, with each unit still drawn by itself | 0.89 of the picture, 0.97 of the crowd's frame |
| Effects (`Bursts`) into files too | nothing in the fight, and sector 27 got **slower**, 1.04 to 1.05 in two runs of `pair.sh`. Its effects lie by turns on one another, so 244 cells were 229 runs, and a run costs more than a cell. They are drawn as before |
| `Bodies` from 3 of a type on, ending below 2 | about as 4 and 3 |
| Turrets | not begun: 1.00 and 0.97 without any of them |
