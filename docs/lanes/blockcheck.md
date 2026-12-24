# The lane blockcheck: does every block do what Java's does

The lane looks for blocks that differ from Mindustry's, proves it by running Java, and fixes ours. Slices are branches
`lane/blockcheck-NN-name`. This file says how to look, what has been looked at and found right, and what is left.

## How to look

1. **Made-up worlds** (`tools/parity/fuzz.luau`, [parity/README.md](../../parity/README.md), "Made-up worlds"). A theme is a
   list of blocks to pack side by side; `mix` takes all of them. Every field of every building is compared. Hold them to Java
   both with resting buildings and without (`check` and `check awake`): a difference in one only is the resting's.
2. **What they never reach.** Copy `src` and `tools` to another folder, put a line after every `then`, `else`, `do` and
   `function` that notes that it ran, and run `parity check` there. What is left over says which blocks, configurations and
   rules a theme or an action is missing. The committed scenarios reached 4195 of 8722 such places when this began, and the
   made-up worlds that are kept take it near 5000 of 8837, a batch of two of each theme near 5150. The rest is drawing,
   dialogs, statistics, code for mods, and what "Not reached" below lists.
3. **What one game leaves to the next**: `RODUSTRY_REVERSE=1 lune run tools/parity check`, and with the made-up worlds.
   `sh tools/parity/steady.sh` asks Java the same, and with other identity hashes: a digest that differs there goes by one.
4. **Longer, and what is saved.** `fuzz <theme> <seed> <count> 8` makes worlds that last eight times as long. Each world
   also compares what every building and every unit writes to a save, byte for byte but for the floats: that holds what
   the probes can't show, such as a turret's ammo, a payload's insides or a unit's plans.
5. **A difference** is made small by taking blocks and actions out for as long as it differs. Look at `rand` and `lastId`
   first: a number too many or an entity too many comes long before what it changes.

## Faults found and fixed

| Fault | Where | Held by |
| --- | --- | --- |
| A gate went on giving items to a neighbor that had gone over to another team, or waited for it | `OverflowGate.sidesOf`, `BuildingComp.changeTeam` | `teams-neighbors-change` |
| A block with power that a unit carries made an entity Java doesn't make, so every later id was off by one, and what goes by ids (how missiles weave) with it | `PowerGraph.new` | `payload-carried-power`, `PowerGraph.spec` |
| The sum of a module's items went past an `int`. A core that its team's rule `fillItems` fills has a sum below zero in Java | `ItemModule` | `core-filled`, `ItemModule.spec` |
| A game depended on the one before it in the same server: what regen projectors had yet to mend healed what stood at the same place in the new game, and a blast hit buildings in another order once a large one had been. Java does that too, but `Host.reset` promises the same game for the same seed | `Host.reset`, `Damage.damages` | `Parity.spec`, "a game starts afresh" |
| What an assembler holds was saved in an order that came from what the server had run before, so the same game could have another `World:hash()` on another server. Java's order is as arbitrary | `PayloadSeq.write` | `PayloadSeq.spec`, `rare-assemblers` |

## Looked at and found right

Each of these ran in made-up worlds, more than a thousand by now and 160 of them eight times as long, resting and awake, and agrees
with Java in every field and in what is saved:

- Every block that a player, a sandbox or an editor can place, next to every kind it passes something to: items, stacks,
  liquids, power, beams, heat and payloads, Serpulo's and Erekir's.
- Each switched off by a processor or by `control`, hurt, slowed and sped up, turned, set again (to nothing too), replaced by
  another of its group, taken away and rebuilt, gone over to another team, saved and loaded.
- Builders that build, upgrade and take down among them, halfway and with a core that has too little.
- What someone who plays does to them: takes and gives items, picks blocks up and sets them down, enters a payload block, turns,
  sets, commands factories, takes over turrets.
- Processors that aim turrets, set, color and switch blocks, read all there is to sense, and world processors that set
  properties, blocks, floors and teams.
- Launch pads and landing pads in a sector, cores in one, the accelerator until it is full, and what other sectors send.
- Whole plans of blocks that a builder places, every kind that can be built, over ores, vents and water, with bans, limits and
  costs; blocks that a player's unit carries from place to place as they work; build towers.
- The rules of a map: its environment (space, under water, neither), its weather, an area that ends before the map does,
  editor and PvP, factories that wait.
- `rare-*`: assemblers with a module on two sides, whose drones are shot, whose module goes and comes back, whose unit is
  banned; factories that are told where to send and what to have their units do; deconstructors that are full or spill;
  payload routers that sort and that a processor turns; cores that go over to a team that has some; landing pads that take
  turns.
- The rules that change blocks: `derelictRepair`, `reactorExplosions`, `coreIncinerates`, `fog`, `coreCapture`, cheating teams,
  the multipliers of a team, and so on (`RULES` in fuzz.luau).

Read beside Java, line by line: LiquidJunction, ItemBridge's accept and its links, Unloader's trades, Router, StorageBlock,
CoreBlock's rules, UnitAssembler's update, PowerGraph's removal, PayloadComp's pickup, ConstructBlock's finish.

What looks odd and is right:

- A neighbor that goes over to another team stays in `proximity` of those beside it, in Java too.
- `LiquidJunction` asks for no team.
- A factory whose unit is banned as it is built forgets its plan. A reconstructor finishes what it has begun.
- With the rules `fog` on and `staticFog` off, a unit's death throws in Java (`FogControl` has no fog to change). No made-up
  world has the two.

What one game could leave to the next in the same server, which Mindustry keeps in statics: `RegenProjector.mendMap`,
`Damage.damages`, `PowerNode.maxRange` and what is unlocked. The port clears each in `Host.reset`, ParityRun does it by hand.
The other statics of upstream's blocks and entities are cleared by its reset event, or hold nothing from one call to the next.

What goes by identity hashes, which in Java are arbitrary and in the port come from what was hashed before: with every one of
them scrambled in a copy of `Obj.identityHashCode`, all the scenarios and 82 made-up worlds still agree with Java.

## Not reached

What a dedicated server never runs, or not without a mod: drawing, sounds, tables and bars, `configTapped`, the
accelerator's launch and a core's landing, `PayloadAmmoTurret` (no block is one), what is there for clients (`whenSyncedUnits`, `readUnitId` of a synced building), errors for data that a mod
writes wrong.
