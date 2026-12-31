# The sight lane: what a player sees

The client has many short ways of drawing: pictures that are kept, crowds in sheets, a world that is drawn in every other frame, a floor that is
baked, an interface in pieces. Each was shown right in the scene of the lane that made it. This lane looks at all of them together: the same
instant drawn with every short way and with none, and what differs. It finds faults, and makes nothing faster.

## Every short way, and what turns it off

Where a line names a field that is set in every frame, it has to be off before the frame draws. "Default" says that `src` alone, as the tests and
the server have it, doesn't do it: `roblox/client/init.client.luau` turns it on for a client.

### The world's draw list (`src/view`, set by `roblox/client/Stage.luau`)

| Short way | Turn it off with |
|---|---|
| The world is drawn in every other frame, and glides in between | `Stage.RESTS = false` |
| It waits longer under a dialog | `Behind.waits` returning 0 |
| It waits longer on a slow client (`Slow.STEPS`) | `Slow.waits` returning 0 |
| Cells of sheets go to the backend as one file (`DrawList.File`) | `Stage.FILES = false` |
| A sprite takes a part of its own size, however far down its pool, before the next one | `WorldView.SIZES = false` |
| All of it below but `sees`, `rests` and `drawGroup` at once | the setting `pixelate`, which has upstream's own way through a buffer: `Stage.game` then takes the board, pictures, bursts, lasers and files away |
| Belts stand as parts, one for each picture (`Board`, `render/BoardParts`) | `list.board = nil` as `Stage`'s `draw` has made it |
| Belts in a line are one part (`BoardLines`) | `WorldView.LINES = false` (default), before there is a view |
| A unit's body is kept while it stays as it is (`Pictures`) | `list.pictures = nil`, there too |
| A crowd's legs are cells of a sheet (`Strides`) | `view.strides = nil`, or `Strides`'s `MANY` above any count |
| A crowd's bodies are cells of a sheet (`Bodies`) | `view.bodies = nil`, or `Bodies`'s `MANY` |
| Effects are cells of a sheet, by kind and age (`Bursts`) | `view.bursts = nil` |
| A puddle is one sprite in place of four circles (`Spills`) | `Spills.on = false` |
| A bullet's back and front are one sprite (`Bolts`) | `Bolts.on = false` |
| Two or three items on a belt are one sprite, seen from far above (`Rows`). The scene `belts-far` is for it | `Rows.on = false` |
| The lasers between power nodes are kept (`Lasers`) | `list.lasers = nil`, as `list.board` |
| Entities out of view aren't asked to draw (`Reach`) | `DrawList.sees = nil` (default) |
| The groups of units draw by kind, for the pictures (`Pictures.group`) | `Renderer.drawGroup = nil` (default) |
| Things glide between two of the game's frames, the player's own ahead of them (`Glides`) | `Stage.pace = nil`: then all is where the game has it |

### The game's renderers (`src/core/graphics`)

| Short way | Turn it off with |
|---|---|
| Blocks that don't change are drawn into lists by chunk, and a building that is drawn alike says so once | `BlockRenderer.joins = false`; a new `BlockRenderer` has nothing kept |
| A chunk of those is worked out in a later frame | `BlockRenderer.later = false` (default) |
| The floor's chunks are worked out as they come into view | `FloorRenderer.dynamic = false`, `FloorRenderer.jumps = false` (default) |
| Enemy indicators nearer than 2 degrees are one | `OverlayRenderer.apart = nil` (default) |
| The small map is made over several frames | `MinimapRenderer.later = false` (default) |
| Planets are made over several frames | `Planet.later = false` (default) |
| The dialog of a sector's effects fills later | `EffectsDialog.later = false` (default) |
| The settings are built once | `SettingsMenuDialog.once = false` (default) |
| Small effects are left out while frames come late (`Detail`) | `Effect.spares = nil` (default) |

### What shows the list (`roblox/client/render`)

