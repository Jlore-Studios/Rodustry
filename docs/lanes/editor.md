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

## Looked at and found right

- What the filters make: the same tiles, previews and random numbers before and after slice 1, over six mixed maps and every
  filter.
- `GenerateDialog`'s texture and its buffers go as it closes, also in the middle of a preview.

## Next

To prove or to rule out: what undo keeps of large fills; sizes that `MapResizeDialog`'s OK takes; the steps that don't rest in
`MapEditor.createTiles`, `MapEditor.resize`, `EditorRenderer.updateAll` and `MapIO`'s picture of the tiles; the undo of
copper walls (20 seconds at 500x500); long names of maps and what is kept of large ones.
