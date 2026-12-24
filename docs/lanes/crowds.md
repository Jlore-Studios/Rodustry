# Lane: crowds

See [LANES.md](../LANES.md). What happens when it gets really large: 300, 500 and 800 units, 200 turrets, 16 players, on a server and on a client. Which parts of a tick and of
a frame grow with the number, which faster, which not at all, and what a player sees of a fight of 400.

## The tool

`bench/crowd.luau` is one fight of any size, the same each time, and `tools/crowds` plays it at one size after another and says how each part grows:

```sh
. tools/env.sh
lune run tools/crowds                                  # a server's ticks, 100, 300, 500 and 800 units. A minute
lune run tools/crowds --teams 16                       # Hex PvP's kind: a camp for each team
lune run tools/crowds --by function                    # the same by function, all interpreted
lune run tools/crowds client                           # a client's frames, the whole demo place's. Two minutes
lune run tools/crowds client --room 10 --zoom 2        # hundreds on one screen
UNITS=500 lune run bench/pair build/before crowd       # two versions of the code, tick by tick, with the hash of the world
UNITS=400 ROOM=10 CROWD_ZOOM=2 MODE=crowd WINDOW=911x416 sh tools/play/run.sh tools/crowds/client.txt build/crowd.png   # its picture
```

- `UNITS`, `TURRETS` (a quarter of the units), `PLAYERS` (one for fifty, 16 at most), `TEAMS` (2), `ROOM` (70 tiles of ground for a unit), `WARM` (120 ticks before it is timed) say what fight. The tool's options have
  the same names. `--field 300` keeps the ground of 300 units at every size.
- With two teams it is a late wave: a third of the units and all turrets hold a line, and two thirds come at them. With more it is a round of PvP. Nobody dies, so that the number stays, and
  all shoot, burn, push and aim.
- Growth is an exponent: 1.0 is in step with the units, 0 not at all, 2 their square.
- The client looks where most units are. How many it has in view is in the table, and is what its cost goes by.
- The first frames of a client's scene decode pages of sprites, which `tools/play` does and Roblox doesn't: the middle frame and the counts of commands are to be trusted more than the mean and the longest.
- The scene isn't in `bench/scenarios`, since each of those has a baseline and this one has no one size.
- Run nothing else meanwhile. One run on this container is good to 10 in 100, and 300 units once took 30 ms where they mostly take 23 to 25.

## What grows how

On 2026-12-24, `train/1224-n` at `a8d6a4446`, in Lune, in a container on which `bench hex` takes 14.2 ms (9.9 on the one of the targets).

**A server's tick**, ms, compiled as Roblox does it for a server. A late wave (2 teams), and PvP (16 teams):

| part | 100 | 300 | 500 | 800 | growth | 16 teams, 800 | growth |
|---|---|---|---|---|---|---|---|
| a tick | 7.29 | 25.18 | 45.72 | 77.75 | 1.14 | 58.59 | 0.87 |
| the longest, once they have met | 15.16 | 42.17 | 73.34 | 133.87 | 1.05 | 90.16 | 0.90 |
| units | 4.19 | 14.72 | 27.01 | 48.56 | 1.18 | 37.22 | 0.89 |
| of it `AIController.updateTargeting` | 0.61 | 2.48 | 4.75 | 9.00 | 1.30 | 5.07 | 0.94 |
| of it `CommandAI.updateUnit` | 0.87 | 3.27 | 6.18 | 11.46 | 1.24 | 20.98 | 0.92 |
| of it weapons | 0.39 | 1.28 | 2.32 | 3.73 | 1.09 | 2.26 | 0.78 |
| of it `EntityCollisions.move` | 0.29 | 1.10 | 2.02 | 3.89 | 1.25 | 2.46 | 0.92 |
| units that push each other (`AsyncCore.begin`) | 0.55 | 2.44 | 4.88 | 9.52 | 1.37 | 3.76 | 1.08 |
| bullets fly | 0.44 | 1.76 | 3.14 | 4.00 | 1.06 | 3.30 | 0.86 |
| bullets hit | 0.41 | 1.42 | 2.85 | 3.93 | 1.09 | 3.97 | 0.82 |
| what the players are sent | 0.21 | 0.81 | 1.57 | 2.75 | 1.25 | 2.07 | 0.95 |
| teams counted, their trees | 0.30 | 0.94 | 1.68 | 3.03 | 1.11 | 2.26 | 0.87 |
| buildings | 0.53 | 1.33 | 1.68 | 1.92 | 0.62 | 2.43 | 0.72 |
| power | 0.03 | 0.07 | 0.08 | 0.10 | 0.60 | 0.19 | 0.66 |

- **Nothing on a server grows with the square.** What is over 1.1 is what meets: a unit has more neighbours at a longer front, so it aims at, pushes and is pushed by more. That is upstream's rule and in the
  world's hash. 800 units on the ground of 300 take 62.4 ms, where 300 take 24.1: growth 0.97.
- By function only `NetServer.sync` is clearly over (1.78): each player is sent each unit, and there are more players. It is 0.8 ms of 133 interpreted at 800, so nobody has to mend it yet. The lane network has it.
- **So on a server it is what each unit costs, not how it grows**: some 0.07 to 0.1 ms a unit and tick. Units are 62 in 100 of a tick, pushing 12, bullets 10. This container keeps 60 ticks a
  second up to some 200 units that all fight. The lanes unitcost, targets, collide and bullets2 have those files, and this scene shows what they gain in a crowd.
