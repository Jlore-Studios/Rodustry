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

### A frame holds all the time that went by (`roblox/client/Longer`, `src/view/LongFrames`)

Upstream gives a client's frame four ticks at most. A late phone's frames come further apart, and the rest of the time is lost: that is why its clock fell to a half. A frame costs hardly more if more time went by in it, so
a late client's holds up to 16 ticks in a server's game. The player's own unit, belts and what else passes something on are worked out in parts of 4 as ever.

The first try also had the game's frames come further apart (up to 0.13 s), so that each has more of Roblox's to be done in. One run each, in turns, with what was kept as the last of the three:

| scene | fps | a press shows after, ms | the clock |
|---|---|---|---|
| the fight, 6 times slower | 27.7, 30.7, 28.3 | 105, 156, 114 | 0.84, 0.99, 1.00 |
| the crowd, 3 | 12.7, 9.3, 12.3 | 158, 235, 203 | 0.62, 0.97, 1.00 |
| the wave, 6 | 8.3, 8.5, 8.8 | 215, 241, 221 | 0.46, 1.00, 1.00 |
| sector 27's core, 6 | 30.5, 31.0, 24.5 | 119, 150, 117 | 0.76, 0.99, 1.03 |

It is the time in a frame that gives the clock. Frames further apart gave nothing more to it, and took 40 to 80 ms from the player's hands, so that went out again.

With both of this section and the next, medians of three runs in turns, before and after. Work is the script's seconds for each second of the game's time: where a phone has no time to spare, it can't have more pictures, but it
does more of the game in the same time.

| scene | fps | script, ms | a press shows after, ms | the clock | work |
|---|---|---|---|---|---|
| the fight, 6 times slower | 27.8 to 26.5 | 20.5 to 22.4 | 95 to 101 | 0.89 to 1.00 | 0.68 to 0.59 |
| the first level, 6 | 42.5 to 46.0 | 9.9 to 9.3 | 87 to 91 | 0.97 to 1.00 | 0.43 to 0.43 |
| sector 27's core, 6 | 25.5 to 24.5 | 23.6 to 25.9 | 90 to 100 | 0.92 to 1.01 | 0.67 to 0.63 |
| the crowd, 3 | 13.0 to 12.7 | 63.6 to 68.2 | 156 to 188 | 0.62 to 0.94 | 1.33 to 0.92 |
| the wave, 6 | 8.0 to 8.5 | 109 to 103 | 205 to 203 | 0.48 to 0.95 | 1.82 to 0.92 |

It begins when the game's frames are more than 45 ms apart on average, and ends under 35 ms.

### A unit's snapshot is read where it lies (`EntityIO`'s `quick`)

With the wave of 400 units a client hears of 335 in each long frame. Three pairs in turns, in thousandths of a yardstick for a tick of the game: `NetClient.entitySnapshot` 1849, 1526 and 1816 to 588, 719 and 646, and
the whole frame 8527, 7394 and 8591 to 5721, 6621 and 6513. `SnapshotReads.spec` holds it to the fields' own readers for every kind of unit.

### A late client's turrets look less often for a better target (`src/view/Turrets`)

A turret looks through all enemies in its range every 20 ticks, though it has a good target. In the wave of 400 all of them have one, and at a late client's pace that search is 60 in 100 of `updateBuildings`. While the client
is late one with a target looks once in 60 ticks (`Turrets.LOOK`): `newTargetInterval`, which is upstream's own word for it, is raised for the blocks that are seen, and set back after. One without a target looks as ever.

On and off in one game, in frames of some 8 ticks, 12 rounds in three runs: the whole frame took 0.89 (0.92 0.79 0.85 0.86, 1.01 0.95 0.98 0.88, 0.89 0.85 0.89 0.89). In the first two runs `updateBuildings` took 0.66 of what it
did, which is 4.5 in 100 of the script, and there were 2.7 searches in a frame, not 5.9. In sector 27's crowd it gains nothing (1.02, 1.09, 1.02): the search is 0.4 of 17 there. With 60 frames a second the frame
would take 0.97, so a fast client doesn't do it. It begins and ends with the longer frames, at 45 and 35 ms.

`Turrets.seldom` switches it for a measure in one running game: true, false, or nil for as the client is late.

## Tried, and left out

In the crowd, in steps of 15 ticks, each left out for four rounds between two measures of the whole. The whole differs from one to the next by 6 in 100, so less than that says nothing. The frame then took, of what it took before:

| left out | the frame, the middle round | each round |
|---|---|---|
| what bullets and their splashes do to whom they hit | 0.95 | 1.02 0.91 1.00 0.89 |
| what beams do to whom they hit (`Damage.collideLine`) | 1.04 | 1.05 1.04 0.95 1.03 |
| bullets and units that meet (`collideEntityGroup`) | 1.00 | 1.01 0.89 1.11 0.98 |
| three of four of the minimap's pictures | 1.04 | 1.03 1.15 1.05 0.98 |

| buildings in view wait as those out of view do (`FarBuildings`) | 1.00 | 0.98 1.00 1.05 |
| all of these and flak's looking about, turrets' searches | 0.83 | 0.98 0.83 0.83 |

In the wave of 400 units, while there are 400 (it is beaten after some 2,500 ticks, and what is measured after that says nothing):

- **A repair field that has nobody to repair doesn't search.** `RepairFieldAbility.update` is an eighth of the wave's frame by the profile. A list of who is hurt, made once a frame, spared the search where nobody near is,
  and left every number as upstream's does. The old way back in its place took 1.02 (1.02 1.01 0.94 1.07 1.08): 2 in 100. Mostly somebody near **is** hurt, and a nova then looks again every 20 ticks.

Two rows that stood here, on turrets' shots and on a turret that keeps its target, were void: a turret's class has its own copy of what it inherits, so a method that was replaced in `TurretBuild` was never called. The second
turned out to be worth it (above). Turrets' shots haven't been measured.
