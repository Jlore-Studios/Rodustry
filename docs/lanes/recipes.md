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
