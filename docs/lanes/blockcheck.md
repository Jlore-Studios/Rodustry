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
   made-up worlds that are kept take it near 4700. The rest is drawing, dialogs, statistics, code for mods, and what "Not
   reached" below lists.
3. **What one game leaves to the next**: `RODUSTRY_REVERSE=1 lune run tools/parity check`, and with the made-up worlds.
4. **A difference** is made small by taking blocks and actions out for as long as it differs. Look at `rand` and `lastId`
   first: a number too many or an entity too many comes long before what it changes.

## Faults found and fixed

| Fault | Where | Held by |
| --- | --- | --- |
| A gate went on giving items to a neighbor that had gone over to another team, or waited for it | `OverflowGate.sidesOf`, `BuildingComp.changeTeam` | `teams-neighbors-change` |
| A block with power that a unit carries made an entity Java doesn't make, so every later id was off by one, and what goes by ids (how missiles weave) with it | `PowerGraph.new` | `payload-carried-power`, `PowerGraph.spec` |
| The sum of a module's items went past an `int`. A core that its team's rule `fillItems` fills has a sum below zero in Java | `ItemModule` | `core-filled`, `ItemModule.spec` |
| A game depended on the one before it in the same server: what regen projectors had yet to mend healed what stood at the same place in the new game, and a blast hit buildings in another order once a large one had been. Java does that too, but `Host.reset` promises the same game for the same seed | `Host.reset`, `Damage.damages` | `Parity.spec`, "a game starts afresh" |

## Looked at and found right

Each of these ran in some hundred made-up worlds, resting and awake, and agrees with Java in every field:

- Every block that a player, a sandbox or an editor can place, next to every kind it passes something to: items, stacks,
  liquids, power, beams, heat and payloads, Serpulo's and Erekir's.
- Each switched off by a processor or by `control`, hurt, slowed and sped up, turned, set again (to nothing too), replaced by
  another of its group, taken away and rebuilt, gone over to another team, saved and loaded.
- Builders that build, upgrade and take down among them, halfway and with a core that has too little.
- What someone who plays does to them: takes and gives items, picks blocks up and sets them down, enters a payload block, turns,
  sets, commands factories, takes over turrets.
- Processors that aim turrets, set, color and switch blocks, read all there is to sense, and world processors that set
  properties, blocks, floors and teams.
- Launch pads and landing pads in a sector, cores in one, the accelerator until it is full.
- The rules that change blocks: `derelictRepair`, `reactorExplosions`, `coreIncinerates`, `fog`, `coreCapture`, cheating teams,
  the multipliers of a team, and so on (`RULES` in fuzz.luau).

Read beside Java, line by line: LiquidJunction, ItemBridge's accept and its links, Unloader's trades, Router, StorageBlock,
CoreBlock's rules, UnitAssembler's update, PowerGraph's removal, PayloadComp's pickup, ConstructBlock's finish.

What looks odd and is right:

- A neighbor that goes over to another team stays in `proximity` of those beside it, in Java too.
- `LiquidJunction` asks for no team.
