# Lane: light

See [LANES.md](../LANES.md). What light, darkness, fog and weather cost a client. The hour of a planet switches the light on in a campaign, so
the largest bases and most of a campaign's fights are lit.

## Where it stands (2026-12-24)

Slice 1 is done, and it is the only one that was worth it. A fight at night costs what it costs by day and a little for the light itself.

## Measuring

- `FRAME=1 FPS=60 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/lit.txt`: `fight.txt` at night. `BY=function` says who takes it.
- `sh tools/before.sh <commit> build/before`, then `sh tools/frame/pair.sh build/before tools/play/lit.txt` against another commit. Whoever begins
  (`SWAP=1`) seems some 3 in 100 slower in the fight, so do it both ways. Take the train's commit that the branch has joined: a train moves on, and
  the pair then measures other lanes' work too.
- Start two of them at least 10 s apart: they take ports by their process's number.
- Sector 27 lands lit: `MODE=campaign SECTOR=serpulo-27 MENU=1`. There is a day's light of 0.351, weather now and then, no fog of war and no
  background. 82 tiles give light.
- Two runs don't give the same picture, since how long loading takes seeds chance. To compare two ways of drawing, stop the clock within one run,
  and draw that moment both ways.

## What was slow

| | unlit | lit, before slice 1 |
|---|---|---|
| the fight, ms a frame | 12.32 | 18.13 |
| commands, on sprites | 582 on 483 | 1,076 on 865 |
| parts moved a frame | 693 | 1,014 |
| frames that draw the world | 0.5 | 0.7 |

1. `Pictures` kept no unit under light, and `Reach.sees` had every unit of the map drawn, in view or not.
2. The world was drawn in each frame as the camera moved, and the camera moved only then (`edged` in Stage).
3. Rain makes every unit wet, and `Reach` took any status for one that draws. None of the game's does.
4. The lights themselves are cheap: they are one small image already (`Lights`, `LightMap`), not parts.

## Slice 1

- **A kept unit gives its light anew in each picture** (`Pictures.again`): that is one circle for `LightRenderer`, and no sprite. So nothing about light is
  kept, and nothing of it can be out of date.
- **A unit out of view gives its light and draws nothing else** (`Reach.sees`), since a glow reaches further than the sprites do. It has the sway of a mech's
  walk, and none in fog, as `UnitType.draw` has it.
- **Light, weather and the tint under water reach as far beside the view as the camera may go** (`Camera.margin`), so the world rests in every other frame.
  The pace lane wrote the same at the same time (`lane/pace-03-pictures`). Its text is what is here, so that the two join without a conflict.
- **A status counts only if it draws** (`Reach.marked`).
- **A round glow has a way of its own** (`LightMap.round`): 0.68 of the time, and not a byte of 614,400 differs.

Three runs of each in turns against `train/1224-o`:

| `tools/frame/pair.sh`, FPS=60 | time, of before | ms a frame, before | now | 95 in 100 within, before | now |
|---|---|---|---|---|---|
| the fight at night | 0.786, 0.824, 0.805 | 18.5, 17.8, 17.9 | 13.6, 14.2, 14.1 | 34.0, 30.1, 33.6 | 25.2, 24.9, 24.8 |
| the same in rain | 0.803, 0.789, 0.829 | 25.2, 25.6, 24.8 | 18.8, 19.5, 18.8 | 40.6, 42.4, 40.7 | 33.8, 35.2, 34.4 |
| sector 27, a crowded place and flying | 0.913, 0.903, 0.901 | 10.5, 10.3, 10.9 | 9.4, 9.4, 9.9 | 21.6, 21.3, 22.2 | 20.9, 20.0, 20.8 |
| the fight by day | 1.035, 0.968, 1.036 | 12.3, 12.6, 12.8 | 12.8, 12.1, 13.4 | 22.0, 21.9, 20.8 | 20.9, 21.1, 22.4 |

The last row is chance: who begins loses. Roblox is told as much there. In the fight at night 623 parts move and not 898, in rain 857 and not 1,197.

These runs are from before the pace lane's text was taken over, which draws the lights in each picture on a client whose frames are sliced. The pair has
whole frames, where that changes nothing.

How even it is, with slices (`FPS=real SPEED=1.9 ROBLOX=11 PACE=6`, `tools/frame/even.txt` at night), with that text:

| | before | now |
|---|---|---|
| the fight, frames a second | 39.8, 42.0, 37.5 | 49.5, 49.5, 45.3 |
| its longest script in a frame, ms | 21.8, 25.0, 28.6 | 7.9, 8.3, 11.3 |
| flying over it, frames a second | 48.5, 55.5, 56.0 | 52.5, 51.0, 55.0 |
| the camera off an even way, px on average | 10.36, 7.44, 7.01 | 0.21, 0.20, 0.21 |
| the most, px | 36.2, 42.6, 25.5 | 2.3, 2.0, 1.9 |

So flying gains no frames, but the camera glides where it went in steps. In sector 27 (`SPEED=4.5 ROBLOX=8`) there were 60 frames a second before and
after, and the camera was as even: 1.25 px on average before, 1.56 after.

