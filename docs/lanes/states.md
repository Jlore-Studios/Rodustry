# Lane: states

See [LANES.md](../LANES.md). A benchmark of the states a player is in, that compares two builds fairly. One run by itself says little: the
same build had 59 frames a second in Studio and, five minutes later, 41 in the same state. All of it is in `tools/states`.

## In Roblox: two builds, or a switch, side by side

`States.luau` stands beside the client, whichever it is, plays the states round after round along the same way, and times each frame. It
changes nothing in `src/` or `roblox/`: it takes over the step of `Core.app`, and does what the player's mouse does through `Core.input`.

```sh
. tools/env.sh
lune run tools/files                          # once: the campaign's maps and texts, build/files
lune run tools/states/place                   # build/RodustryStates.rbxl, this checkout's client
sh tools/before.sh origin/main                # another commit's code, into build/before
lune run tools/states/place build/before      # build/RodustryStates-before.rbxl
```

The place is the demo's with another server: Serpulo's campaign from its first second, where no wave comes before the first objectives are done, and whoever joins is its owner (nobody else
sees the map of the planets). Pictures and sounds that are in `build/` for the demo's place are in it too.

1. Open it in Studio and press Play. It begins by itself. Keep the window as large as it is and in front, and the mouse off it: a real one
   takes the pointer from the benchmark, and a window behind others gets fewer frames.
2. It says what it plays in the output, and in the attribute `Now` of `ReplicatedStorage.RodustryStates` on the client: `done` in the end. Five
   rounds of all states and the four that burn take some twenty minutes, so say which you want in `StatesOnly`: `empty small planets` takes six.
3. The result is in the output, in a box on the screen to copy from, and in the StringValue `Result` in that folder. Save it as a text file. A
   whole log with it does as well: the lines that begin with `STATES` are what counts, a JSON text each.

Attributes of `workspace` say what is run. They can be changed as the place runs, on the server's side, and each new value of `StatesRun` begins
another run:

| Attribute | |
|---|---|
| `StatesRun` | any number but 0 begins a run |
| `StatesOnly` | which states, with spaces between: `empty menu entering small flying planets research base fight sector`. All, if empty |
| `StatesRounds` | 5: how many rounds, of each side with a flag. Fewer than 4 can tell nothing |
| `StatesSeconds` | 4: how long a state is timed. Opening and closing have 1 |
| `StatesCosts` | 4: how many more rounds say what a frame costs, of each side with a flag. 0 for none |
| `StatesBurn` | 20: how many ms are burned in each frame of those |
| `StatesFlag` | what the rounds switch, `core/graphics/FloorRenderer.jumps=false`: a module of `src`, or of the client as `client/Pace.BUDGET=0.008`, a field of it, and `true`, `false`, `nil` or a number |
| `StatesLabel` | which build it is, for the reader |

**A flag is the fairer way.** Its sides are played in the order a b b a in one sitting, so a computer that becomes slower does so for both. It only
works for a field that the game reads as it goes, and not for one that it looks at once as it starts. Two places are for the rest: play
them one right after the other, and once more in the other order if it is close.

**The states**, in their order. Those from `base` on need the server to set the scene (`Scenes.luau`). What `base` and `fight` put there is taken away again. For `sector` the first one is captured, in round 0, and
stays so.

| | |
|---|---|
| `empty` | the place without the game: its client, and what shows before it, are switched off until then. It is played once, before all else, so a second run in the same place has the first one's numbers |
| `menu` | the main menu |
| `entering` | from the press that joins until four seconds after the world is there |
| `small`, `flying` | the campaign's first sector, at rest and flown over |
| `planets`, `research` | opened, left alone, dragged, zoomed and closed |
| `base` | 2,000 buildings around the core, at rest and flown over |
| `fight` | 300 units, 100 of them the player's. Nobody dies, so it is the same fight all the time |
| `sector` | from the owner's word until four seconds after the next sector is there, and back without a clock |

A place of your own can have it too: put `States`, `Results` and `bench/pulse.luau` into `ReplicatedStorage.RodustryStates`, `Run.client.luau` into
StarterPlayerScripts, and set the attributes. It enters the world from the main menu, so it needs one. The three states that need the server need what `Place.server.luau` does with `Scenes.luau` as well,
which nobody should be able to ask of a server that others play on. Without them, leave those out in `StatesOnly`.

