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
   rounds of all states take some seven minutes, and twelve with a flag.
3. The result is in the output, in a box on the screen to copy from, and in the StringValue `Result` in that folder. Save it as a text file. A
   whole log with it does as well: the lines that begin with `STATES` are what counts, a JSON text each.

Attributes of `workspace` say what is run. They can be changed as the place runs, on the server's side, and each new value of `StatesRun` begins
another run:

| Attribute | |
|---|---|
| `StatesRun` | any number but 0 begins a run |
| `StatesOnly` | which states, with spaces between: `menu small flying planets research`. All, if empty |
| `StatesRounds` | 5: how many rounds, of each side with a flag. Fewer than 4 can tell nothing |
| `StatesSeconds` | 4: how long a state is timed. Opening and closing have 1 |
| `StatesFlag` | what the rounds switch, `core/graphics/FloorRenderer.jumps=false`: a module of `src`, or of the client as `client/Pace.BUDGET=0.008`, a field of it, and `true`, `false`, `nil` or a number |
| `StatesLabel` | which build it is, for the reader |

**A flag is the fairer way.** Its sides are played in the order a b b a in one sitting, so a computer that becomes slower does so for both. It only
works for a field that the game reads as it goes, and not for one that it looks at once as it starts. Two places are for the rest: play
them one right after the other, and once more in the other order if it is close.

A place of your own can have it too: put `States`, `Results` and `bench/pulse.luau` into `ReplicatedStorage.RodustryStates`, `Run.client.luau` into
StarterPlayerScripts, and set the attributes. It enters the world from the main menu, so it needs one.

### Its numbers

| Column | What it is, of one round |
|---|---|
| `fps` | frames a second |
| `frame` | the mean frame, in ms |
| `p99`, `worst` | the frame that 99 in 100 are within, and the longest |
| `script`, `script99` | what our script took of a frame: the client's step, and taking in what the network brought. The mean, and 99 in 100. What runs in threads of its own beside it (files, pictures that load) isn't in it |
| `cpu`, `gpu` | Roblox's own: `Stats.RenderCPUFrameTime` and `RenderGPUFrameTime` |
| `pulse` | a fixed piece of Luau work (`bench/pulse.luau`), done right before and after the state in 16 frames that aren't timed |
| `draws`, `guis`, `instances` | `Stats.SceneDrawcallCount`, `UI2DDrawcallCount`, `InstanceCount`: they don't go by the computer's speed |

- `16.7 (16.6 to 17.1)` is the middle of the rounds, and between what the middle half of them is: the spread.
- The second table has the times in pulses, over the same round's own pulse. On a computer that is half as fast just then both are twice as long, and the
  number stays. What waits for the screen, 60 frames a second that are there with time to spare, is the exception: it stays the same in ms.
- `worst, first time` is round 0, the first time in this game that a state is seen. It is the one round with all that is made only once, and is in
  no middle.
- `opens` and `closes` are the second from the call on, with the dialog's fading. `turned` and `moved` drag it there and back twice, `zoomed` is six turns of
  the wheel out and six in. The flight is a circle around the world's middle at 24 tiles a second.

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

## In Lune

`MODE=campaign MENU=1 OWNERS=Ana ONLY=small,planets sh tools/play/run.sh tools/states/play.txt` plays the same states beside the client under Lune, to see that they can
be played. With `PACE=2` the game's frames go over several of the screen's, as in Roblox. Its times say nothing.

**For CI:** `lune run tools/states/place` (after the sprites' and files' steps, or without them: it only builds), and the specs `tools/States`, `roblox/States` and
`roblox/StatesPlace`, which run with all others.

## Next

1. The counts in Lune, for all states, with a kept file (`tools/states`, a slice of its own): what a frame has the script do and tells Roblox.
2. More states here: a base, a fight, night and rain, the other dialogs, and the change between two sectors. They need the server to set the scene.