- A server that is late takes up to 4 ticks in one update, and slows the game after that. It doesn't fall over.

**A client's frame**, ms, interpreted, 911 by 416. As the crowd is usually spread, and then with ten tiles a unit and a step further out:

| part | 100 | 300 | 500 | 800 | growth | packed: 100 | 300 | 500 | 800 | growth |
|---|---|---|---|---|---|---|---|---|---|---|
| units in view | 28 | 73 | 38 | 49 | | 56 | 126 | 152 | 217 | |
| the middle frame | 24.4 | 37.8 | 40.5 | 40.6 | 0.24 | 35.8 | 37.3 | 48.1 | 60.1 | 0.25 |
| the game (`Logic.update`) | 4.3 | 11.5 | 17.2 | 18.5 | 0.71 | 4.3 | 14.3 | 24.7 | 39.2 | 1.07 |
| what moves is drawn (`EntityGroup.draw`) | 5.4 | 8.3 | 9.0 | 6.8 | 0.11 | 8.7 | 21.7 | 30.8 | 35.9 | 0.68 |
| shown (`WorldView.show`) | 4.6 | 7.9 | 5.3 | 4.5 | 0 | 7.9 | 21.8 | 28.8 | 42.2 | 0.81 |
| the interface | 0.6 | 0.9 | 1.4 | 1.6 | 0.49 | 0.9 | 1.3 | 1.5 | 3.4 | 0.65 |
| commands of the world | 1191 | 1640 | 1737 | 1512 | 0.11 | 2111 | 3928 | 5287 | 5526 | 0.46 |
| parts moved | 1067 | 1817 | 1232 | 1162 | 0.04 | 2016 | 4098 | 5224 | 5549 | 0.49 |

- **A client's picture costs by what is in view**, not by how many there are. Its game grows with them, by 0.7 where most are out of view (`FarUnits`, `Shots`), and nothing faster than the crowd.
- `Pace` cuts the game's work into slices, so many units make the picture's updates rarer before they make its frames longer.

## 400 units on one screen

At 400 units, 241 in view, one picture has 11,774 commands: effects 6,542, units some 3,250 (13 a unit), bullets 633, others 668. There are 1,474 effects in view, but only some 600 that differ in kind and place
(a square of 12 world units): 221 burning in 67 places, 190 trails of artillery in 110, 169 melting in 41.

- **What is left out today** is only small dust, smoke and casings, while frames are late (`Detail`): one of two, then three of four. No unit, bullet, hit or bar is ever left out.
- **A player doesn't see what happens.** The effects cover the units. One can tell that there is a fight, not who stands where.

## Throngs: few effects of a kind at one place

`src/view/Throngs`. An effect isn't made while others of its kind are at its place, a square of 12 world units. How many may be there goes by how many effects there are at once: all up to 250 (a usual fight has 150 to
330), three up to 450, two up to 700, then one. Only for the small ones that come by the dozen (`KINDS`): what units' states give off, dust, casings, shots, trails, hits and small blasts. Whatever tells of something
that happens once is always made. It asks through `Effect.spares`, after `Detail`, on a client only.

400 units, ten tiles a unit, 143 in view (`tools/crowds client --units 400 --room 10 --zoom 2 --ticks 40`), in turns, three runs each, on `main` at `af532cda0`:

| | before | after | |
|---|---|---|---|
| commands of the world, a frame | 5053 | 3767 | 25 in 100 fewer |
| parts moved, a frame | 4598 | 3854 | 16 fewer |
| the mean, ms | 80.1 76.6 77.8 | 60.8 65.6 67.2 | 17 less |
| the middle frame, ms | 34.9 33.8 34.5 | 29.4 31.2 33.5 | 9 less |
| 95 in 100 within, ms | 93.5 83.2 87.6 | 69.3 70.9 80.0 | 17 less |
| the longest, ms | 126.9 90.7 90.4 | 82.6 85.6 101.8 | too scattered to tell |

`fight.txt` (121 units) takes as long as before: 0.99 by the middle one of the ratios, and Roblox is told as much. In Studio (#555) every sprite less counts: with half of them a fight has 46.7 frames a second instead of 40.9.

**With the lane sparks**, whose `Bursts` make an effect one sprite (`lane/sparks-01-measure` at `2be1055c2`, joined for a trial), the same scene has 2971 commands without `Throngs` and 2517 with it, 15 in 100 fewer, and a
mean of 73.9 76.4 95.0 ms without and 66.4 71.9 68.5 with it: about 10 in 100 less by the middle runs. So the two add up, but `Throngs` gains less then.

- **What a player could notice**: in the thick of hundreds there are fewer flames, casings and flashes, and the units under them can be seen. A unit that burns among others that burn may have no flame of its own. Two
  teams' hits of one kind at one place show the color of the first.
- What is kept is only until when a place is taken, as numbers. An entry of an earlier world, whose time was later, counts as free.

## Tried and left out

- **Simpler units in a crowd.** Without soft shadows and the outlines of weapons together, the 400 units' picture has 3455 commands instead of 3767, 8 in 100, and the frame is as long as far as one run can tell (a middle one of 39.7
  ms against 38 to 40). The outlines are what tells one unit from the next in a crowd. What a unit draws is kept by `Pictures` already.
- **A server's tick**: nothing that grows faster than the crowd is large enough to mend, and what each unit costs has its own lanes.

## Next

Nothing that this lane has found is left to do before someone looks at 400 units in Studio. The numbers to change then are `STEPS` and `SIDE` in `Throngs`.
