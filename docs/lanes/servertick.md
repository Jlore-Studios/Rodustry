# Lane: servertick

See [LANES.md](../LANES.md). What a full server's step costs in plain Lune, everything interpreted, since Roblox runs none of it natively now. 8 ms is the budget. Turrets that rest
while they aim are from [tdserver.md](tdserver.md), buildings that rest from [bases.md](bases.md).

## What was done

### A turret that aims at a building rests, and so does one that charges or is in the midst of a salvo (`lane/servertick-01-step`)

Of 187 updates of turrets in a step of `hex`, 106 were of turrets that aimed at an enemy's building. `AimRest.luau` had only those rest that aim at a unit. Another 26 were
of lancers that charge and of salvos between two shots. Hardly any of them is left.

- A building stands still, so there is no way of it to note: a turret turns to one angle and then stays. `Marks.luau` notes only how large it was as the first turret followed
  it, for a building that is torn down is no longer asked.
- A wall is never `added`. Whether a building is still there goes by its tile (`tile.build == target`), and `Building.remove` tells the turrets before it asks for `added`.
- `BuildingComp.changeTeam` tells them too.
- A shot that waits in `Time.run` reads how its turret is turned, so it wakes it first (`Turret.shoot`). That is what tdserver.md feared would be forgotten in one place or another: there is one.

`bench/pair` against `main` at bd0e86ca, 150 ticks, in turns within one process, three runs of each, nothing else running. Every pair ended with the same hash on both sides.

| | before, ms | now | of the time, by the middle ratio | by the means | 99 in 100 ticks within, before | now |
|---|---|---|---|---|---|---|
| `hex` | 18.3, 16.7, 19.1 | 16.6, 15.0, 16.9 | 0.883, 0.879, 0.864 | 0.904, 0.899, 0.881 | 35.1, 30.5, 36.8 | 39.4, 34.1, 38.6 |
| `hex`, each turret in its own phase | 21.7, 20.4, 20.5 | 19.3, 18.1, 18.4 | 0.897, 0.888, 0.902 | 0.889, 0.887, 0.895 | 32.2, 30.5, 29.9 | 30.7, 30.0, 29.7 |
| `tower60` | 4.9, 5.5, 5.6 | 4.9, 5.4, 5.5 | 0.985, 0.973, 0.971 | 0.990, 0.982, 0.976 | 7.3, 7.8, 8.3 | 7.6, 8.4, 8.1 |
| `tower40` | 4.8, 5.7, 5.0 | 4.7, 5.7, 4.9 | 0.973, 0.985, 0.978 | 0.975, 0.990, 0.977 | 8.1, 10.2, 7.9 | 8.2, 8.8, 7.9 |
| `hex15` | 8.3, 9.0, 8.5 | 8.1, 9.0, 8.4 | 0.984, 0.992, 0.993 | 0.986, 0.995, 0.996 | 20.9, 21.4, 21.4 | 21.1, 22.3, 21.9 |
| `fight` | 9.1, 9.6, 9.5 | 8.8, 9.6, 9.5 | 0.969, 0.998, 0.997 | 0.966, 1.003, 0.996 | 13.5, 14.8, 14.7 | 13.7, 15.2, 15.0 |

- **`hex` gains 10 in 100, Tower Defense about 2, `hex15` and `fight` nothing that can be told from chance.** `hex` is a war in which all bases shoot at each other.
- **The long ticks of `hex` got longer, by 2 to 4 ms.** The bench places all turrets at once, so all look for a target in the same tick, every 20th, and now make up for their rest in it too. The second row has
  each in a phase of its own, as when players build them, and there the long ticks are no longer than before. A server that has just loaded a world has them in one phase.
- This container's milliseconds aren't those of the machine on which a full Hex PvP took 9.9 and Tower Defense 11.7 to 12.3. The ratios are what counts.

Taken out one at a time, each of these fails `AimRest.spec`: `Marks.lost` in `remove` and in `changeTeam`, the size, the wake before a shot that waits, the charge, that a turret doesn't turn while it charges, and
two parts of how its turning is made up for.

## Where the time goes

By the sampler (`sh bench/native-falls.sh hex 160 spent`), after the above, ms a step in this container:

| | `hex`, 16.4 | `tower40`, 5.2 |
|---|---|---|
| units | 6.6 | 1.6 |
| of which what an AI orders: weapons 1.6, whom to shoot at 0.9, moves 0.45, ways of their own 0.44 | 4.2 | |
| buildings | 4.3 | 1.4 |
| bullets, and what they hit | 2.2 | 0.3 |
| the teams' statistics | 0.7 | 0.4 |
| who pushes whom | 0.6 | 0.6 |
| power | 0.4 | 0.2 |
| players and clients | 0.3 | 0.15 |

`hex15`, a round that was really played, takes 8.3 there: `Ranks.update` 2.8, of which `CommandAI` 1.7 (its searches for ways 0.46), the buildings 3.2, of which belts 0.8 and the walk over
those that rest 0.41 ([walk.md](walk.md) has tried three ways round that), clients 0.33, statistics 0.34, pushing 0.32. Few of its turrets aim at buildings, so it hardly gained.

In Tower Defense at wave 100, made the same way as `tower60`, a step is 6.7: units 1.8, buildings 1.8, pushing 0.63, bullets 0.47, statistics 0.42. The largest function by itself has 6 in 100.

**Not found again: the 11.7 to 12.3 ms of Tower Defense late in a round** that this lane was given. `tower60` takes 4.9 to 5.6 in this container and wave 100 takes 7.8, in the same way of
running in which `hex` takes 17 to 19. So either that was another scene or an older `main`. Whoever has it should say which, for what is behind it may not be in any scene here.

What is left is work that has to be done, spread thin: nothing that was found is worth 5 in 100 of any of these.

## Tried and left out

- **A circle kept for each unit in which no enemy's building is**, so that it needn't look for one again while it is within. `hex` took 1.000 and 0.995 of the time, and 1.036 with the bombers' look in it too: to find
  the circle costs what it saves.

- **`updateTeamStats` passes over teams that never had anything.** It goes over all 256 in each step. With a flag on each team that is set while there is nothing to clear, the function alone took 0.12 to 0.16 ms
  for 0.20 in `tower60`, 0.08 to 0.09 for 0.12 in `hex15`, and 0.20 to 0.23 for 0.27 in `hex`. `bench/pair`, two runs each: `tower60` 0.998 and 0.974, `tower40` 0.976 and 0.990, `hex15` 0.977 and 1.005,
  `hex` 0.982 and 0.963, same hashes. That is 1 or 2 in 100 for a flag that five places have to keep right, so not on the night of a launch. It is the first thing to take up after it.

## Looked at, and too small for a launch

In 100 of a step, at best:

- Turrets that cool down after their target is gone: 0.5 of `hex`, 0.8 of `tower40`.
- `findClosestEdge` for units that attack a building: 1 of `hex15`.
- Unit factories that can't put out their unit: 2 of `hex15`.
- What `Ranks` asks of each unit in each pass: 0.4 to 0.7.
- Lancers without power that keep a target: 2 updates a step in `tower40`.
