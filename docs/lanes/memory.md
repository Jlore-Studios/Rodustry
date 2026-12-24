# Lane: memory

See [LANES.md](../LANES.md). How much memory a client and a server need, who holds it and for how long. Phones with 3 or 4 GB have to
run this, and Roblox closes a game there somewhere above 1 GB, with its own engine, images and sounds in that. In Studio a client in
the largest sector had 67,000 Instances on 2026-12-23.

## Measuring

```sh
. tools/env.sh
lune run tools/memory                    # the modules, the content, an empty world by its size. 10 s
lune run tools/memory serpulo-27 [2]     # a server in a sector: how much, and where all of it is, by lines of 2 MB or more. 15 s
sh tools/memory/client.sh [serpulo-27]   # a client in it, with its Instances. A minute; needs what tools/play needs
```

- `heap.luau` has the collector go over everything, for which Lune has no call. It makes small pieces of garbage until a weak table
  has lost what was in it. The collector does one step for each piece, whatever its size, so with large ones the garbage outruns it.
- `tally.luau` counts a value by the sizes of Luau's own structures: a table is 48 bytes, 16 for each place of its array and 32 for each
  of its fields' nodes, whose number is a power of two. **So the ninth field of a table costs 256 bytes, and the seventeenth 512.**
  `Tally.tree` counts each thing where the shortest way to it leads. What functions and the locals of modules hold isn't seen. Of a
  client's 460 MB that is some 95: tools/play's own 48 (Lune, the packed pictures), the code of all modules 25, and what is on its way.
  To find what holds it, print `heap.size()` between the steps of the load: that is how slice 8's grids came to light.
- A local of a script keeps what was in it, also in a register that is out of use. Make a world in a function, and measure outside of it.
- A tally can't see the room of fields that aren't there yet: `{ a = 1, b = nil, ... }` has room for all that are named. Where that matters,
  take what `gcinfo` says before and after some thousands are made.
- The Instances are counted among the light stand-ins (`CENSUS=1`), which take some 1 KB each of the client's figure.
- **What may not grow has a limit in `tests/Memory.spec.luau`.** It counts with the tally, so it says the same in every process.

## The figures

MB in use, by slice:

| | before | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| a server's modules and content | 79 | 79 | | | | | | | | | | | | | |
| an empty world, bytes a tile | 610 | 217 | | | | | | | | | | | | | |
| a server in sector 27 (600 by 600, 44,812 buildings) | 472 | 364 | | | | | | | | 289 | 272 | | 264 | | |
| a client there, at its core | 778 | 669 | | | | | | | | | | | | | |
| the same zoomed out, with other lanes' work; from 5 on, at its core | | 695 | | 651 | 614 | 586 | 558 | 534 | 461 | 445 | 419 | 396 | 390 | 378 | |
| the same after a long flight | | 829 | 755 | | | | | | | | | | | | |
| its Instances then | | 48,020 | 16,627 | | | | | | | | | | | | |

## Slices

1. `lane/memory-01-tiles`: the tools, and tiles. A tile had ten fields and so room for sixteen, 560 bytes, and there are 360,000 in the
   largest sector. Now `data`, `floorData`, `overlayData`, `extraData`, `changing` and an overlay of air are the class's own until a tile
   has others: 176 bytes, or 304 with a building, an ore or a dark wall's shade. Lists of puddles and fires have no room for every tile.
   An update of sector 27 takes 1.006 and 0.993 of the time (`tools/bases/pair`, either side first), the bench's `tower` 0.95 and `hex`
   1.01, which is their noise. Making an empty map takes 0.85.

2. `lane/memory-02-instances`: what a client's camera flew past. A chunk of blocks is a kept list with sprites of its own, some 300, three
   Instances each, and waited hidden for 600 frames of the world after it left the screen: the faster one flies, the more. Now those that
   left first go once more than 1,024 sprites wait, or as many as are on the screen (`waiting`, `SpriteFrame.show`), and their Instances
   become those of the chunks that come (`Backend.spare`, `PartBackend.another`). A minute's flight there and back over sector 27, zoomed
   out: 48,020 Instances before and still growing, 16,627 after. Half as many are made on the way, and the frames take as long as before.
   - `moved` held the sprites of the largest frame there was, those destroyed too, and in the menu the last frame's units stayed held.
   - The picture after such a flight is the same to the byte.