### Its numbers

| Column | What it is, of one round |
|---|---|
| `fps` | frames a second |
| `frame` | the mean frame, in ms |
| `p99`, `worst` | the frame that 99 in 100 are within, and the longest |
| `script`, `script99` | what our script took of a frame: the client's step, and taking in what the network brought. The mean, and 99 in 100. What runs in threads of its own beside it (files, pictures that load) isn't in it |
| `cpu`, `gpu` | Roblox's own: `Stats.RenderCPUFrameTime` and `RenderGPUFrameTime` |
| `pulse` | a fixed piece of Luau work (`bench/pulse.luau`), done right before and after the state in 16 frames that aren't timed |
| `cost (burn 20)` | what a frame costs, whatever the screen shows: see below |
| `over empty` | that, less what a frame of the empty place cost |
| `draws`, `guis`, `instances` | `Stats.SceneDrawcallCount`, `UI2DDrawcallCount`, `InstanceCount`: they don't go by the computer's speed |

- `16.7 (16.6 to 17.1)` is the middle of the rounds, and between what the middle half of them is: the spread.
- The second table has the times in pulses, over the same round's own pulse. On a computer that is half as fast just then both are twice as long, and the
  number stays. What waits for the screen, 60 frames a second that are there with time to spare, is the exception: it stays the same in ms.
- `worst, first time` is round 0, the first time in this game that a state is seen. It is the one round with all that is made only once, and is in
  no middle.
- `opens` and `closes` are the second from the call on, with the dialog's fading. `turned` and `moved` drag it there and back twice, `zoomed` is six turns of
  the wheel out and six in. The flight is a circle around the world's middle at 24 tiles a second.

- A second list has each frame over 25 ms, the twelve longest of a round: how many seconds after the state began, how long it was, and in brackets the script's part.
  What is long with little of ours in it is Roblox's, or of whatever else the computer does. That is what to read of `entering` and `sector`, whose frames have no middle.

### What a frame costs

At 60 frames a second a frame that needs 6 ms and one that needs 15 look alike: both wait for the screen. So after the rounds that are timed there are four in which each frame does nothing useful for
20 ms besides, for three seconds. Now none is done in time, and nothing waits. The middle frame's length less those 20 is what a frame costs, with Roblox's part and whatever else runs
on that thread. The coordinator found this in Studio, where burns from 14 to 25 ms gave the same within 1 ms: an empty place cost 10.0 ms there, and the first sector at rest 15.6, so 5.6 are ours.

- **Compare `over empty`**, not `cost`, between two computers, or Studio and the app: Studio's own part is in both.
- What the screen waits for has to be over by then. On one with 60 pictures a second that Roblox does wait for, `cost` comes in steps (13.3 and 30 with 20 burned). A look at two burns shows that: `StatesBurn` 20 and
  26 have to say the same.
- A client that is that late takes itself for slow, as it should: under 30 frames a second it leaves out small effects, and draws the world less often (`Detail`, `Slow`). So a state that costs much
  costs less here than it would without that. `StatesBurn` 14 leaves most of them above it. It is also why these rounds are apart: nothing of them is in the other numbers.
- What happens once (a dialog that opens, a world being entered) has no cost.

### Better, worse, can't tell

```sh
lune run tools/states/compare before.txt after.txt     # or one file, for the two sides of a flag
```