| Short way | Turn it off with |
|---|---|
| The floor and the walls are baked into images (`Floors`, `FloorBaker`) | no `floors` for `SpriteFrame.new` in `WorldView.new`: then each tile is a sprite |
| A chunk of cached blocks that has stood for 3 seconds is one image (`Plates`). The scene `stands` is for it | `WorldView.PLATES = false` (default) |
| Baked images of lists that are kept (`Sheets`, `Charts`) | no `sheets`, no `charts` there |
| Blocks' chunks stand in the world and stay there (`Standing`) | no `ahead` there |
| Lights are worked out in every other frame | `LIGHTS_EVERY = 1` in `WorldView` |
| What the fog lets through is worked out every sixth frame | `FOG_EVERY = 0` in `WorldView` |
| A sprite nearer than an eighth of a pixel to its place stays | `STILL = 0` in `WorldView` |
| From far up, in a flight, the map is a picture (`Overview`) | don't call it in `Stage.draw` |
| After a jump only some of the sprites come in each frame | `WorldView.comes = nil` (default) |
| The floor that a jump shows is baked first | `WorldView.jumps = false` (default) |
| A unit's body is one part (`Groups`) | `PartBackend.createGroup = nil` |
| A disc of light or of a shield is one image (`Discs`), a ring that is a dot is one (`circle`) | no `discs`, no `circle` for `SpriteFrame.new` |
| A leg that is as good as white isn't turned white (`NEAR`) | `NEAR = -1` in `SpriteFrame` |
| Overlapping sprites keep the height of the last frame (`Levels`' steady ones) | no `ahead`: `Levels.new`'s third argument |

### The game's own turns (what is worked out late, so seen late)

| Short way | Turn it off with |
|---|---|
| A frame of the game's takes several of the screen's (`Pace`) | `Pace.BUDGET = math.huge` |
| Units far off are moved less often (`FarUnits`, `UnitSteps`), turrets and bullets too (`Turrets`, `Shots`), and buildings (`FarBuildings`, `Horizon`) | `Logic.updateUnits`, `updateBuildings`, `updateTeamStats`, `updateBullets`, `updateEffects`, `updateAll = nil` (default) |
| Graphs of power are counted in turns (`PowerGraphs`) | `Logic.updateGraphs = nil` (default) |
| A long frame's movement goes in short parts (`LongFrames`) | leave `DesktopInput.updateMovement` and `MobileInput.updateMovement` as they are (default) |
| A late client's frames hold more time (`Longer`) | `Longer.LONGEST = 4 / 60` |

### The interface

| Short way | Turn it off with |
|---|---|
| Each fragment and dialog is acted and drawn when it is due (`Panes`) | `Panes.KEEPS = false` |
| The small map's picture stands for a while (`Screen`: `MAP_STANDS`, `MAP_MOVES`), and a pane's sprites settle (`STANDS`, `SETTLES`) | those constants at 0 |

## The tool

`lune run tools/sight [scene ...]` (scenes by how their names begin). A scene is a world and a camera (`tools/sight/scenes.luau`). The client
draws it as it does, with all that it has kept, and then once from nothing with every short way of the lists above turned off. Both are read
back from the parts and images that Roblox would have, painted, and compared: what is more than a shade (30 of 255) or a pixel off is told,
with what lies there on either side, and lands in `build/sight/<scene>-<check>.png`, the client's on the left, and as `-near.png` six times as
large. The moving scenes (`fight`, `play`) are looked at on the very next frame, and again some frames later: "gone" was a delay, "THERE FOR
GOOD" is a fault.

What may differ has a name and a reason in `tools/sight/allowed.luau`, and the plain picture does the same, so that all else is still seen.
`ALL=1` allows nothing, `ALL=steps,legs` all but those:

| Name | What a player could see of it |
|---|---|
| `order` | In a crowd, who lies over whom goes by type and team |
| `legs` | A mech of a crowd that is hit flashes, its legs don't |
| `steps` | A mech's step has 32 places, a recoil in a crowd up to four |
| `shades` | The slit between two mechs that overlap is up to 34 of 255 lighter: the legs of one lie over the shadow of the other |
| `still` | A sprite is up to an eighth of a pixel off its place |
| `insects` | Four insects of a type or more have the legs of one that walks straight on |
| `bursts` | An effect that has a sheet is another burst of the same kind: one of its three or four random looks, turned by quarters, at one of up to 24 ages, with soft edges. A sheet has four pixels to a unit, but `plasticExplosionFlak` and `massiveExplosion` have 1.7 and `flakExplosionBig` 2.25 |
| `spills` | A puddle has one of 32 sizes, its edge is as soft as its image's pixels, and where two liquids meet the one with the higher number is on top |

With these, a crowd that stands has no pixel that is more than 30 of 255 off, and 41 that are more than 15. An effect is held to what
upstream's renderer draws of the same look, at the same age, turned the same. To see that this is not too kind, the effects were broken on
purpose, and the scene `bullets` told of all: 1.5 units off its place 98 patches, a third of its life older 87, red 30, turned by 25 degrees 4,
gone 100, and as it is none.

A frame or more late, and meant so: the floor is baked one square a frame, so a tile that changes shows a frame after what stands on it, and
after a jump or a fast pan the edge of the view is black for a frame. The tool tells these as "only late" and doesn't fail for them.

**Look at what a scene showed.** Each ends with how many bodies, legs, crowds and effects came from sheets: a type gets its sheet only once
some 60 of it were drawn (`WORTH`), so a scene that looks before that is clean and says nothing. Twice this lane took such a zero for a
result: the scenes had none of the settings on (no effects, no lights, no lasers, no weather, no status), and most crowds had no sheet yet.
Both are mended, `Eye` fails if its settings are gone, and all scenes were run again since.

`lune run tools/sight/faces LIST SIZE` does the same for the interface: it opens each screen of a list (menu, full, game, categories, players,
blocks, editor, hints, campaign) at a size of `tests/roblox/screens.luau`, changes the world behind it twice (items, health, waves, units, a wall, a line of
chat), and compares what the interface shows with what it shows when all of it is drawn anew (`Panes.KEEPS`), each time and after it closed.
`PART=2/4` does a quarter of a list.

`tests/roblox/Sight.spec.luau` is the quick part, with made-up sprites: a crowd that stands, is hit and shrinks, and effects, and that the tool
sees one that is two units off. It fails without the fix of #677.

### The interface beside upstream's own

`faces` can't see what is wrong each time. `lune run tools/sight/interface LIST SIZE` holds the same screens to upstream's: it runs the scene of
`src/core` once more as upstream does, into one list, and reads that as SpriteBatch would draw it, with its scissors, blending and mix color
(`listed.luau`); and it reads the client's objects as Roblox would show them (`gui.luau`). Both become things on the screen, and where the two don't have the
same in the same order, both are painted and compared (`items.luau`). It looks while a screen opens and closes, halfway and further, once it
stands, right after each of two rounds of changes behind it, and after it closed. What differs only until all is drawn anew is told as "late". A text
is held by its box, color and string: each letter has a made-up picture. `PART`, `SCALE` (percent), `ONLY` and `PICTURES` are in its header.

The sizes are those of `faces`, and `low` (1100 by 420) and `upright` (a phone, 393 by 852). A list more is `hands`: toasts, words over the game, a boss, a tooltip,
lists that are rolled, sliders that are dragged, a text that is chosen.

What it leaves out: the planets, which are `globe`'s; the menu's background, but at `window`, where its tiles lie on whole pixels; and a dialog
that fades as one buffer. A shade within 70 of 255 at the edge of what is turned is excused, if both have an edge there.

What it tells and is none that a player sees, all of a few pixels:

- A row at the edge of a list that is rolled: an icon that ends between two pixels there is cut to one of them.
- The ends of the ring around the player's health, whose pieces are rounded each by itself.
- Faint lines in shapes of several triangles about halfway through a fade. (Look at the picture before you put something here: these were lines
  of full strength through the loading screen's stripes at first, and passed for this.)
- The logic editor's soft shadows as they open, and a unit's mark that sticks out a little at the small map's edge: a turned image isn't cut.
- The editor's floor comes piece by piece after it opens (`Charts`, 10 ms a frame), and its grid lies half a pixel off.

`tests/roblox/SightInterface.spec.luau` is the quick part, 11 seconds, with made-up images. Seven faults were planted, and it told of each: flat colors
for the picker's bars, no strips over shared edges, no white images for the marks on the small map, all on one level, images a third too solid,
images without their color, and nothing cut by a scissor.

### The planets and the launch

`lune run tools/sight/globe [moment ...]` has moments of the campaign's planets (`tools/sight/planets.luau`): both planets by day, from the side
and at night, near and far, sectors that are locked, attacked, chosen, under the mouse and launched to, the way between two planets, the sun and
the others. The client's own painter (`Scene`, `Flat`, `Globe`, `Air`, `Fills`) and upstream's OpenGL are given the same draw list. Upstream's is
`tools/sight/space.luau`: its shaders for planets, clouds, atmospheres and lines, with a depth test, in software. The client's gui is painted by
`tools/sight/glass.luau`. `build/sight/globe-<moment>.png` has the client's, upstream's, and how far they are apart. `SIZE=1280x720` makes them
larger, `AIR=1` puts the atmosphere on in all. A quarter of a minute for all, in one process.

The ground's colors are those that upstream's packer makes (`sh tools/sprites/run.sh`, `block_colors.png`). GitHub's machines don't run it, and
there the planets were black, with nothing on them to compare: `launch` had 3,666 lit pixels where the spec wants 10,000. Without the
packer's, `planets.luau` makes some up now. So try a new spec of what is drawn without that file too: a copy of `upstream/` that lacks what the packer made.

So many pixels of a moment are known to differ (`KNOWN` in `planets.luau`, at 640 by 360), and more is a fault:

| What | Why |
|---|---|
| Where a line or a ring goes behind a planet | It is hidden a piece at a time, by the piece's middle, and not by the pixel |
| The lowest part of a chosen sector's sides | It goes into the ground, which hides it upstream |
| The far half of a way that is seen from its very end | Upstream's depth test hides it. It is a pixel wide |
| The rim of the atmosphere at night | Its image has 128 pixels |
| Seams in a ring, a pixel wide, and the edges of what is turned | Each piece is a frame of its own |

`lune run tools/sight/launch [block planet]` has a core that lands and starts, a large one, Erekir's, and the accelerator that goes to
another planet (`flights.luau`), beside upstream's sprite batch over the same list (`batch.luau`). 56 looks, none with a difference. That is
what it draws, on black. The world with it is the scene `core`, and pods from launch pads and to landing pads are the scene `pods`.

`tests/roblox/SightPlanets.spec.luau` and `SightLaunch.spec.luau` are the quick parts, 10 and 5 seconds. To see that the first isn't too kind,
each of the fixes 4 to 7 below was taken out: every one was told of.

## What was run, and what it found

**Seventeen faults**, each with a spec that failed before:

1. #677: a unit that is hit or healed in a crowd (four of a type or more) flashed white or green all over, with its team's color gone.
2. #678: a vent or a tree on the border of two squares of the floor was cut off at it.
3. #683: a client that is short of image memory had the menu's background and the editor's buildings go blank every five seconds, each time that
   `Sheets` tried to make their images again, until they were made.
4. #691: no sector had its icon on a planet, nor the padlock or the warning.
5. #692: the way from a sector to another (a launch, an attack, exports, to another planet) didn't show.
6. #693: the dark of locked sectors lay over the atmosphere's light, so a new campaign's planet was dull with a black rim.
7. #694: the sides of a sector that is chosen or under the mouse showed through the ground, and a locked one lit up.
8. #696: a core that lands or starts pulsed, and its clouds ended short of the screen, whenever the game's frame took several of the screen's.
9. #697: in the first and last third of a second of that, it swelled to twice its size, with Roblox's sky beside the clouds.
10. Units on the small and the large map were their own dark icons, tinted, where upstream fills their shape with their team's color. The interface
   had no white images (`Whites`), which the world shows such a color with.
11. The bars beside a player's health had dark hairlines through them: Roblox rounds each turned triangle to whole pixels by itself, so two
   that touch leave gaps. A strip covers what they have in common (`ScreenBackend.joins`). So had the loading screen's
   stripes for the half second in which it fades: on what isn't opaque the strip is clearer than the shape, since it shows twice beside a gap.
12. The color picker's bars for saturation, brightness and alpha were one flat color, a quad's average, where upstream's run from one color to the
   other. A rectangle's color may run now, on the screen (`Backend.Look.runs`, a UIGradient).
13. In Roblox alone, seen in Studio: in single pictures of a large fight triangles and bars lay in wrong places, large and over other things. A pool
    gave its parts away in order, so when something came or went, all after it were other parts, and Roblox shows a part's place at once and
    its size a picture later when it is busy. No tool here can see that: the pictures compare what the parts are told. What it can count is how
    many parts are told a size that is far from the one they had (by more than 4 units): 59 a frame in `tools/play/fight.txt` and 27 in
    `throng.txt`, and 10 and 6 since. Tried and left out: an index of all sizes in every pool (7% of the fight's frame), and what is nearly right
    before what is right on sheets (twice the writes in the crowd, and no faster). `Size` written a frame: 190 to 163, and 126 to 57.
14. Seen in Studio: with all of a map of 330 by 330 tiles in view, squares of the floor at the screen's edges were missing, and stayed so. Each
    square's image has 960 by 960 pixels and its walls another, however far off: 740 MB for the 121. Now a square that is far off has half as
    many pixels to a side, or a quarter (`Floors.sharpness`), never fewer than the screen shows of it, and `ChunkGrid`'s limit counts it for as much
    less. Squares that the renderer had not drawn yet took every other turn, too. **That alone made it worse in Studio**, at 2 to 7 frames a
    second: all 38 squares with an image lost it in three minutes. In a jump many squares begin in one frame, each took a canvas of its own (21 and
    not 8, 74 MB of the 80 that Roblox has for what can be edited), those stayed when they were free, no small image could be made, and a square whose
    new image fails gave up its old one. Now a square waits for one of the 8 canvases, a free one goes when there is no room for a small image,
    those on their way are bounded as well, and a square keeps an image that only isn't as sharp as it should be. At most 47 MB.
    This tool had missed it: nothing waited in it, so each canvas was back before the next square began. `whole-slow` has frames of a third of a
    second, in which Roblox's work takes frames, and `images.luau` the 80 MB, free canvases counted, with nil and no error beyond them. What the plain view of a
    look makes isn't counted (`apart`): no client has one, and with it `play-2` ran out of memory after 18 looks.
15. In the same view things grew and shrank by up to 1 in 100, 8 pixels at the screen's edge. The camera is even, also with frames of uneven
    length. But where a square of the floor has no image, its sprites take over a hundred levels, all that is above them goes up by as many, and
    the camera sees what is nearer larger. That came and went with each square that found room or lost it. With 14 mended it is 0.4 pixels.
16. The name of Serpulo's sector 27 and the threat it is are in runes that upstream's font has in place of some Canadian syllabics. Roblox's fonts
    have none, and that font isn't ours to ship (LICENSES.md). Each rune is the letters now that look most like it (`Letters.of`).
17. The white that a landing begins with, and a launch ends with, is an image of the interface that fills the scene, and the scene ends below Roblox's
    top bar: a strip of 58 pixels above it showed the world. It covers the window now (`Fitting`). The clouds themselves were right.
18. Seen in Studio: a landing on a sector of 600 by 600 tiles with 14,000 buildings froze the client, 1.5 to 3 seconds for each of its 160 ticks, and
    a frame of 28 seconds ended the main loop for good. The camera begins with all of the map in view: 122,000 commands and 69,000 sprites a frame, most
    of them a third of a pixel large. Now the map is a picture then, with a pixel to a tile (`Overview`), and only a box around the camera's middle is
    drawn as ever (`Camera.detail`), which grows by a side of the floor's squares in a frame. A frame that Roblox ended is followed by the
    next one (`Pace`), and so is work beside the frames (`Breaks.beside`).
    The first ten ticks of such a sector are long also without a landing, as all of the base wakes up: [bases.md](bases.md) has what that is.
    The first version looked right by its times, and `land-wide` and `start-wide` found five faults in it: no walls, no ores, shadows over all
    of the map, old squares of the floor over the picture, and none of it at all while the ground was still being made.

### The world

57 scenes with upstream's sprites, 788 looks, no difference that stays. 12 looks had a patch that was gone some frames later: squares of the
floor after a jump, a walk, a zoom or a changed tile. A quarter of an hour for all, four processes at once (`play-1` runs `play-10` to `12` as well).

| Scenes | Looks | What they show |
| --- | --- | --- |
| `blocks-serpulo`, `-erekir`, `-crux` | 35 | Every building of both planets, new, damaged, full, switched off and whole again, turned each way, of the player's team and another |
| `built`, `belts`, `power`, `fires` | 33 | Every block half built and half taken away, items on belts, power that is there and that isn't, fires |
| `units-alone-1` to `4`, `units-crowd-1` to `4`, `-all` | 173 | Every unit in each state, one of each and in crowds: up to 49 bodies and 42 legs from sheets |
| `crowds` | 16 | Crowds of seven that come down to one while the camera walks |
| `doing` | 25 | Units that build, take down, mine, carry, rise, fall and die |
| `bullets`, `effects-1` to `3` | 27 | Every bullet and effect |
| `weather`, `fog`, `light`, `around`, `ground`, `vents`, `core` | 80 | Weathers, fog and what was seen before, dusk and night, what is around each planet's ground, every floor, cores that land and start |
| `land-wide`, `start-wide` | 16 | A core that lands and one that starts over a map of 300 by 300 with a base of a thousand buildings, water, walls, ores and boulders |
| `pods` | 18 | Pods that leave launch pads and come down on landing pads, in view and from out of it |
| `fight-1`, `-2`, `far` | 32 | Fights, 54 bodies and up to 157 effects from sheets at once, and from as far as a player can zoom out |
| `whole` | 1 | A map eight squares of the floor wide and five high, all in view: each has an image, and a smaller one than near |
| `whole-slow` | 0 | A map of 325 by 325 at three frames a second (`Eye`'s `seconds`), the camera going up from 1.5 to 0.415: no square may be without an image. Only counts, no pictures |
| `glide-1`, `-2` | 44 | The camera glides over a world that isn't drawn in each frame (`Stage.RESTS`) |
| `play-1` to `12` | 288 | Three changes at random between two looks: tiles, teams, units, floors, the camera walks, jumps and zooms |

At a phone's size, `SIZE=640x360`: `play`, `fight`, `far`, `weather`, `bullets`, `fog`, `light`, `crowds`, `doing`, `glide` and `core`, 463 looks,
no difference that stays, and 11 with squares of the floor that were late. No short way of drawing the world asks what device it is on.

### The interface

Each screen as it opened, after each of two rounds of changes behind it, and after it closed. `window` is a computer's, `phone` a phone's.

| List | Looks at `window` | Looks at `phone` | Time of one size |
| --- | --- | --- | --- |
| `blocks` (what is shown of each block, placed) | 768 | 768 | 6 min |
| `menu` (every dialog of the menu) | 188 | 188 | 5 to 6 min |
| `editor` | 84 | 84 | 38 min |
| `hints` | 104 | 84 | 1 min |
| `game` | 76 | 76 | 1 min |
| `full` (a base with all there is to say) | 56 | 56 | 2 min |
| `categories` | 40 | 40 | 20 s |
| `campaign` (the planets, sectors, a launch) | 20 | 20, at `small` | 40 s |
| `players` | 16 | 16 | 15 s |

Four processes at once make that a quarter. Beside upstream's own scene (`interface`), some 6,000 looks:

| Size | Lists |
| --- | --- |
| `window` | `game`, `full`, `menu`, `editor`, `players`, `categories`, `hints`, `blocks` (parts 1 and 2 of 8), `campaign`, `hands`; at a scale of 150 % `menu` (half), `editor` (a third), `game`; at 70 % `menu` (a sixth), `campaign` |
| `phone` | `menu`, `full`, `editor`, `game`, `players`, `campaign`, `hints` (a quarter), `categories` (half), `hands`; at 150 % `blocks` (an eighth), `game` (half); at 70 % `game` |
| `upright` | `menu`, `full` (half), `editor` (a third), `game`, `players` (half), `blocks` (an eighth), `hands` |
| `low` | `game`, `full` (half), `editor` (a third), `campaign`, `hints` (a quarter); at 150 % `hands` |

It found the faults 10 to 12, and since they are mended nothing that a player sees. What isn't in the table wasn't run.

What `faces` tells, and is none:

- `over`: a letter more of the text that types itself, since the second picture is two frames later.
- `campaign: the planets`: an orbit moves a pixel a frame, and one of its pieces leaves the screen between the two pictures.

### Seen, and not a fault

- A status diamond stays on a block that changed teams until the camera is a tile further. Upstream's list of those (`tileWithConsumerView`) is
  filled anew only then as well.
- Vents that overlap, which only a painted map has, may lie in another order at a square's border.
- A pack of assets that comes makes `Sheets` forget all sheets once, while things load anyway.
- In a crowd there is one arrow to an enemy for each two degrees; the small map may be a seventh of a second old.
- A lifted foot has no shadow of its own on a sheet.

### Read, and found to be right

- `SpriteFrame.showFile` doesn't turn back a slot that was mirrored: cells of sheets are only ever drawn with widths above 0, so none is.
- A list that is flushed in the middle of a frame would have the cells of its layer lie too low. What flushes does so while the blocks are
  drawn, before the first unit, or inside a run, where it does nothing.
- `Pictures.remix` changes every record that has the old mix color, and so what isn't tinted along with the unit. The parades of hit and healed
  units, alone and in crowds, show no difference.

### Not looked at

What only Roblox does: real parts, their order and their filtering, which `docs/lanes/view.md` and `sheets.md` have. What it does at its lowest
quality with one part that is larger than the 450 studs that it draws there (the clouds of a landing). How smoothly it draws an image half as large
(`FloorBaker`'s `shrunk`), which the tool takes to be the mean of four pixels. Sounds. A planet behind a map has
its picture from the same painter, and wasn't held to upstream's by itself.

The whole way from one sector to another was run once with the whole client, frame by frame: up, white, the loading screen, the other sector,
down, and the player's unit after it. The camera saw what was drawn in each.

### To go on from here

Nothing is open. The next to run it: after a lane adds a short way, put it in the lists above and in `Eye`'s `short`, and run the scenes it
touches, or all of them (a quarter of an hour), and `faces game window` and `interface game window` for the interface (a minute). After a change to `Scene`, `Flat`, `Globe`, `Air` or `Fills` run `tools/sight/globe`,
and after one to `SpriteFrame` or `Stage`'s camera `tools/sight/launch`. Read the counts of sheets at each
scene's end before a zero is believed. A new difference is a fault unless it has a name and a reason in `allowed.luau`.

A server in sector 27 after its first minute: what it spends, and a mender's pulse and a dome's boost that end no rest any more, are in docs/lanes/bases.md ("After the first minute").
