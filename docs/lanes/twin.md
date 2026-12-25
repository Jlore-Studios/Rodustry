# Lane: twin

See [LANES.md](../LANES.md). The port held to the real Java game again, on `main` after some fifty lanes made it fast. The lanes
[blockcheck](blockcheck.md) and [unitcheck](unitcheck.md) had played thousands of made-up worlds before most of that. This lane finds faults, and makes
nothing faster.

## How to look

1. `tools/parity/fuzz.luau` as blockcheck.md says, into a folder of its own (`RODUSTRY_PARITY=build/sweeps/a`), and each world three ways: `check`,
   `check awake`, and **`check seldom`**. `tools/parity/fights.luau` does the same for units (parity/README.md, "Made-up fights").
2. **To look at a building changes what is tried.** A conveyor, pump, crafter or unloader whose update is done from a list (BeltFlow, LiquidFlow,
   WorkFlow, UnloadFlow) leaves it when it is read, for 16 ticks and more. A made-up world is read every 10 ticks, so in such a world
   hardly any was ever in a list: one of each theme, read as often as Java, comes to 4 of the 237 places of BeltFlow. `check seldom` holds the same
   worlds to one to three of Java's samples.
3. **`awake` turns off buildings' rests, and nothing else.** The one loop for all units (`Ranks`), the kept ways and the lists of units stay on. What differs
   often and seldom but not awake is a rest. What differs all three ways is something else.
4. **`check saves`**: with `RODUSTRY_SAVES=1`, `run.sh` keeps what Java writes at each `reload`, and here the game goes on from that file. The same
   world held to Java's digest without it goes on from the port's own save.
5. **Java isn't always the same as itself.** Before a difference counts, ask Java for that world alone. Two things made it differ: an earlier
   scenario in the same JVM that had thrown, and the pathfinder's sets that go by identity hash, which ParityRun now puts in order.
6. **What is reached** is counted as blockcheck.md says: a copy of `src/core` with a mark at each place where a block begins, 51,834 of them.
   2,117 of them are on lines that came after 2026-12-24 14:52, blockcheck's last commit. Fights reach what is new about units
   (77 of 85 places of `ControlPathfinder`, 101 of 113 of `Ranks`), and the themes `watched…`, where processors read and stop belts, pipes and
   factories at work, reach what `BeltFlow` does when it is read in the middle of a step. What none reaches is drawing, menus, maps
   and generators, a client's part, and limits (a frontier of the pathfinder that is full, positions that are no numbers).

## What was run

| Worlds | Seeds | Often | Seldom | Awake |
| --- | --- | --- | --- | --- |
| one of each theme | 1 | 46 of 46 | 46 of 46 | not run |
| `each` | 1 to 80 | 80 of 80 | 80 of 80 | 80 of 80 |
| `cases` | 1 to 90 | 90 of 90 | not run | 90 of 90 |
| `cases` | 91 to 135 | 45 of 45 | 45 of 45 | 45 of 45 |
| `twice` | 1 to 80 | 80 of 80 | 80 of 80 | 80 of 80 |
| two of each theme | 1001, 1002 | 92 of 92 | 92 of 92 | 92 of 92 |
| two of each theme | 1003, 1004 | 91 of 92 (fault 2) | 91 of 92 (2) | 92 of 92 |
| each theme, eight times as long | 1101 | 46 of 46 | 46 of 46 | 46 of 46 |
| fights, four of each theme | 1 to 4 | 48 of 48 | to run again | to run again |
| fights, six of each theme | 5 to 10 | 71 of 72 (fault 5) | 71 of 72 (5) | 71 of 72 (5) |
| fights, six of each theme | 11 to 16 | 71 of 72 (fault 3) | 72 of 72 | 72 of 72 |
| fights, six of each theme | 17 to 22 | 70 of 72 (faults 4, 5) | 70 of 72 | 71 of 72 (5) |
| `ruled` | 1001 to 1040 | 40 of 40 | 40 of 40 | 40 of 40 |
| fights, twelve of each theme, with the five faults fixed | 23 to 34 | 143 of 143 | 143 of 143 | 143 of 143 |
| fights, two of each theme, three times as long | 101, 102 | 24 of 24 | 24 of 24 | 24 of 24 |
| two of each theme | 2001, 2002 | 92 of 92 | 92 of 92 | 92 of 92 |
| fights `waves`, with countdowns and sector damage | 200 to 213 | 14 of 14 | 14 of 14 | 14 of 14 |
| fights `worlds` | 101 to 140 | 40 of 40 | 40 of 40 | 40 of 40 |
| fights, three of each theme | 3001 to 3003 | 36 of 36 | 36 of 36 | 36 of 36 |
| programs | 1 to 150, 1001 to 1150, 2001 to 2300 | 598 of 599 (a last place) | 299 of 299 | 299 of 299 |
| worlds of 1001 and 1002, saved and loaded in the middle | | 50 of 50 | | |
| the same from Java's saves | | 50 of 50 | | |
| fights, saved and loaded in the middle | | 51 of 51 | | |
| the same from Java's saves | | 51 of 51 | | |
| all committed scenarios | 315 | 315 | 315 | 315 |

The numbers are from the run that found the fault. With all of them fixed, each world that differed agrees.

The one program that differs unpacked a color from the bits of an arctangent, whose last bit `LogicOp.luau` says may differ. The maker leaves that out now.
Until 3001 the fights' world processors had no code: without `allowEditWorldProcessors` both games refuse it. What was run before says nothing about them.

## Found

The first five are fixed in pull request #681, the sixth in the one of `lane/twin-03-fog`.

| | What | What a player would have seen | Scenario |
| --- | --- | --- | --- |
| 1 | The loop of all units had what crawls (`latum`, `renale`) drown by the tile under its middle | A crawler over deep water with its middle on a rock never drowned | `drowning-crawlers` |
| 2 | A resting turret with a nearly empty tank had the efficiency of an earlier tick's length | An AI that leads an army took such a turret for weaker or stronger than it is | `turret-dry-tank` |
| 3 | The aim of a turret that rests stood still until somebody settled it, and missiles in the air follow it | A scathe's missile flew behind a target that walked | `scathe-moving-target` |
| 4 | Upstream's loop goes back a place for each building that another's update removes; those that rest missed the update that gives them | After a shot that destroyed several buildings, drills and turrets were a tick behind | `shot-steps-back` |
| 5 | The pathfinders' clock left out the update under way. Not from a lane that made it fast: it was always so | Where ticks differ in length, who followed a unit asked for its new way an update early or late | `way-clock` |
| 6 | A turret that rested right after a shot that used up a kind of its ammunition told the fog of its new range only when it looked for a target again | In fog, what such a turret lets its team see grew or shrank up to a third of a second late | `fog-new-range` |

Pull request #668 (lane agree) fixed another that two of these worlds showed as well: what a titan does with the last drops of its hydrogen.

## Looked at and found right

- A scenario that asks a block for `senses` plays another game when it is read less often, in Java as well: that makes what a player may control of
  the block, which takes the next entity's id. So `seldom` leaves those as they are.
- `ControlPathfinder.unitRequests` goes by a number that each unit gets when it is first asked for. The order matters only when two ways
  end in the same update, and no world showed it.
