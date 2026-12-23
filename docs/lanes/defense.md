# Lane: defense

See [LANES.md](../LANES.md). It owns `world/blocks/defense` and `world/blocks/defense/turrets`.

The coordinator also gave it the dialogs of `mindustry/editor`. All of them are in (`mindustry/editor/data` is the `saves`
lane's).

## Done

`lane/defense-01-buildings`: the building classes of every block in `world/blocks/defense` but `BuildTurret`: walls,
shielded walls, thrusters, doors, automatic doors, mines, radars, menders, overdrive and regen projectors, shockwave
towers, base shields, force projectors and the target dummy.

- `tools/extract/VectorsDefense.java` drives each one in Java, tick by tick, into
  `data/upstream/vectors/defense-buildings.json`. `DefenseVectors.spec.luau` replays it on the port's own Building and
  compares every row bit for bit: state, effects, sounds, bullets made, bytes written, and `Mathf.rand` at the end.
- Parity scenarios `defense-support` and `defense-doors`, both pending on what other lanes bring (Needs). In a scratch
  copy with those pieces put in, both agreed with Java on every sample.

`lane/defense-02-turrets`: the building classes of `BaseTurret`, `ReloadTurret`, `Turret`, `ItemTurret`, `LiquidTurret`
and `PowerTurret`, and which unit each turret and bullet prefers (`Blocks.sorts`, `BulletType.unitSort`).

- `tools/extract/VectorsDefenseTurrets.java` drives turrets against foes that move around them, into
  `data/upstream/vectors/defense-turrets.json`. `turrets/TurretVectors.spec.luau` replays it, on the port's own `Units`,
  `Predict` and `Fires`.
- `tests/defensereplay.luau` holds the probes both specs share, and `tests/turretreplay.luau` the turrets': the gunner
  that stands in for a turret's unit, the foes, the rows of state.

`lane/defense-03-beams`: the building classes of `LaserTurret`, `ContinuousTurret`, `ContinuousLiquidTurret`,
`PayloadAmmoTurret`, `PointDefenseTurret`, `TractorBeamTurret` and `BuildTurret`. Every block of the lane has its
building now.

- `tools/extract/VectorsDefenseBeams.java` drives them, into `data/upstream/vectors/defense-beams.json`, and
  `turrets/BeamVectors.spec.luau` replays it. `BuildTurret` runs on the port's own `Build` and `Units`, with a stand-in
  for the unit that builds.
- What mutating these files leaves alive in `BuildTurret`: marking it a `ControlBlock`, clearing what it follows a second
  time, and giving its unit a place and a team that it already has.

`lane/defense-04-drawing`: what `BaseTurret`, `Turret`, `PointDefenseTurret`, `TractorBeamTurret` and `BuildTurret` draw,
the text of a shock mine's damage, and a second proof of what the lane's other blocks draw (`view`'s slice 6 ported that).

- `tools/extract/VectorsDefenseDraws.java` writes `data/upstream/vectors/defensedraws.json`, and `DefenseDraws.spec.luau`
  replays it with `tests/blockdraws.luau`: set states where `WorldDraws.spec` has random ones, shields with and without
  their shader, and the second level of detail fading and gone. It runs with `VectorsDefense.java`,
  `VectorsPayloads.java` and `VectorsView.java`, whose classes it uses.

`lane/defense-06-cursor`: a door's cursor. The blocks no longer guard against a world without `Vars.indexer` or
`Vars.fogControl`, since `Vars.initWorld` makes both.

`lane/defense-07-sounds`: every turret's looping sound and a tractor beam's sound on a client, held to Java. The turrets
in `VectorsDefenseTurrets` and `VectorsDefenseBeams` have a looping sound that logs what's asked of it now.

`lane/defense-08-bars`: the bars of the turrets, the projectors and the target dummy, the force projector's table of
coolants and the dummy's settings, on `ui`'s `Bar` and `Styles`, with `Building.displayBars`. `VectorsDefenseBars` plays
its cases on `VectorsUiScreens`' harness, whose fonts have no digits: it gives them some, since a field drops what its
font can't show.

`lane/defense-09-dialogs`: the editor's dialogs for a map's size, a map to load, banned content and a sector to generate.

- `tools/extract/VectorsEditorDialogs.java` plays each one on `ui`'s screens harness, as a whole scene, into
  `data/upstream/vectors/editor-dialogs.json`, and `EditorDialogs.spec.luau` replays it with `tests/editordialogs.luau`.
  A new dialog is a `Case` there and a test here. Buttons and fields are named by their number in the scene.
- What a dialog leaves with takes three frames: one long enough to fade it, and two more until it's gone. A case that
  closes one and goes on acts that often, or the next step finds the closed dialog on top.

`lane/defense-10-objectives`: the canvas of a map's objectives and the dialog that edits each field of one.

- `MapObjectivesDialog` finds how to edit a field by its Java type and annotations. `JsonIO`'s fields have the types;
  the annotations are a table in the module, and a test holds it to each field of every objective and marker in Java.
- `VectorsEditorObjectives` adds a mouse, a clipboard and an interface that talks to the harness. Its elements are written
  once and named by number, since most stay as they are from step to step.
- What looks pressed for a while after a click does so by the machine's clock, so a slow recording could differ from a
  fast one. The harness sets that while to none, and `held` keeps the canvas's own until `wait`.

`lane/defense-11-locales`: the dialog of a map's texts in each language, and the one of its world processors.

- A language's name is `Locale:getDisplayName`'s, which Java takes from Unicode's CLDR. `src/core/java/LocaleNames.luau`
  has the names the game can ask for, made by `tools/locale-data.luau` from Java's own; `LICENSES.md` has their row.
- Upstream's search for an icon goes through a map that it removes from, and throws at almost any text when every icon is
  there. The port searches a copy. The vectors search among a few icons, where Java's doesn't throw.
- `VectorsEditorLocales` and `VectorsEditorProcessors` play them on `VectorsEditorObjectives`' harness.

`lane/defense-12-waves`: the dialog of a map's waves, on `ui`'s `WaveGraph`.

- Java's random waves are another set each time, so `VectorsEditorWaves` tells only that there are new ones and that each
  has its card. The spec checks the difficulty that's asked for by itself.

`lane/defense-13-generate`: the dialog of a map's filters, with its preview, on `maps`' filters and their options.

- Java computes the preview on another thread. `VectorsEditorGenerate` computes it where it's asked for, as the port's
  executor does, so nothing depends on when a thread runs. A check of the spec's own holds a drag's 33 ms.
- What a filter draws from is random in Java, so the recorder and the spec give each one its seed.

`lane/defense-14-editor`: the map editor's screen and its map's information. It has slices 12 and 13, and
`power-08-blocks` for the blocks' `buildEditorConfig`.

- `VectorsEditorScreen` plays ten cases: a map's information, the screen's tools, blocks, keys and menu, saving and
  playtesting, editing in the game, a phone, Steam and a simulated map. Java's content isn't `init`ed there, so
  `dialogs.sectors` gives the spec's planets what a dumped one lacks.
- Java's timer is a thread, so `updateRPC`, ten ticks after the screen shows, is a check of the spec's own. It runs inside
  the case (`dialogs.acting`'s `after`), since `scenes.hosted` clears the timer at the end.
- Java's icon search throws when every icon is there, so no vectors search then.

`lane/defense-15-checks`: mutants of the last three dialogs, and what they were missing.

- `MapGenerateDialog`: a map wider than its preview, filters that reach past the map, and an update asked for while one is
  being made (`more`).
- `MapEditorDialog`: every size of brush, the rotation all the way around, the filters applied to the map, a new width or
  a move alone, whether a saved map is the workshop's, and a simulation with a big block, a team without a core and an
  item that isn't its planet's. Freed pictures, what's logged, and `Dialog`'s own `show` and `hide` are the spec's checks.
- The recorder's content isn't `init`ed, so a block that asks `consumesItem` (a drill) can't run in the simulation.
- A spec that reads `Time.time` starts with `Time.setInternalTime`. `Time` counts apart from that field, so another spec's
  ticks come back at the next update.
- What stays alive: clearing what's clear already, a focus or an origin set again to what it is, a default for a text that
  the field's check has refused, and limits that no map or tool reaches.

`lane/defense-16-speed`: `BlockIndexer` and `Teams.updateTeamStats` take less of a tick, and the worlds end in the same
hashes. By `lune run bench compare`, `hex` takes 0.93 of the time, `serpulo` and `tower` 0.97, and `logic` as long as before.

- A turret or a unit that looks for an enemy's building asks every team's tree. Each tree has its reach now, the edges of all
  that was put in it, and one that's out of reach isn't walked. A reach only grows until its tree is empty again.
- `updateTeamStats` goes over all 256 teams twice. It reads each one's data once and clears only what holds something.
- `BlockIndexer.spec` counts the walks, and compares each search with one without reaches.

`lane/defense-17-play`: the defense played in the demo place, with `tools/play`, and its pictures looked at.

- Played: the turrets of Serpulo and Erekir at enemies, most of them with every ammo; ranges, bars, menders, overdrive,
  force projectors hit and broken, the walls and doors, shields of units, fires, mines, rubble, rebuilding by hand and by a
  poly, a wave with a guardian, the core lost, the game over and the next round, a phone, and a map in the dark.
- Fixed: shields had no edge, and were darker where two overlap. Upstream draws them into a buffer and its shader takes
  that as one shape. `roblox/client/render/Shields.luau` does it with quads: what later ones cover is cut from each, and
  a line goes around them all. `SpriteFrame` uses it for a buffer whose shader is in `edges` (`WorldView`: the shield's).
- `tools/play`: `photo(name)` takes a picture as the script plays, `keyDown` and `keyUp` are a key's two halves, `Groups` is
  at hand, `WORK` lets two run at once, a script that fails keeps its pictures, and wedges are drawn the right way around.
- To play an effect far from the interface, hide it with `Vars.ui.hudfrag:toggleMenus()` and place blocks with the
  server's `/eval`. A ship moved there goes back (the speed check), so a cutscene's camera looks at other places.

## Conventions and decisions

- Sounds are nil in the content, so a sound that a building plays is skipped when nil, but the random pitch upstream
  draws for it is still drawn.
- `RegenProjector` keeps the last update's id as two halves, since upstream's is a `long`.
- A block is `tested` with its sounds nil, since its code plays one that is there.
- Drawing is in doubles, but for a layer, which is rounded at each step (`Draw`'s header).
- `PayloadAmmoTurret` fires its payloads in the order of a Java map keyed by address, so a run's order is its own. The
  vectors set the order on both sides.
- `with(...)` in the vector spec stands in for a module another lane hasn't landed. While it is missing, the test asserts
  that the port says so. It uses the real module by itself once that lands.
- The dump marks every `UnitSorts` function alike, so `Blocks.sorts` sets the ones that aren't `closest`, by hand from
  `Blocks.java`. The vectors hold every turret's and bullet's to Java's.

## Next

Nothing that this lane knows of.

## For other lanes

- `bench`: the coordinator gave this lane `BlockIndexer` and `Teams`, which `docs/lanes/bench.md` still lists as yours.
- `maps`: more than half of what `updateTeamStats` still takes is `QuadTree.insert`, once a tick for each unit. It could go
  down the tree in a loop with the hitbox computed once and `getFittingChild` in place, with the same nodes in the same
  order. `fill` can't take its place, since it would order a node's objects differently.

## Needs

Nothing.

## Open problems

The shield's shader also moves faint stripes over a shield and makes its outline waver. The client draws neither, since
Roblox has no shaders. For many shields in one heap the cutting takes time: 1 ms in Lune for ten, 3 ms for twenty.

Mutating the building code leaves survivors only where the change can't show (`>` for `>=` on a random
float, a parent constructor that does nothing yet), in how often some effects show, and in what only a client does.
In the drawing: a color set again to what it is, and an alpha past 1, which `Draw` clamps.