**The picture.** One moment of the lit fight, kept and drawn: the light has no difference. 1,159 and 5,836 of 378,976 pixels differ, all at units:
patches where units lie on each other, and one that is hit, whose white flash is grey in the kept picture of `tools/play`. By day, with the code before
this lane, it is the same (1,137 and 5,950), so it isn't light's. The retained lane had flashes looked at in Studio. Drawn twice, nothing differs.

## Slice 2 (2026-12-30): one base, bright near by and dark from afar

A player's two pictures of a base in Frozen Forest, a minute apart. The light in them is upstream's: a core shard lights 90 units around it, and zoomed
all the way in a window of 911x416 sees 152 by 69, so nothing dark is in view. From afar the night around it is.

A client followed through a whole day, zooming, in the menu, on the planets, in another sector and back, joining anew, with images refused, whole and in slices:
what it shows is the rules' `ambientLight` to a hundredth, but for what is listed here.

- **The dark ended where the last picture did.** Zooming out between two pictures showed a bright border for a frame or two. It goes on for two views on
  each side now, as four plain rectangles (`SpriteFrame.beyond`).
- **A client that joined took second 0, or the last server's, for the hour** until the first snapshot, as upstream's does. It keeps the light that the server's
  rules came with until then (`Universe.netKnown`).
- **Cells of 16 and 32 units were seen as squares.** Off the exact light by up to 32 and 113 of 255 for a radius of 30; cells of 8 by 10, of 4 by 3. `LightMap`
  leaves out the cells that no light reaches, and `Lights.cellFor` takes finer cells for what that saves.
- **`leastLight`** (docs/API.md) is a place's least light at night. The rules stay as they are, so solar panels do.

`LightMap` alone, ms a picture, interpreted (native code differs little):

| seen, lights | cells before | ms | cells now | ms |
|---|---|---|---|---|
| 152x69, a core and a unit | 8 | 0.18 | 8 | 0.16 |
| 480x270, the same | 8 | 0.35 | 6 | 0.26 |
| 607x277, the same | 8 | 0.38 | 6 | 0.27 |
| 1280x720, the same | 16 | 0.41 | 6 | 0.28 |
| 1920x1080, the same | 32 | 0.25 | 8 | 0.17 |
| 480x270, 80 lights | 8 | 2.82 | 8 | 2.88 |
| 1280x720, 80 lights | 16 | 1.40 | 16 | 1.28 |

The fight at night, four pairs in turns: 1.033, 0.987, 1.006 and 1.010 of the time before, which is no difference that can be told from chance.

A minute of Frozen Forest's day after another, how much of the light is gone: 0.00 0.03 0.12 0.21 0.31 0.41 0.50 0.58 0.64 0.67 0.68 0.67 0.63 0.56 0.48 0.39
0.29 0.19 0.10 0.02, then 0.00 for five. Ground Zero has no night (`noLighting`), so who goes on to Frozen Forest can land in the middle of one.

Markers of objectives, plans, selections and ranges are under the light in upstream (`Layer.overlayUI` and `plans`, below `Layer.light`), so the night darkens
them here too. Names, chat and a world's labels are above it.

## Tried, and left out

| What | What it would gain | Why it is out |
|---|---|---|
| Lights that stand still drawn once | All light together costs 3 to 6 in 100 of the fight and some 7 of sector 27. There the painting of lights that could be kept is 0.5 of 16.3 ms with the profiler on, about half of it lines between power nodes. So at most 2 to 3 in 100, and less in Roblox, where `LightMap` is native | Upstream lays each light's color over the last in order, so one image for those that stand and one for the others gives other colors where they meet |
| Lights as parts that glide | nothing | What is dark is one sheet with holes in it. Parts can only add light over it |
| The fog's circles made only for the pictures that are painted, one in six | 0.987 and 0.975 of the time, with fog of war and 40 units of one's own | Under 3 in 100 |
| Rain's own drawing | 4 to 5 in 100 in all, against none | It moves in each frame, so nothing can be kept |
| Snow, sandstorm, spores, fog | 13 to 33 parts more a frame | Little to take |

**Rain's price is the drops that fall off wet units** (`Fx.wet`): some 480 alive in the fight, 420 commands and 235 parts moved a frame. They are
upstream's. `Detail` thins such effects below 30 frames a second, and doesn't know this one. That is for the sparks lane to weigh.

**What is made anew though nothing changed**, from reading: the darkness at walls and at the map's edge is one image, painted when a tile
changes. So are the shadows and what was once seen in the fog. The haze of a scorching world is four sheets a picture, and moves. The one thing left is
the fog's circles, above.

## Open

- `Stands` (the retained lane's #525) keeps no building's sprites under light. It can do as `Pictures` does here: have the building give its light in each picture.
- **A sky** (`backgroundTexture`, `planetBackground`, a callback) still has the world drawn in each frame as the camera moves.
- Drops of rain have their places in a box as large as the furthest zoom sees. Zoomed out that far, the few pixels that the camera goes over between two
  pictures have none.
- A wide view of a base with many lights keeps cells of 16 units: finer ones would take three times as long.
- Nobody has looked at it in Studio yet. The pull request says how.

## Files of other lanes

`Pictures`, `SpriteFrame`, `WorldView` (retained) and `Stage` (pace).
