# Lane: thin

See [LANES.md](../LANES.md). What a client in a server's game works out by itself at all, when it is too slow for all of it. [phones.md](phones.md) is about how often such a client
draws its world, [clientunits.md](clientunits.md) and [horizon.md](horizon.md) about what every client leaves out.

The lane began on 2026-12-25, on `main` at ed497b3c.

## The aim

30 frames a second at 6 times slower than the measured laptop in the fight and in the first level, and a clock that keeps up with the server's everywhere.

## How it is measured

`tools/play/run.sh` with `SLOW=6 PACE=6 FPS=real FRAME=1 PHONE=800x360 SETTLE=200` and a scene: the fight (`MODE=towerDefense`, `tools/play/fight.txt`), the wave of 400 units
(`tools/crowds/wave.txt`), the first level (`MENU=1 MODE=campaign SECTOR=groundZero`, `tools/frame/ground.txt`), and sector 27's core and crowd (`SECTOR=serpulo-27`,
`tools/bases/client.txt` and `fight.txt`). Two things make a run mean something:

- **Play 160 ticks before the measure** (`play(160)`). Without it the pictures of legs, bodies and effects are still being made in it. The fight then has 22 frames a second and the clock 0.82, and
  with it 30 and 0.98: this lane went by the first numbers for half a day.
- **Old and new in turns, three of each.** One run differs from the next by a tenth, more where the game's frames are whole.

`FPS=6 BY=function` says what share a part has, and that hardly differs between runs. Mind these, each of which gave this lane numbers that meant nothing:

- With `FPS=6` a client isn't late by its own clock, so it takes no longer steps: its frames had 4 ticks. Count what a part costs in a **tick** of the game, and look at how long the frames were.
- Don't touch the tree that a measure runs from. A copy of its own (`git worktree add`) is safe.
- To see what a part is worth, leave it out and put it back **in one game**, each time between two measures of the whole. The crowd's fight takes 8,400 at first and 4,600 five minutes later, so what is
  measured last always looks good.
- Whatever is left out may be asked for an answer. A stand-in for `Damage.collideLaser` that gave none had `Logic.update` fail in nine frames of ten, and "saved" 86 in 100. Look for `a frame failed`.

## Setting up

- `sh tools/sprites/run.sh` failed with "Could not find ..." for another file each time: Maven Central refuses some requests, and Gradle remembers that. What works: put the `.pom`, `.module` and `.jar`
  that it names into `~/.m2/repository`, where Gradle looks first, and run it again.
- A faster way than that: Google keeps a copy of Maven Central, `https://maven-central.storage-download.googleapis.com/maven2`, which refuses nothing.

## What was done

### Longer steps (`roblox/client/Longer`, `src/view/LongFrames`)

A frame of the game has up to 16 ticks when a client is late, not 4: what the server's snapshots say anyway is worked out once for all of them. The player's own unit, belts and what else passes something on have
steps of 4 as ever. One run each, 6 times slower, crowd also 3 times:

| scene | fps | script, ms | 99 in 100 within, ms | a press shows after, ms | the clock |
|---|---|---|---|---|---|
| the fight, 6 | 30.7 to 31.3 | 18.4 to 16.4 | 60 to 39 | 89 to 154 | 0.98 to 1.01 |
| the first level, 6 | 52.3 to 57.7 | 7.5 to 7.0 | 14 to 11 | 94 to 101 | 0.96 to 0.99 |
| sector 27's core, 6 | 27.5 to 31.5 | 21.4 to 17.0 | 54 to 27 | 95 to 148 | 0.92 to 0.99 |
| the wave, 6 | 9.0 to 7.3 | 98 to 125 | 188 to 222 | 197 to 280 | 0.51 to 1.00 |
| the crowd, 3 | 12.7 to 12.0 | 64 to 66 | 133 to 135 | 157 to 214 | 0.62 to 0.97 |
| the crowd, 6 | 8.3 to 7.0 | 109 to 138 | 225 to 354 | 324 to 529 | 0.30 to 0.75 |

So it is the clock that this gives, and in the light scenes smoother frames. In the heavy ones there are no more frames than before, and a press shows later.

### A unit's snapshot is read where it lies (`EntityIO`'s `quick`)

With the wave of 400 units a client hears of 335 in each long frame. Three pairs in turns, in thousandths of a yardstick for a tick of the game: `NetClient.entitySnapshot` 1849, 1526 and 1816 to 588, 719 and 646, and
the whole frame 8527, 7394 and 8591 to 5721, 6621 and 6513. `SnapshotReads.spec` holds it to the fields' own readers for every kind of unit.

## Tried, and left out

In the crowd, in steps of 15 ticks, each left out for four rounds between two measures of the whole. The whole differs from one to the next by 6 in 100, so less than that says nothing. The frame then took, of what it took before:

| left out | the frame, the middle round | each round |
|---|---|---|
| what bullets and their splashes do to whom they hit | 0.95 | 1.02 0.91 1.00 0.89 |
| what beams do to whom they hit (`Damage.collideLine`) | 1.04 | 1.05 1.04 0.95 1.03 |
| turrets' shots | 1.02 | 1.03 0.99 1.01 1.16 |
| bullets and units that meet (`collideEntityGroup`) | 1.00 | 1.01 0.89 1.11 0.98 |
| three of four of the minimap's pictures | 1.04 | 1.03 1.15 1.05 0.98 |

| buildings in view wait as those out of view do (`FarBuildings`) | 1.00 | 0.98 1.00 1.05 |
| all of these and flak's looking about, turrets' searches | 0.83 | 0.98 0.83 0.83 |

In the wave of 400 units, while there are 400 (it is beaten after some 2,500 ticks, and what is measured after that says nothing):

- **A repair field that has nobody to repair doesn't search.** `RepairFieldAbility.update` is an eighth of the wave's frame by the profile. A list of who is hurt, made once a frame, spared the search where nobody near is,
  and left every number as upstream's does. The old way back in its place took 1.02 (1.02 1.01 0.94 1.07 1.08): 2 in 100. Mostly somebody near **is** hurt, and a nova then looks again every 20 ticks.
- **A turret that has a target doesn't look for a better one**: 1.00 and 1.23 of the frame, in the two rounds that count.
