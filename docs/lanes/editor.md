# Lane: editor

See [LANES.md](../LANES.md). An audit of the map editor and of the maps that players make: what holds the client longer than a
second, what a phone runs out of memory with, a map that can be saved and not opened again, and a map that stops the server
that loads it.

## How to look

- `lune run tools/frame/editor 200` measures the editor's frames, fills and undos. At 500 it takes minutes: one size at a time.
- `MENU=1 sh tools/play/run.sh <script> <picture>` plays the whole client. From the menu: `say("Editor")`, `say("New Map")`.
  Its `task.wait` doesn't wait, so what runs beside the frames (`Threads.beside`) is done within one there.
- A step that never calls `Threads.rest()` holds the client for as long as it takes, and Roblox ends a script after ten
  seconds of that. `Threads.setRest(f)` tells a script where a step rests, and so how long it goes without. Lune's times
  are a desktop's: a phone takes several times as long.
- `editing.within` (`tests/editing.luau`) makes new content, so a spec makes its blocks and filters inside it.

## Faults found

`lane/editor-01-generate`:

1. Applying the map's generation filters never rested. With the default filters it held the client for 9 seconds on a new map
   (200x200) and 44 on one of 400x400, longer than Roblox lets a script go on, so the map was left half made.
2. The preview of the filters was made in the frame, where Java has another thread, so that each move of a slider held the
   client. It is made beside the frames now, and one that nobody waits for any more stops.
3. A filter was asked about every tile, also those that it promises to leave (`GenerateFilter.leaves`), and each tile that came
   out as it went in was written again. Passed over, the default filters take a seventh of the time. The maps are the same.

`lane/editor-02-files`:

4. A large map held the client as it was made, resized, saved and drawn again: at 800x800 (the most that a player can ask for)
   1.3 seconds in one go for a resize and 1.1 for a save, on a desktop. Each rests now, once a row or for every 32 runs
   of tiles. Only the editor's save does (`SaveOptions.rests`): a server writes its world within a tick for whoever joins, and
   a rest there would have the players told that a world is being made (`tests/roblox/Start.spec.luau` found that).
5. An operation that can be undone took 32 bytes a tile where Java takes 8, so one fill of an 800x800 map kept 21 MB and the 30
   that are kept some 630. They are in a buffer now: 5 MB each, as Java's.

`lane/editor-03-served`:

6. The editor's dialogs take any number of units for a group of the waves, as Java's do, and a server that got such a map stood
   still: 10,000 units took one step of 19 seconds, and a million all its memory. So did waves without any time between them.
   `api/Files.checkWaves` refuses a map whose waves bring more than 3000 units within a minute. All of Mindustry's own 114
   maps start.
7. A file whose generation filter goes around more often than the editor's sliders let it (a billion octaves) held a server for
   good. `api/Files` refuses it.

`lane/editor-04-damaged`:

8. A mass driver whose state in the file is none of the three was loaded with none, and the world could then never be saved. Java
   refuses such a file, and so do both kinds of driver now.

## Looked at and found right

- 18 runs of random presses, typing and drags in the editor's dialogs, each saved and opened again: the same tiles, size and
  locales, and no fault in a frame. The rules come back as Java reads them (`effect:none`, and no empty teams' rules).
- A map after a playtest, and after Edit In-Game and back, is the one it was. Memory doesn't grow over such trips.
- Names of maps with slashes, dots, quotes, colors or `con` in them are saved under Java's names. Sizes out of range never reach
  the resize, as in Java.
- One rule at a time at 0, -1, a billion or 1e30, or turned over, and odd map areas: a server plays them all but those of 6. A map
  without cores is refused, and so is one whose teams build their own bases where the game's base parts aren't there.
- As in Java: Load from Clipboard in the filters' dialog, with the waves' text in the clipboard, stops the game (its preview gets
  things that are no filters). This is from reading Java's `Json`, not from a run of it.
- `Astar`, and so the enemies' path filter, rests.
- What a server gets, by scripts that change it at random: 52,000 programs of a world processor with odd values (one line at a
  time: a loop of `spawnwave` stops the server, which `docs/API.md` says), 3,800 maps with one value of their rules, waves,
  weather, objectives or markers changed, 3,200 with some bytes changed, 1,600 with bytes of their units changed, and each byte
  of each block's saved building at six values. All were refused with a reason or played and could be saved, but for 8 and for
  a unit factory with a plan below -1, whose first update errors in Java too.
- Each block alone, and all of them, saved and opened again. The four `legacy-` ones can't be, in Java neither: no editor has them.
- Import Map: all 18 maps of the game opened, saved under another name and opened again are the same, tile for tile. Files can't be
  imported or exported on Roblox, and the player is told so.
- The tools at each size, undo, redo, resizes and links are held to Java's results by `MapEditor.spec`, and the dialogs by theirs.
- Objectives whose parents go in a circle never start, and do nothing else.
- Names: the field takes 50 of Java's characters, 150 bytes at most, so a kept map's name is never too long.
- The pictures of many kept maps are made one a frame as the client starts (`Launcher`).
- Memory: a new map takes some 250 bytes a tile, and drawn and filled with walls some 750, which levels off over many fills and undos.
  So one of 800x800 takes half a gigabyte.

- What the filters make: the same tiles, previews and random numbers before and after slice 1, over six mixed maps and every
  filter.
- `GenerateDialog`'s texture and its buffers go as it closes, also in the middle of a preview.

## Left as it is

- Undoing a fill of buildings takes some 50 us for each: 2 seconds for 40,000. It rests, but no frame is drawn meanwhile. Two
  thirds of it is what `Tile.changeBuild` does with a building's neighbors, as in Java.
- Units that nobody kills pile up over many waves, and nothing bounds those, as in Java.
- What a phone's screens look like in the editor is the lane `screens`'.
