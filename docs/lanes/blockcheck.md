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
5. **Every block by everything.** The theme `each` goes, in one fixed order and 60 to a world, through every block there is and
   each of the 20 things that can happen to it (`HAPPENS` in fuzz.luau). Themes that pick at random hit conveyors most of the
   time, and hardly ever a block that is rare or large. `fuzz each 1 77` is one whole round, and the next 77 seeds go through the
   same pairs with other neighbors, rules, steps and clocks. A new kind of event belongs in that list. This found what
   thousands of random worlds hadn't. `twice` goes through the same pairs, with one or two more events on the same block soon
   before or after. `cases` (`CASES`) goes through what a block is next to and what it is given: every block that passes
   something on between a source and each block that may take that, and behind it again; every item and liquid that a block
   takes; every setting; every block and every kind of unit as a payload; and four at a time what a client may send for it,
   right or wrong, and what a processor may set. `fuzz cases 1 123` is one round. `ruled`
   and `ruledmix` change the rules while the game runs.
6. **A difference** is made small by taking blocks and actions out for as long as it differs. Look at `rand` and `lastId`
   first: a number too many or an entity too many comes long before what it changes.

## Faults found and fixed

| Fault | Where | Held by |
| --- | --- | --- |
| A gate went on giving items to a neighbor that had gone over to another team, or waited for it | `OverflowGate.sidesOf`, `BuildingComp.changeTeam` | `teams-neighbors-change` |
| A block with power that a unit carries made an entity Java doesn't make, so every later id was off by one, and what goes by ids (how missiles weave) with it | `PowerGraph.new` | `payload-carried-power`, `PowerGraph.spec` |
| The sum of a module's items went past an `int`. A core that its team's rule `fillItems` fills has a sum below zero in Java | `ItemModule` | `core-filled`, `ItemModule.spec` |
| A game depended on the one before it in the same server: what regen projectors had yet to mend healed what stood at the same place in the new game, and a blast hit buildings in another order once a large one had been. Java does that too, but `Host.reset` promises the same game for the same seed | `Host.reset`, `Damage.damages` | `Parity.spec`, "a game starts afresh" |
| What an assembler holds was saved in an order that came from what the server had run before, so the same game could have another `World:hash()` on another server. Java's order is as arbitrary | `PayloadSeq.write` | `PayloadSeq.spec`, `rare-assemblers` |
| A crafter that rested while something slowed it down (an EMP) went on resting past the update in which it should have been done, when the slowdown ended: it finished up to four updates late | `Idle.more` | `slowed-crafters` |
| On a server that had been up for days, a mender or a force projector that rested took its next silicon or phase fabric a tick late: it reckoned with half a tick for the rounding of the clock, which is off by more than that by then | `MendProjector.idleFor`, `ForceProjector.idleFor` | `late-projectors` |
| The sum of a module's items went past an `int` the other way, below the least: whoever takes a block apart gives a core that `fillItems` fills less than nothing | `ItemModule.add`, `remove` | `full-core-refund`, `ItemModule.spec` |
| A unit factory that waited for its time (`unitFactoryActivationDelay`) rested until a tick before it. On a server that does two to four ticks at once, its power graph missed the first of them | `UnitFactory.idleFor` | `factories-begin-later`, `made-up-cases-28` |

After a change to how buildings rest, run a round of `each`, `cases` and `twice` again: the last fault came into main while this
lane was at work, and a kept world showed it.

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
- Every block with a building, sandbox ones and walls included, by each of these, four to five times over (the last two twice): switched off and on,
  half its power, hurt, nearly dead, killed, slowed, sped up, replaced, gone and put back, turned, set, set to nothing, gone over to another
  team, on fire in oil, built, built halfway by a builder that dies, taken apart, taken apart halfway, all that feeds it gone for a
  while, all that it gives to gone for a while (`each`).
- The same with two or three events on one block within 90 ticks of each other, twice over: 9,700 blocks (`twice`).
- Every mover, 45 of them, beside each block that has what it moves, before it and behind it; every item and liquid that a
  block takes; every item, unit and command it can be set to; every block that can be built and every unit down a line of
  payload blocks, and every block from a constructor (`cases`).
- Every block that can be set, to each of 26 values, most of them of the wrong kind; amounts of items, liquids and power that a
  world processor sets, too many and less than none; health, team, shots and colors from a processor (`cases`).
- What every block reads of a save, at each revision up to its own, from made-up bytes: as many of them as Java, and the same
  afterwards (`BlockReads.spec`).
- Ticks that are not as long as each other (1 to 4, in any order), and a clock that has run for hours or days, where a 32-bit
  float no longer holds each tick: 79 worlds of every theme began past that. Each timer that a resting building reckons with goes
  through `Idle.left`.
- Blocks at the very edge of the map, between walls and over patches of other floor, and two saves in one game.
- The rules that change blocks: `derelictRepair`, `reactorExplosions`, `coreIncinerates`, `fog`, `coreCapture`, cheating teams,
  the multipliers of a team, and so on (`RULES` in fuzz.luau).
- Those rules, a team's own and the map's area changed 5 to 14 times while the game runs, as world processors and owners of a place do:
  280 worlds, of every block and of the mix (`ruled`, `ruledmix`). In the first 80 the changes made 248 kinds of block end otherwise.
- All 114 of upstream's maps for 600 ticks with waves, by what each building would save, and the 94 of them that have 30 buildings or
  more for 500 ticks with up to 120 events each (killed, hurt, on fire, blown up, switched off, slowed, taken away, gone over to
  another team), long ticks, late clocks and a save among them. These were run with resting buildings only, and aren't kept: Java writes
  4 MB for one of them. In `parity` a flow field is finished in each update, so a large map takes minutes there.

Read beside Java, line by line: LiquidJunction, ItemBridge's accept and its links, Unloader's trades, Router, StorageBlock,
CoreBlock's rules, UnitAssembler's update, PowerGraph's removal, PayloadComp's pickup, ConstructBlock's finish.

What looks odd and is right:

- A neighbor that goes over to another team stays in `proximity` of those beside it, in Java too.
- `LiquidJunction` asks for no team.
- A factory whose unit is banned as it is built forgets its plan. A reconstructor finishes what it has begun.
- With the rules `fog` on and `staticFog` off, a unit's death throws in Java (`FogControl` has no fog to change). No made-up
  world has the two.

- A setting that is a number but no whole one does nothing in Java, and is taken for a whole one here. Nobody can send one:
  `Plain.config` refuses it, and what a processor sets as a number never gets to a block's settings.
- A build tower whose save has a plan outside the map leaves it out. Java keeps a hole, and throws when it saves again.

What one game could leave to the next in the same server, which Mindustry keeps in statics: `RegenProjector.mendMap`,
`Damage.damages`, `PowerNode.maxRange` and what is unlocked. The port clears each in `Host.reset`, ParityRun does it by hand.
The other statics of upstream's blocks and entities are cleared by its reset event, or hold nothing from one call to the next.

What goes by identity hashes, which in Java are arbitrary and in the port come from what was hashed before: with every one of
them scrambled in a copy of `Obj.identityHashCode`, all the scenarios and 82 made-up worlds still agree with Java.

## Not reached

What a dedicated server never runs, or not without a mod: drawing, sounds, tables and bars, `configTapped`, the
accelerator's launch and a core's landing, `PayloadAmmoTurret` (no block is one), what is there for clients (`whenSyncedUnits`, `readUnitId` of a synced building), errors for data that a mod
writes wrong.
