# Lane: start

The time before one plays, and the change from one world to the next. Before it: [arrive.md](arrive.md), whose tools and tables this goes on
from. The lane owns `roblox/first`, `tools/arrive`, and of `roblox/client` the entry script, `Launcher`, `Arriving`, `Interface`, `Breaks`, `Later`,
`Files`, `Spreading`, `Foresight`, `Ahead` and `Modules`.

The aim: no frame of ours above 25 ms from the first one on, and half the time from joining to the first picture.

## Measuring

```sh
STRAIGHT=1 MODE=campaign SECTOR=serpulo-170 sh tools/arrive/run.sh tools/arrive/straight.txt
EACH=5 STRAIGHT=1 MODE=campaign SECTOR=serpulo-170 sh tools/arrive/run.sh tools/arrive/straight.txt    # each piece of 5 ms or more, in order
lune run tools/arrive/modules          # writes roblox/client/Modules.luau
lune run tools/arrive/modules times    # what the modules' own code takes
```

`EACH` lists every module and every function of at least so many ms in the order they come, with "a frame ends" where the client waits. The
profiler makes all of it half as long again, so the lengths of frames are read from a run without it.

**What the tool doesn't see.** The specs' stand-in for a client has loaded some 720 of the client's 1,346 modules for itself before the client begins, and
a real one loads them too. `tools/arrive/modules times` has them all: 200 ms of their own code in this container, to which Roblox adds unpacking them.

## The start, piece by piece

groundZero, straight into the world, interpreted, on `main` of 2026-12-30, all that takes over 5 ms, in the order it comes. Milliseconds under the profiler,
so by a third to a half too long. Before this lane a frame ended where the third column says so.

| piece | ms | before, a frame ended |
|---|---|---|
| **the scripts begin** | | |
| 1,346 modules, their own code (measured alone) | 200 | never: one frame |
| of it `Launcher` asking for the classes' names (`Class.scan`) | 20 | |
| of it `Edges`: 24 polygons that nothing asks for | 18–32 | |
| `Assets.parse`: the sprites' list | 25 | never |
| `Vars.loadSettings`: the texts' bundles | 59–70 | seldom |
| `OwnName.texts` | 13 | never |
| `Sprites.atlas` | 86 | once |
| `Launcher.setup` | 15 | |
| **the loading screen** | | |
| its picture, each time: 34, then 91 to 98 as the list of what is loaded grows | 98 | never |
| `createBaseContent`: `Blocks.load` 74, `ContentData.finish` 216 | 355 | each 50 ms |
| the content's `init`: the planets' sectors, `GlobalVars.init` 10 | 64 | each 50 ms |
| the content's `load`: the sun's mesh 39 | 93 | each 50 ms |
| `settleClasses` | 11–15 | |
| `UI.loadSync`: textures, styles, the content's icons | 17 | never |
| `UI.init`: `MapEditorDialog` 48, `SettingsMenuDialog` 44, `ResearchDialog` 43, `HudFragment` 21, `LanguageDialog` 11, `PausedDialog` 9 | 231 | each 50 ms |
| with a menu: `MenuFragment.build`, its floor 97 and that floor's pictures 145 | 428 | never |
| `SoundControl.reload` | 33 | never |
| **the world** | | |
| `WorldPack.unpack` | 53 | each 50 ms |
| the rules' JSON | 15 | |
| `SaveVersion.readFloors` | 32 | each 50 ms |
| `World.endMapLoad`: `addDarkness` 112, `WaveSpawner.reset` 19, `FloorRenderer.reload` 67, `BlockRenderer.reload` 84 | 364 | each 50 ms |
| the first picture (`WorldView.show`) | 38 | |
| **the first second** | | |
| `PlacementFragment.rebuild` | 6–11 | |
| beside the game: `Foresight.kinds` 190, the pictures that become white 300 | 490 | a part of each frame |

## Short frames: 01

- **A rest every 18 ms while something loads** (`Breaks.LOADING`), where it was 50 ms (`Breaks.LONGEST`), which still holds for a game that is being played. `Breaks.loads(true)` begins it: the
  entry script, asking for a world, a world's first packet, `WorldLoadBeginEvent`. It ends once a world has been shown for ten frames. Behind a place's own menu it is 8 ms.
- **`Threads.rest(true)`** before something long that has no place to rest: it has a frame of its own if a quarter of that time is over.
- **The modules one after another** (`Ahead`, `Modules`). A `require` loads all that the module needs within one frame, so the entry script's first ones were a frame of over a
  second on a slow computer. `Modules` lists all of them in the order in which they'd come anyway, and `Ahead` rests after each. A module that isn't listed is loaded by whoever needs
  it, so an old list only makes a frame longer. `tests/roblox/Ahead.spec` says when it is too old.
- **`Class.scan(rest)`** goes through the classes' names ahead: `Launcher` asked as it loaded, which was 20 ms in one piece.
- **More places to rest**: after each dialog and fragment (46 of `UI.init`'s own for 26), in the atlas, the bundles, the sounds, the menu's floor, the research tree, a planet's
  sectors, `WaveSpawner.reset` and a chunk of the floor.
- **Work that is gone**: the polygons of `Edges` are made when asked for, and the loading screen lays out only those names that its panel shows (`LoadRenderer.tail`, a host's switch).

Three runs each, in turns, before and after, the same container. Script in ms, and how long the longest frames were (the first has the modules that the tool sees):

| | script, before | after | longest frames, before | after |
|---|---|---|---|---|
| the scripts begin | 190 192 208 | 208 311 206 | 122 121 125 | 22 25 26 |
| the loading screen | 853 879 894 | 711 770 699 | 54 56 64 | 32 30 24 |
| the menu's first frame | 41 42 39 | 21 16 14 | 41 42 39 | 21 16 14 |
| until the world is there | 424 706 436 | 412 424 410 | 52 80 67 | 38 39 39 |
| until the player is there | 106 150 106 | 109 111 103 | 27 43 29 | 18 18 18 |

With `Threads.rest(true)`, two runs more: the loading screen's longest are 31 and 24, the world's 24 and 24.

**What it costs.** Every rest gives Roblox a frame. The tool counts 8 ms for each, and by that the whole start takes 3.5 s for 3.2 s, though it is less script (1.9 to 2.1 s for 2.1 to 2.5). Where Roblox needs less for the
loading screen it is less. The time itself is the next part.

## Next: 02

- The way from a sector to the next, a new round, the next world of a show, coming back from a lost sector.
- The time: dialogs that nobody has opened yet are 150 ms and could be made beside the game; so could the research tree's.
- The first second's frames of 27 to 34 ms, whose beside-work is on top of a full frame.