3. `lane/memory-03-lists`: the draw lists that are drawn once and kept, above all the floor's: `FloorRenderer` draws every chunk of the map
   as it loads, 257,531 records in sector 27, and keeps them. A record is 92 bytes in a buffer that doubles as it grows, and had 96 or
   more in six tables beside it: its texture, and for nearly all of them the same blending, no shader, no image, no owner, and its own
   number as its place in the order. `DrawList.seal` gives the list to keep: the buffer and the textures as long as they need to be, the
   numbers of the order one table for all lists, and the rest once a list or not at all. The floor's go from 61 to 28 MB. Drawing all
   chunks takes as long as before, 4.2 s here, and so does showing them.

4. `lane/memory-04-trees`: `QuadTree`. There are some 51,000 nodes in a client in sector 27, in the renderer's four trees and the indexer's, and
   a node had 21 fields, so room for 32, and a scratch rectangle of its own. Now it has sixteen: the far children begin where the near
   ones end, all trees have one scratch rectangle, and `fill`'s four lists come with the first `fill`. A client needs 37 MB less, and a
   tick of `hex` takes 0.990 and 0.998 of the time, of `serpulo` 1.001 and 0.999 (`bench/pair`, either side first).

5. `lane/memory-05-buildings`: buildings. A sector's base is mostly of walls, and none of those ever updates, but each had the 26 fields of one
   that does, and room for 32. Now a building whose block doesn't update has only what is its own, sixteen fields at most
   (`Building.construct`), and the rest from its class until it is something else. Its timers come when it first asks one, or is added to `Groups.build`.
   Loading writes only what differs, or each would have them again. A turret's unit, which hardly ever differs from a new one,
   has its constant fields from its class too (`still` in its definition): 1,072 bytes and not 4,144. A server needs 27 MB less, a client 29.
   Speed: `bench/pair` 0.988 to 1.015 in ten runs, either side first, 1.001 on average; `tools/bases/pair` 0.998.

