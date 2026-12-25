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
| All of it below but `sees`, `rests` and `drawGroup` at once | the setting `pixelate`, which has upstream's own way through a buffer: `Stage.game` then takes the board, pictures, bursts, lasers and files away |
| Belts stand as parts, one for each picture (`Board`, `render/BoardParts`) | `list.board = nil` as `Stage`'s `draw` has made it |
| A unit's body is kept while it stays as it is (`Pictures`) | `list.pictures = nil`, there too |
| A crowd's legs are cells of a sheet (`Strides`) | `view.strides = nil`, or `Strides`'s `MANY` above any count |
| A crowd's bodies are cells of a sheet (`Bodies`) | `view.bodies = nil`, or `Bodies`'s `MANY` |
| Effects are cells of a sheet, by kind and age (`Bursts`) | `view.bursts = nil` |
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
| Baked images of lists that are kept (`Sheets`, `Charts`) | no `sheets`, no `charts` there |
| Blocks' chunks stand in the world and stay there (`Standing`) | no `ahead` there |
| Lights are worked out in every other frame | `LIGHTS_EVERY = 1` in `WorldView` |
| What the fog lets through is worked out every sixth frame | `FOG_EVERY = 0` in `WorldView` |
| A sprite nearer than an eighth of a pixel to its place stays | `STILL = 0` in `WorldView` |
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

With these, a crowd that stands has no pixel that is more than 30 of 255 off, and 41 that are more than 15.

A frame or more late, and meant so: the floor is baked one square a frame, so a tile that changes shows a frame after what stands on it.

## What was run, and what it found

**Two faults**, each with a spec that failed before:

1. #677: a unit that is hit or healed in a crowd (four of a type or more) flashed white or green all over, with its team's color gone.
2. #678: a vent or a tree on the border of two squares of the floor was cut off at it.

