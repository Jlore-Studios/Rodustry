# Lane: twin

See [LANES.md](../LANES.md). The port held to the real Java game again, on `main` after some fifty lanes made it fast. The lanes
[blockcheck](blockcheck.md) and [unitcheck](unitcheck.md) had played thousands of made-up worlds before most of that. This lane finds faults, and makes
nothing faster.

## How to look

1. `tools/parity/fuzz.luau` as blockcheck.md says, into a folder of its own (`RODUSTRY_PARITY=build/sweeps/a`), and each world three ways: `check`,
   `check awake`, and **`check seldom`**.
2. **To look at a building changes what is tried.** A conveyor, pump, crafter or unloader whose update is done from a list (BeltFlow, LiquidFlow,
   WorkFlow, UnloadFlow) leaves it when it is read, for 16 ticks and more. A made-up world is read every 10 ticks, so in such a world
   hardly any was ever in a list: one of each theme, read as often as Java, comes to 4 of the 237 places of BeltFlow. `check seldom` holds the same
   worlds to one to three of Java's samples.
3. **What is reached** is counted as blockcheck.md says: a copy of `src/core` with a mark at each place where a block begins, 51,834 of them.
   2,117 of them are on lines that came after 2026-12-24 14:52, blockcheck's last commit.

## What was run

| Worlds | Seeds | Ways | Differ |
| --- | --- | --- | --- |
| one of each theme | 1 | often, awake, seldom | 0 |
| `each` | 1 to 80 | often, awake, seldom | 0 |
| `cases` | 1 to 45 | often, awake | 0 |

## Found

Nothing yet.

## Looked at and found right

- A scenario that asks a block for `senses` plays another game when it is read less often, in Java as well: that makes what a player may control of
  the block, which takes the next entity's id. So `seldom` leaves those as they are.
