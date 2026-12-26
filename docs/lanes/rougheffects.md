# Lane: rougheffects

See [LANES.md](../LANES.md). Effects, bullets, trails, fires, puddles, lights, weather, shadows and sounds on a client that is late: what may be left out, shared, rounded or late, since on 2026-12-26 the owner allowed what
nobody misses to be lossy. What tells of danger (a bullet, a unit, a building, a warning) stays there and in its place.

It builds on [sparks.md](sparks.md) (an effect is one cell of a sheet), [light.md](light.md) and [recipes.md](recipes.md).

## What there is

| Step | What it does | Its switch, while the game runs |
|---|---|---|
| 1 | `src/view/Load`: how late a client is, from 0 to 1. `src/view/Sparing`: of each small kind of effect, a part of the screen has a new one only when the last one there is a share of its life old | `Load.on = false`. `Load.forced = 1` has it all the way, whatever the frames do |
| 2 | `roblox/client/render/Shields`: the quads of a force field are one shape again before others are cut out of it, in one pass for each side. Nothing looks different | none: it is the same picture |
| 4 | `Weather.share`, which `Sparing.weather` answers: of the drops, flakes and splashes down to 30 in 100. The first ones stay, in their places, and the last 12 fade | `Weather.share = nil` |

**Load** goes up while the screen's frames are longer than 1/50 s or the game's own (`Pace.apart`) further apart than 1/27 s, by all of it in 4 s, and stays while they are neither late nor fast. It goes down once they were shorter
than 1/56 s and 1/36 s for 2 s, by all of it in 16 s. If they are late again after that, it waits twice as long the next time, up to 32 s, so that a client whose effects are what makes it late doesn't swing. A screen that never has more
than 50 frames a second counts as late. Other rough ways can go by `Load.level` too.

**Sparing** is asked in `Effect.create` (`Effect.spares`), so what is left out isn't made, aged or drawn. The screen is some ten parts wide, and five above a level of 0.6. A flash or a hit has parts half as wide, a trail a quarter. A large
explosion hides small effects in its part for the first 0.4 of its life. `Sparing.KINDS` lists what may be left out: dust, smoke, casings, sparks, drops, hits, muzzle flashes, spots of a trail and six explosions. What isn't in it is
always there, and so is everything within 20 units of the player's own unit. `tests/view/Sparing.spec.luau` holds it to that: whatever is left out has another of its kind, or an explosion, in the same part.

## How it is measured

- The scenes: `tools/play/fight.txt`, `tools/crowds/wave.txt`, `tools/bases/fight.txt` (sector 27), and `tools/play/armies.txt`, which is new: two armies of 100 each.
- `TRIAL=tools/frame/trials/sparing.txt sh tools/frame/pair.sh build/before <scene>` plays a script more in the new one of the two clients, right before what is measured. So a thing can be turned on, or off, in one of them. `noeffects.txt`
  and `undrawn.txt` say what a kind of thing costs at most, `sparing.txt` has the load at 1.
- The client of `tools/play` runs `init.client.luau`, so with `FPS=20` the load goes up by itself, in seconds. At `FPS=60` it stays 0, however long the frames take.
- In sector 27 the middle ratio says nothing. One of the game's frames that waits (`Breaks`) is counted as several, and when it waits goes by the real clock: 106 frames against 93 for the same ticks. `pair` now says how long all of them took
  together, for the same ticks, and that is the number to go by. `WARM=390` lets the sheets be made first.
- Pairs that begin together had the same ports. They don't any more: three at once are fine with 16 GB.

## What effects cost at most

None made, updated or drawn, against `main`, one run each at 911x416: the usual fight 0.89, the crowd 0.90, the armies 0.70, sector 27 0.70 (all frames together). Updated but not drawn, the armies are 0.73: it is the drawing.

## Step 1, in numbers

Interpreted, 911x416, three runs against `main` at `69e2c9f7a`, with the load at 1. Milliseconds a frame, and what 95 in 100 are within. Sector 27 is by all frames together, the others by the middle ratio.

| Scene | of `main`'s time | a frame | 95 in 100 within |
|---|---|---|---|
| two armies of 100 | 0.81, 0.81, 0.80 | 38.3 → 31.3 | 67.7 → 55.8 |
| crowd of 401 | 0.94, 0.93, 0.92 | 13.7 → 12.9 | 20.6 → 19.6 |
| sector 27 under attack | 0.94, 0.92, 0.92 | 39.4 → 38.9 | 80.7 → 73.2 |
| the usual fight | 0.95, 0.95, 0.95 | 9.8 → 9.5 | 18.5 → 18.5 |

In sector 27 the frames are about as long and there are fewer of them. By the means, the usual fight is 0.98, 0.93 and 1.00: less sure than its middle ratio.

## Step 2, in numbers

A force field comes from `Fill.poly` as a quad for every two sides, and each quad was cut out of every other: nine times the pairs of a hexagon's. The armies, which have 17 fields, at 911x416, three runs: 0.97, 0.95, 0.95 (`Shields.fill`
2.46 ms a frame → 0.85, `Shields.draw` 0.54 → 0.24). With step 1 at a load of 1 they are 0.76, 0.76 and 0.79, where step 1 alone is 0.81. A fight without fields is as it was. No fields at all would be 0.91.

## Step 4, in numbers

The usual fight in the rain, a sandstorm or snow (`tools/play/rain.txt`), 911x416, three runs, steps 1 and 4 at a load of 1 against `main`: rain 0.71, 0.71, 0.72; sand 0.85, 0.86, 0.87; snow 0.89, 0.92, 0.87. With step 1 alone, one run
each: 0.80, 0.96, 0.95. With no weather drawn at all (`trials/noweather.txt`, without step 1): rain 0.92, sand 0.87. Rain gains most from step 1, since every wet unit drips (`Fx.wet`, 211 of the 485 parts).

## Tried, and left out

- **Lights**: with none at all, sector 27 is 0.98 and the usual fight at night 0.96. The light map is made in every second picture as it is.
- **Fewer pictures on an effect's sheet.** To paint the sheets takes 1.2 s of script once in each scene, 0.1 to 0.6 of it for effects (`Bursts`) and the rest for units (`Sheets`, `Strides`, `Bodies`). A late client gives that 15 to 35 in 100 of
  its frames until it is done (`Breaks.PART`, `DEAR_PART`), so half as many ages and looks would end that sooner. It changes nothing afterwards. Not built.

- **Circles and lightning of fewer sprites** (2026-12-26). A circle (the waves of shields and mending, ripples) was one sprite from an image of 16 rings, and lightning went straight past points less than 6 pixels beside its way. The armies'
  effects went from 656 parts to 380, and their frame didn't get shorter: 0.80 with it and 0.80 without. Those pieces are cheap ones.
- **Bullets that aren't drawn at all** are 0.98 in the armies and 0.95 in sector 27, so no way of drawing them can be worth a step.
- **Force fields without "animatedshields"**, upstream's own plainer way: 1.01 in the armies.
