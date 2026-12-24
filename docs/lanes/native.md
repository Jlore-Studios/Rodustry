# Lane: native

See [LANES.md](../LANES.md). Which modules a Roblox server runs as native code (`--!native`), and what keeps them slow even so. How to measure it is in
`bench/README.md`, "Which modules say `--!native`" and "Whether it really runs natively".

## What Roblox says (read on 2026-12-24)

- Native code runs on servers, and on clients with Android. `--!native` is for a module, `@native` for one function.
- Limits: 64K instructions in a block, 32K blocks in a function, 1 million instructions in a module, and a limit for the whole that it doesn't publish.
  Over it, what is left is interpreted. `debug.dumpcodesize()` in the command bar, in Server view, says how much is in use and what the limit is.
- An argument that isn't of its annotation's type, `getfenv` and `setfenv` (this port has none) make a function fall back to the interpreter.

## What was found

By `bench/native-falls`, a tick as a Roblox server compiles it, in 100 of its time:

| | `tower40` (of `tdserver`) | `hex15` (of `hexserver`) | `hex` | `fight` | `serpulo` |
|---|---|---|---|---|---|
| native code | 59 | 68 | 66 | 64 | 68 |
| the interpreter | 20 | 14 | 12 | 17 | 12 |
| fields and methods found the long way | 13 | 11 | 13 | 11 | 12 |
| the rest of the VM: calls, garbage | 7 | 6 | 8 | 7 | 8 |

- **Native code as it is takes a tick to 0.64 (`tower40`) and 0.69 (`hex15`)** of what it takes interpreted. Native code everywhere: 0.94 in `tower40`, 1.0 in
  `hex15`, `hex`, `fight` and `serpulo`, all within what the measure is off by.
- **No function is over a limit, and nothing falls back**: 0 to 8 of some million blocks a tick leave for the interpreter. So types on
  arguments, varargs and the like aren't what keeps the port slow. Its time goes to tables' fields and to calls.
- **Loops over numbers gain half or more, what calls and reads fields gains little or nothing.** Of 28 modules that were given the directive in one go, 22 took as long as before,
  and `PowerGenerator`, `EntityIO` and `DirectionalItemBuffer` won 0.3 to 0.5 in 100 of a tick.

## Done

1. `lane/native-01-directives`: `--!native` on `LegsComp`, `InverseKinematics`, `Duct`, `DuctRest`, `TankComp`, `AvoidanceProcess` and `Point2`, 0.4 MB, and the tool.
   What they take for each 100 of all the others, before and after:

   | | before | after |
   |---|---|---|
   | `LegsComp`, `tower40` | 4.8 | 2.2 |
   | `InverseKinematics`, `tower40` | 2.9 | 0.4 |
   | `Duct`, `ducts` | 44 | 22 |
   | `DuctRest`, `ducts` | 4.0 | 1.7 |
   | `TankComp`, 84 tanks | 5.3 | 4.0 |
   | `AvoidanceProcess`, 84 tanks | 1.5 | 0.6 |
   | `Point2`, Serpulo 27 with `tools/bases/stir` | 1.8 | 0.5 |

   - A tick of `tower40` takes 0.95 of the time by these, and 0.92 to 0.99 in six runs of `pair`. `hex` and `hex15` have none of it and take as long as before.
   - A tick of `ducts` takes 0.84 by these, and 0.79 and 0.90 by `compare`. **`pair` can't tell there**: six runs gave 0.82 to 1.07. In processes of their own
     the new code was faster in each of four turns.
   - `InverseKinematics.solveAt` left native code at each call, since two locals had no type (`bench/README.md`). With it, it went from 1.7 to 0.4.

## Tried or looked at, and left out

- **25 more directives** (`ItemTurret`, `BuilderComp`, `EntityIO`, `PowerGenerator`, `Junction`, `Conduit`, `Router` and others, 1.1 MB): together 0.0 in 100 in `hex` and `hex15`.
- `ItemBridge`, `IntSeq`, `SolidPump` and `LiquidJunction`: 1 in 100 at most, of a base that is stirred far more than a player can, for 0.4 MB.
- `UnitType`, `api/World`, `Block`, `NetServer`, `Logic`, `TypeIO`: hot because so much goes through them, at 0.3 to 0.9 MB each for under 1 in 100.
- **Taking directives away**: all 13.3 MB take a second to compile, so nothing is won unless Roblox's limit is reached.
- **Classes that hold all that they inherit**, fields too, and are asked no further up, for units, bullets and all else as `settleClasses` does for
  blocks: 0.97 to 1.02 in eight runs, 0.99 on average.
- **Fallbacks**: 31,000 a tick in `tower40` and 92,000 in `hex`, of some 30 ns. The largest line has 0.5 in 100 of a tick (`QuadTree.walk` asks each thing for its `hitbox`, which is its class's).
- **A late join** (`hex`, a client with deltas, 92 ms on this container): `SaveVersion.writeMap` has 31 in 100, and 10 of them go to `overlayField`, which most tiles don't have
  themselves. `rawget` can't take its place: a tile under a building has it from a class that it shares (`Tile`'s `ground`). Keeping the ground's bytes on `world.tiles` until a floor changes
  would save some 15 in 100 of a join, by an estimate. It is for `arrive` or `hexserver`.
- `EntityCollisions.collide` leaves native code at each call, as `solveAt` did (`xInvEntry` and those beside it have no type). It is called 1 to 8 times a tick, and `collide` has the file.

## Next

Nothing that is worth it. Open is only what Studio can tell: how much of Roblox's limit is in use (`debug.dumpcodesize()`).
If it is reached, take the directive from the largest of those that only call and read, by `bench/native-falls`.