A state is better or worse in a number if three things hold, in ms **and** in pulses: the middles are 3% apart or more, chance alone would have the rounds
that far apart in fewer than 3 of 100 pairs of runs (the exact rank test, which one wild round doesn't fool), and both point the same
way. Everything else is `can't tell`, which isn't "the same". With five rounds, one of them at most may lie on the wrong side. There are some 80 numbers in a table, so
one or two may be wrong by chance: one that nothing else goes with (`p99` alone, in one state) is worth a second run before anybody believes it. It says so if the two
had another window or device.

Tried under Lune on a busy container, five rounds a side: with a flag that changes nothing all 12 comparisons of two states said `can't tell`, though middles were
up to 25% apart. With `view/Panes.KEEPS=false`, an interface that keeps nothing, the script of a small world was `worse`, 3.08 ms to 3.64, 18% in ms and in pulses.

## In Lune: counts, the same on every machine

```sh
. tools/env.sh
sh tools/fetch-upstream.sh && sh tools/sprites/run.sh     # once
lune run tools/states                                     # the table, and what got worse than tools/states/kept.json: then it fails
lune run tools/states dialogs world                       # these scenes alone
lune run tools/states functions=flying                    # and which functions a state calls the most, on average a frame
lune run tools/states keep                                # the same, and writes the kept file anew, or the lines of the scenes that it names
FOLDER=build/before/ lune run tools/states                # the client of another checkout (tools/before.sh)
```

With `FOLDER` the server is still this checkout's. Where the two don't speak alike any more, the old client misses half of what is sent, and looks cheap: 600 units had 376 sprites that way,
for 1,353. Then play the other checkout as a whole (`git worktree add`), with its own `tools/states`.

All of it takes some three minutes: nine scenes (`tools/states/scenes`, in `tools/play`'s language), two at a time, each a server and a client of its own. The client is
the whole game with its entry script. Its clock stands, so nothing in it goes by how fast the computer is, and one tick is one frame. `JOBS=1` plays one
scene at a time, on a computer with little memory.

**No clock is in these numbers, so they don't say how long a frame takes.** They say what a change made more or less of. For what that is worth in
milliseconds there is the part above, and `tools/frame`.

The scenes are `world` (loading, the menu, joining, a small world, that world behind a menu, flying, zooming, building, night, rain, fog), `planets` (and research), `dialogs`, `opened` (the planets' map over a busy base), `lists` (long ones, each scrolled), `license` (About's long page),
`base`, `factory` (3,000 buildings that work), `busy` (300 units fight over them, and no dialog is open), `sectors`, `watching`, `show` (a battle behind a place's own menu, whose client only shows it: `MODE=show`, and
`seen("hex", "dimmed")` in a script is the server's `look`), `crowd100`, `crowd300` and `crowd600`.

Each number is a frame's, on average over the state. `loading`, `joining` and `from one sector to the next` happen once, however many frames they are spread over, so theirs are
of all of it together, but for `sprites` and `interface`, which are always what stands in a frame.

| Count | What it is | May grow by |
|---|---|---|
| `calls` | calls of the functions of `src`'s modules. Not Luau's own, nor a module's local functions: work that is moved from one into the other changes it without being less | 5% |
| `calls, most` | the frame that has the most of them: a hitch. The clock stands, so what takes a break by the clock (`Breaks`, `Pace`) has none here, and all of it is one frame's | 15% |
| `sprites` | sprites of the world that stand on the screen, moved or not. Roblox pays for each | 3% |
| `interface` | the same for the interface, with the letters, in the guis that are switched on | 3% |
| `created`, `destroyed` | instances | 10% |
| `moved`, `resized`, `recolored`, `re-imaged`, `shown` | properties set, by what they are, and parts moved with `BulkMoveTo`. A color and its transparency are two. `shown` is `Visible` and `Enabled` | 5%, `shown` 10% |
| `guis laid out` | ScreenGuis of which any object was moved, sized, turned, shown, hidden, added or taken out, or that were switched on. Roblox then works out the place of all that is in it ([roughscreen.md](roughscreen.md)) | 10% |
| `objects laid out` | how many objects those have | 10% |
| `images written` | writes to EditableImages: the minimap, lights, fog, the planets' air | 10% |
| `tiles lit` | tiles of a planet's mesh that got another color | 5% |
| `bytes` | what the server sent, as the test's server packs it. Not Roblox's own bytes | 10% |

Small numbers may change by a little more: `least` in `tools/states/Counts.luau`, one instance, three moved, 50 calls.

- `opens` and `closes` are the 60 frames from the call on, `stands` 60 frames later, `the pointer over` it with the mouse moving, `scrolled` with the wheel. The planets and research are
  `dragged` and `zoomed` instead.
- What it doesn't count: what `TextBox` and `TextButton` are told, which the specs' own objects stand in for, and what a pointer's hover does by itself in Roblox.

**If the check fails**, the line says which state and which count: `WORSE  flying: moved, 18.7 to 45.2 (+142%)`. If that is a mistake, `functions=` helps to find it. If it is meant, run
`keep`, commit the file with the change, and say why in the pull request. A change that makes a count smaller keeps the file too, or the gain can go again unseen.

**When several changes go in together** the kept file is none of theirs: each counted itself alone, and two that wrote it conflict. Take either side, run `lune run tools/states`, read what it calls worse, and then
`keep`, once, with all of them in. Until then main's file is the one before, and the next change gets the blame for what these did.

**How exact it is.** Two runs of all 71 states one after the other had the same in every count but the calls, and those were the same but for `loading`, 0.2% apart, and two more, a few millionths apart. Most calls of
`loading` are in the maps' previews. With `view/Panes.KEEPS=false`, an interface that keeps nothing, `watching` and `a base of 560` have 16% more calls, and `watching` lays out four times
as many objects: both fail.

The first runs weren't all the same: a block's page made 2 instances a frame as it opened or 7, one run in six. When several pieces of the interface went at once, which of them the next one had the
images of went by the order of a Luau table, and so by where in memory they were. `view/Panes` now has them go in the order that they stood in. If a count differs between two runs of the same code, that is what to look for:
a `pairs()` whose order matters.

**What it says of a change.** The first six pull requests of this round went in together (#795), and the counts of main before and after them were:

| | before | after |
|---|---|---|
| 600 units fight: sprites | 1,631 | 1,353 |
| 600 units fight: moved, resized, recolored | 1,254, 380, 474 | 1,149, 270, 405 |
| research dragged: objects laid out | 2,710 | 235 |
| the pointer over a block's page: objects laid out | 324 | 63 |
| from one sector to the next: instances created, destroyed | 238, 257 | 499, 519 |
| a block's page opens, the 60 frames from the call: instances created, a frame | 7.1 | 11 |

The last two are the price: a dialog that has a gui of its own makes more, once.

The next round (#811), and the same with what the counts found there mended:

| | before | #811 | mended |
|---|---|---|---|
| planets stands: calls | 93,693 | 14,133 | 14,128 |
| planets stands: recolored | 2,527 | 72 | 70 |
| planets stands: objects laid out | 1,799 | 327 | 230 |
| planets stands: instances created, destroyed, a frame | 0.7, 0 | 3.7, 3 | 0.7, 0 |
| flying: interface | 196 | 148 | 148 |
| a base of 3,000 from afar: moved | 1,336 | 945 | 945 |

**What they found**: where more than 40 outlines pulse on the planets' map, as for an owner who can go to 28 sectors next, the mesh of the others was made anew in every frame, for as long as the map was open
(`client/render/Surface`, `share`). The planet lane found it too, and its next change mends it.

What grew and is meant, or isn't waste: `tiles lit` as the map is zoomed (11 to 38: it was 98 to 29 as it is dragged, and 51 to 3 as it closes), the parts that belts from afar make ahead (0.9 to 1.9
a frame), and the calls of 600 units (7%: the client has 16% more bullets there).

### What the first table said

Where a frame at rest does more than one would think, before #811. Each of these is in one state that stands, so nothing in it has to change:

- **The map of the planets, open and left alone**, has 94,000 calls a frame where a small world has 4,300. It tells 2,500 colors, and its ScreenGui of some 1,800 objects is laid out in
  every frame. What is called most is `Vec3.set`, and `Eye.project`, 9,400 times: everything in it is projected anew. (Since then: see above.)
- **A tower defense base of 560 at rest** recolors 405 objects of the interface a frame: 101 letters get another color, in four properties each.
- **A world behind a menu** still has 62% of the calls that the same world has without one. The same after #811.
- **Rain** has three times the calls of the same world without it.
- **Loading's longest stretch without a break by the clock** is the previews of the maps in the menu: 12 million calls. There they have breaks (`Breaks`), and take their time.
- **Schematics, open and left alone**, lays out a ScreenGui in every twentieth frame.

## For CI

A job of its own, after the steps for the toolchain, `upstream/` and the sprites that the job `test` has: `lune run tools/states`. It takes some three minutes, and needs no JDK beyond the
sprites' packing. The specs `tools/States`, `tools/StatesCounts`, `roblox/States` and `roblox/StatesPlace` run with all others, and hold the kept file's form, not its numbers.
`lune run tools/states/place` only builds.

`MODE=campaign MENU=1 OWNERS=Ana ONLY=small,planets sh tools/play/run.sh tools/states/play.txt` plays the states of the Roblox part under Lune, to see that they can
be played. With `PACE=2` the game's frames go over several of the screen's, as in Roblox. Its times say nothing.

## Next

More states in the Roblox part: night and rain, the other dialogs, and a world that somebody only watches.