6. `lane/memory-06-interface`: what the interface made at the start and few ever see. The editor's list of blocks in the HUD (420 buttons) waits for
   the first frame that shows it (`HudFragment.blocksWait`, which `UI.init` sets; by itself the fragment is Java's, as its vectors want). The picker of icons
   (500 buttons, twice) comes with its first use. The controls' rows were made twice, at the start and with each showing: now only then.
   A client needs 30 MB less, in the menu too. Who opens the picker first waits 51 ms, an editor's world 124 ms once, which loading took before.
   The research tree (6 MB) stays: it follows what is unlocked while it is hidden.

   `bench/loader` keeps what it compiled, for `tools/soak`: some 30 MB that aren't the game's. What measures memory sets `loader.keeps = false`.

7. `lane/memory-07-content`: what the content was made of. The data modules' tables took 16 MB, and stayed for good, since `require` keeps what a
   module gives; a list of the fields of each took 9 more. Now a module gives a `DataType`, which makes its entries when they are asked for, and
   `ContentData.finish` lets go of them. 24 MB less for a client and for a server. A server keeps its content from round to round, so no
   round starts later; a process that builds the content again, as the specs do, takes some 70 ms more for it.

8. `lane/memory-08-leaves`: what the planets' meshes were made on, and the trees' leaves. `PlanetGrid` kept every grid in a local of its module: Serpulo's
   surface has 7,292 tiles, 14,580 corners and 21,870 edges, tables with tables in them, 35 MB with the coarser ones, and no game asks for them again.
   `ContentLoader.load` lets go of them now, but for those that a planet has its sectors on. Building them takes as long and as much as before.
   Three of four nodes of a `QuadTree` are leaves, and had the fields of the children they don't have: 304 bytes now, not 560. 10 MB less for a client,
   3 for a server. `bench/pair`: `hex` 1.004 on average in eight runs, `serpulo` 1.003 in six, and `hex` against a copy of itself 0.992 to 1.009.
   Of the 74 MB between the columns 7 and 8, 28 aren't the game's: tools/play held the pixels of images that the game had destroyed.

9. `lane/memory-09-shades`: the walls' tiles. A third of the largest sector's tiles, 132,013, are walls whose only field beyond a plain tile's
   four was how dark they are, and a fifth field makes room for eight. `Tile.shade` gives such a tile a class of that darkness instead, five of them in all.
   It answers as `Tile` (`__metatable`), and one whose `data` is written has its own. 16 MB less for a client and a server.
   A method takes 25 ns longer to find on such a tile, and a tick of the sector's server reads 6 of them, so it can't be measured:
   `tools/bases/pair` 1.005 on average in six runs, the same code against itself 0.997, `bench/pair` 1.001 in four.

10. `lane/memory-10-trees`: the trees' leaves again, and the tiles under buildings. All nodes of all trees had a field for the one scratch rectangle they share. It is `QuadTree`'s
   now, and a leaf has four fields: 176 bytes, not 304. 5 MB less for a client. `bench/pair`: 0.997 on average in eight runs, 0.990 to 1.011.
   A tile under a building had seven fields: its place, block, floor, building, sometimes an overlay, and `changing`, which every `setBlock` left there.
   `Tile.ground` gives it a class of its floor and overlay, as `shade` does for a wall's darkness, and `changing` is a list in the module of the tiles whose
   block is being set. So it has four fields, 176 bytes and not 304. A tick reads what the class holds, or a method through it, 1,300 times in `hex` and 560 in `serpulo` (counted), 25 ns
   each: less than 0.1 % of it. 20 MB less for a client, 18 for a server; `bench/pair` 1.003 for `hex` and `serpulo`. Holding the block in the class too, for every tile of the map, would save 12 MB more, but `serpulo` reads that 20,000 times
   a tick, some 1 % of it, so that isn't done.

11. `lane/memory-11-floor`: the floor's lists. In sector 27 they have 257,531 sprites in 783 lists, at 108 bytes each, and all but the place of a sprite is
   the same as of thousands of others: only 621 differ. `DrawList.pack` keeps 12 bytes for each, its stamp's number and its x and y, and the 621 stamps
   once for the map (`newStamps`). A packed list reads as any list does: what is read of it most, `data` and `sources`, is made when it is asked for (`open`),
   which takes 0.1 ms for a chunk, when it is baked. A list with more than plain sprites is sealed as before. 24 MB less for a client: 28.1 are 4.3 now.
   Drawing the floor as a map loads takes as long as before, 4.25 s here: packing takes longer than sealing, but one list serves to draw all chunks into.

12. `lane/memory-12-turrets`: a turret's unit, 2.7 KB in nine tables, for each of 3,314 turrets. Java makes it with the turret, but only a player who takes
   it over, logic that asks for it and the turret's own aim touch it. Now a turret takes the unit's id and its three random numbers when it is built, so
   that all that comes after is as in Java, and `ownUnit` makes the rest with the first target or the first who asks. 8 MB less for a server,
   6 to 8 for a client. Making one takes 12 µs. A `BuildTurret` still makes its own at once, since that builds with it all the time.

13. `lane/memory-13-once`: what was made for one time and stayed that large. The loading screen writes the names of all assets with one font, 9,000 letters,
   whose cache and glyph runs kept 6 MB: they go with that screen. Blocks without a region for teams share one list of 256. The planets' batch
   starts with 256 corners, not 20,000, and doubles. 10 MB less for a client, from the menu on.

14. `lane/memory-14-kept`: what a client gains as it flies over the base of sector 27, 51 MB, of which 9 are taken back. The drawn chunks of buildings are
   packed as the floor's are: 6.3 MB are 1.1. A building that is seen got a field of its own for `visibleFlagsHi`, though that stays 0, and with it 5,500 walls
   went from 15 fields to 17, and so to room for 32: only what changes is written now, 3 MB. A pane of the interface has two draw lists, each with room for 256
   records at first, and most draw a dozen: 16 now, 1 MB. Its strings of records are 0.02 MB.

## What is kept from one frame to the next

Measured for the coordinator on the train of 2026-12-24 with `lane/retained-02-units` and `lane/retained-03-buildings`:

- **Units** (`Pictures`): 0.3 MB for a fight of 121, some 4 KB for each that has any. They go with the unit, so there can't be more than units.
- **Turrets and power nodes** (`Stands`, not merged): 5 KB for each that was seen once, for as long as it stands. After a tour of the base that is 9.6 MB for 1,892.
  For 2 % of a frame in a factory and nothing in a fight that isn't worth it. If it comes after all, it should let go of what wasn't drawn for some seconds.
- Under light neither keeps anything, and in a campaign the light is on by the planet's hour (`Universe`), as it was in sector 27 each time that I looked.

## A long play in sector 27: open

On 2026-12-24 a client played there for 1.8 hours of real time, which was 7 minutes on its own clock: the server takes most of that. It looked at a
building anywhere on the map, zoomed, stayed 1 to 7 seconds, and opened a dialog now and then. It was on the train of that day with `lane/retained-02-units` and
`lane/retained-03-buildings`, with the light off, and its heap went **from 359 to 528 MB**, with 4,212 Instances at first and 7,166 at the end. Of these 169 MB:

| | MB | |
|---|---|---|
| looking around | 40 | levels off: 359, 390, 401, 401, 398, 400, 399, 400, 399 MB after 0, 15 ... 120 places |
| units, of which there were 725 | some 13 | 590 took 11 MB, some 20 KB each |
| pictures that are kept of units and of turrets | 10 | 3.3 for 725 units, 6.9 for 1,246 buildings: the latter are not in main |
| dialogs | 5 to 10 | each some 100 Instances when it first opens, and hardly any after that; ten openings of five were 13 MB |
| the 34 panes' lists and strings | 0.5 | |
| standing still for 600 ticks | 0.5 | |
| **not explained** | **some 95** | |

These are from short runs on the main of that day, one thing at a time, so the sum is a guess. Nobody has seen yet whether the rest levels off, nor
whether what 700 units take comes back when they are gone: in that run they stayed.
What the long play had and the short ones didn't: a battle for 23 minutes of the server's time (bullets, effects, what is destroyed and rebuilt), and the light off.
To go on: the same play with `Tally.tree` at the start and every minute, and the two compared. `tools/play` with `CENSUS=1 MENU=1 FPS=15 MODE=campaign
SECTOR=serpulo-27`; clear the stand-in player's `sent`, `asked` and `changes` before each figure, and give the server a higher `rules.unitCap` before it is to spawn many.
In Studio, `LuaHeap` of a client after 10 and after 30 minutes in such a sector says at once whether this matters there.

`BuildTurret` makes its unit as it is built, as in Java, and `Router` only when it is asked for. The first is Erekir's build tower: nobody has counted
how many a large base there has.
Before a change to what a building makes, run `NetClient.spec` and the turrets' scenarios (`lune run tools/parity check turret-duo turret-scathe-lost ...`).

## Next, the largest first

Of a client in sector 27, 669 MB at its core and 755 after a long flight over the base:

1. **A sprite from a page** was three Instances: a part, a SurfaceGui and an ImageLabel. Since `lane/objects-02-decals` it is two, a part and a Decal ([objects.md](objects.md)).
   What that saves hasn't been measured.
2. **Buildings**, what is left on a server: the lists of neighbors 7.5 MB, the items 6.8 (22 numbers in a list for each), the timers of those that update
   2.2. A turret has some 50 fields and so room for 64, a bridge 39: below 33 each would take half, but they are read in every tick.
3. **The interface**, some 20 MB that a tally sees: 5,000 elements at 4 to 5 KB. A button has 62 fields of its own, two lists of listeners and a cell for defaults.

## Looked at and right

- The pictures of the maps that are listed, 5.8 MB of 4 bytes a pixel: with a palette they would take a quarter, but all would have to be unpacked in the
  frame that opens the list.
- What `tools/play` itself holds at the menu, 48 of the client's 148 MB, and the code of all modules, 25: what a tally of `Vars` and `Core` misses there.
- A `Seq` has four fields, `ordered` and `capacity` nearly always the same. With those in its class it would take 64 bytes less, 3 MB for the
  buildings' neighbors, but every `add` reads `capacity`.
- The renderer's tree of lights holds every building, though 7,723 of 44,812 in sector 27 shine. With those alone it would be 7 MB
  smaller, but a tree with fewer things splits elsewhere and gives them in another order, and so the lights are drawn in another
  than Java's (`Renderers.spec`).
- A closed world of `src/api` stays in memory until the next is made. That one drops it before it makes its own (`Logic.reset`), so there
  are never two.
- A pool of `SpriteFrame` lets go of the sprites that it didn't need for 600 frames. In the interface that is 20 seconds to a minute: the
  2,400 triangles that the menu's planets leave go by themselves.
- A menu destroys all of the world's sprites and floors (`WorldView.hide`), and so does a new pack of images.
- The floor isn't drawn chunk by chunk as it is first seen, which would save the rest: upstream leaves that off (`dynamic`), since each
  chunk is a hitch as one flies. Nor are the lists of baked chunks dropped, since only 24 images are kept and the next bake needs the list.
