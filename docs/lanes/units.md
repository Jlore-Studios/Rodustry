# Lane: units

See [LANES.md](../LANES.md). Java's vectors for this lane come from `tools/extract/VectorsUnits.java` and, for drawing,
`tools/extract/VectorsUnitsDraw.java`, into `data/upstream/vectors/units-*.json`.

## Done

1. **`lane/units-01-weapons`: weapons at work.** `WeaponMount`, `UnitController` and `BuildPlan` in full. `Weapon`'s
   update, shoot, bullet, bulletRotation and handleBullet, and the five `type/weapons`' overrides. They stay partial for
   what other lanes own (Needs) and for drawing.
   - Proof: every unit type's own weapons fire for 90 ticks from a unit that moves at random, and 240 weapons of every
     kind, made from random fields, for 60 (`WeaponVectors.spec`). Each tick's mounts, bullets, effects, statuses, heals
     and draws from `Mathf.rand` are held to Java's to the bit. Plans of a fifth of the blocks are too.
   - 68 mutants fail their specs. One can't: `lastReload > half` as `>=`. The tick that lands on half flips the sides,
     so the side check already stops the next one.

2. **`lane/units-02-abilities`: abilities at work.** Every ability's update and death. They stay partial for drawing, the
   bars and `addStats`; `MoveEffectAbility` is whole. `UnitType.getShieldColor`.
   - Proof: `AbilityVectors.spec`. 230 abilities with random fields, of every kind, and the unit types' own 29 act for 40
     ticks among units, buildings, bullets and puddles that change at random, and each tick is held to Java's to the bit.
     Java's run drives upstream's own `Units`, `Damage`, `Puddles`, `Lightning` and `Call`, and so does the port's.
   - 182 of 188 mutants fail their specs. The six left can't be seen: three constants whose rounding to a float never
     reaches a result, `<=` on a distance that is never exactly the radius, and two conditions of `EnergyFieldAbility`
     that its own list of targets already ensures.

3. **`lane/units-03-weather`: weather at work.** `Weather`'s create, instance, isActive, remove, updateEffect and
   createWeather, `ParticleWeather`'s wind, the `WeatherState` entity and `attrs`. Drawing and the sound are left.
   - Proof: `WeatherVectors.spec`. Sixty runs of 90 ticks under `Groups.update`, with the base game's weathers and three
     of random fields that start in every way, overlap, end, are removed and come back from the pool, to the bit.
   - All 35 mutants fail their specs.

4. **`lane/units-04-weaponscomp`: `WeaponsComp` as a mixin**, which the entity lane's `UnitComp` needs.
   - Proof: `WeaponsComp.spec`. Every unit type with weapons under 60 random operations, to the bit. The spec checks
     `update` and a client's sounds itself.
   - 32 of 33 mutants fail the spec. The last, `<=` for `<` on the least aim distance, sets a length to what it already is.

5. **`lane/units-05-unittype`: `UnitType` makes its units.** create, spawn, the controllers, stances and commands, the
   payload queries, init's example unit, path types, the entity mapping's checks, requirements and what logic senses;
   `MissileUnitType`'s controller and constructor, and the controllers `UnitTypes.java` sets. `UnitType` stays partial
   for drawing and `display`. The abilities call the real `Units`, `Damage`, `Puddles` and `Call`.
   - Proof: `UnitTypeVectors.spec`, to the bit, on the real unit classes. init gives every unit type Java's value in
     every field.
   - 114 of 116 mutants fail their specs. The two left change nothing: init's second example unit is made as its first,
     and `CommandAI`'s own init sets the command that `create` sets.
6. **`lane/units-06-targeting`: weapons find their own targets.** `Weapon`'s findTarget, checkTarget, predictTarget and a
   missile's shooter, and the point defenses' and the repair beam's findTarget. `PointDefenseBulletWeapon` is whole. It
   stands on slice 5.
   - Proof: `WeaponTargeting.spec`. 160 weapons of random fields on real units among others, buildings and bullets that
     change at random, for 24 ticks, to the bit.
   - 39 of 40 mutants fail the spec. The last leaves out the rounding of the range plus `shootY`, which shows only for a
     target at that exact distance.
   - The abilities call the real `Lightning`, and a neoplasm type makes its own three abilities. `PatcherTests` and
     `DataAssetTests` check the unit classes as upstream does.
   - `UnitBuildings.spec` fails five scenarios wherever the unit classes meet the payloads lane's older replay
     (`tests/payloadreplay.luau`). `lane/payloads-05-stats` has the replay that passes on them.

7. **`lane/units-07-drawing`: weather, weapons and abilities draw.** `Weather`'s particles, rain, splashes and noise,
   `ParticleWeather` and `RainWeather` (whole now), and `WeatherStateComp.draw`; `Weapon`'s load, draw and drawOutline,
   `BuildWeapon` and `MineWeapon` (whole now) and the repair beam; the seven abilities that draw; and what weapons need
   of `UnitType`: applyColor, applyOutlineColor, cellColor, drawMining and drawMiningBeam.
   - Proof: `UnitDraws.spec`. 84 abilities, every unit type's weapons as they are and with random fields (298), 48 unit
     types' colors and beams, and 45 weathers, each against what upstream told its batch for the same state.
   - Mutation check: of 650 mutants 13 don't parse, and Java's cases catch 619 of the other 637 after its `edges` were
     added for what the first run missed (mining and building weapons, parts' recoils, a lightning's heat, floors with
     map colors, splashes). The 18 left change nothing: `Draw.reset` undoes them, an alpha is clamped, the parent's
     method is empty, upstream passes `Tmp.c1` to a `Draw.color` that mixes into it (`applyOutlineColor` is always
     white), or the value waits for `Shaders`.
8. **`lane/units-08-body`: `UnitType` draws its units.** load, getRegionsToOutline and every draw method: body, cell,
   outline, weapons, shield, shadows, items, trail, engines, light, legs, mech, tank and crawl, a unit as a payload, and
   `dummy`'s own body. The dumped engines get their `UnitEngine` class in init.
   - Proof: `UnitBodies.spec`. 350 units of all 70 types, with random state and random drawing fields, each against what
     upstream told its batch for the same unit, and the regions that each type loads and outlines.
   - Mutation check: 594 of 618 mutants fail the spec. The 24 left change nothing: a sign is divided by where it is
     multiplied, a texture's scale is 1, a clamp or a reset already gives the value, a half turn of the dummy's spinning
     sprite is the same sprite, or upstream passes `Tmp.c1` to a `Draw.color` that mixes into it.
   - Left: the count of items a local player's unit carries, which needs `Fonts.outline` and errors.
9. **`lane/units-09-stats`: what abilities, weapons and unit types say in their stats.** Every ability's `addStats`, its
   name and its bundle key; the rows of `Weapon`, `PointDefenseWeapon` and `RepairBeamWeapon`; `UnitType`'s leg splash.
   They only call the table they are given (`add`, `row`, a cell's `wrap`, `width` and `with`), so they didn't have to
   wait for the ui lane's labels. Ten abilities and two weapons are whole with it.
   - Proof: `UnitStats.spec`. 384 abilities of all 16 kinds and 90 weapons of random fields, all 70 types' own, and 20
     leg splashes, each against what upstream told its table, with a whole bundle and one that lacks keys.
   - Mutation check: all 213 mutants fail the spec.
   - A weapon's last line is `StatValues.ammo`, which errors until `StatValues` has it.
10. **`lane/units-10-shaders`: an armor plate's shine, a unit being made, and the icons a unit type packs.**
    `ArmorPlateAbility` and `UnitSpawnAbility` are whole, and `UnitType.createIcons` is there, on the view lane's
    `Shaders`, `MultiPacker` and `makeOutline`.
    - Proof: `UnitDraws.spec`, 60 abilities with what their shader is told at each draw (units-shaders.json), and
      `UnitIcons.spec`, all 714 images that the 70 types pack as they are and with random fields (units-icons.json).
    - Mutation check: 121 of 127 mutants fail the specs. The 6 left change nothing: an empty parent's method, an error's
      level, freeing a slice no one keeps, a check that `makeOutline` repeats, and whole turns before a `mod`.
11. **`lane/units-11-display`: what the stats, the bars and a unit's own table show.** The filter `UnitType.setStats` gives
    `StatValues.drillables`, `UnitType.display`, `PayloadComp.contentInfo`, the bars of `ForceFieldAbility` and
    `ShieldArcAbility`, `Ability.displayTable` (Java's `display(Table)`), and the count `UnitType.drawItems` writes.
    `UnitType` and every ability are whole.
    - Proof: `UnitStats.spec`, the blocks Java's filter passes for 48 mixes of tier, floors, walls and double tap.
      `UnitScreens.spec`, 27 cases of `VectorsUnitsScreens.java`: each step's whole tree and drawing.
    - Mutants: 12 of 12 for the filter; of the rest, 6 left change nothing (a cell that fills has nothing to align, and a
      cell's `height(0)` is no limit).
12. **`lane/units-12-fragments`: four of the HUD's fragments.** `BlockConfigFragment`, `BlockInventoryFragment`,
    `HintsFragment` with its 27 hints, and `MinimapFragment`, on a stand-in for `MinimapRenderer`. `Weapon` is whole too:
    the power lane's `StatValues.ammo` was all it lacked.
    - Proof: a spec each in `tests/core/ui/fragments`, on `tests/fragments.luau`. The recorders are
      `VectorsUnitsFragments.java` and `VectorsUnitsHints.java`: scripted steps and random ones, each with the whole tree,
      what is drawn, and what the server, the building or the camera is told. After each change to the hints' game, every
      hint tells whether it is valid, shown, complete and finished.
    - Mutation: 420 of 451 planted bugs caught (hints 227 of 239, map 75 of 78, configuration 29 of 32, inventory 89 of 102).
      What survives changes nothing Java shows either: a cache that is read again, a check the caller made already.
    - Found: `Sector.isBeingPlayed` left out that no sector is being played on a client. Java's launch hint showed it.

13. **`lane/units-13-placement`: `PlanConfigFragment` and `PlacementFragment`.** `InputHandler` makes its three fragments
    itself now, where it had stand-ins that errored. `BuildingComp` has `Displayable`'s `displayable`, which it lacked.
    - Proof: a spec each in `tests/core/ui/fragments`. The placement recorder is `VectorsUnitsPlacement.java`: the blocks
      and categories, the keys and their combos, what is hovered over, and the units commanded, on a client and off one.
    - Mutation: PlanConfig 38 of 39, the one left changes nothing. Placement 591 of 663: those
      left change no more than an alignment in a cell with no room to spare, a field set to nil, or a second check.
    - Upstream's `PlanConfigFragment` throws when a button of a table that is hiding is clicked. The port does too.
    - The recorders write "=" for each part of a tree that is as it was a step before, and `tests/fragments.luau` fills it
      in. It made `units-fragments.json` less than half as long, with the same steps in it.
14. **`lane/units-14-hud`: `HudFragment`**, the last of the seven fragments. The `if(false)` debug table is left out.
    Logic's toast shows `Icon.info` now, where it had a string.
    - Proof: `HudFragment.spec` with `VectorsUnitsHud.java`: a computer's HUD and a phone's through waves, guardians to
      come, sectors, the core's table, the player's bars and effects, the editor's blocks and favourites, the messages, and
      random steps.
    - Mutation: 815 of 920. What is left changes an alignment in a cell with no room to spare, a value set again to what it
      is, or a bound that is never met exactly.
    - Learned: `TextField.setText` drops the characters its font lacks, so a search must set the field's `text`. A `Bar`'s
      text is only in what a draw draws. A click lands where the element was last drawn.

15. **`lane/units-15-second-reading`: a second reading next to the Java** of files that other lanes ported before Dec 22.
    Eight differences, each a case of `Reading.spec` that failed first, held to `VectorsUnitsReading.java`:
    - `MapObjectives.fetchText` never took a text's `.mobile` form on a phone.
    - `ItemModule.has(stacks, multiplier)` and `UnitType.researchRequirements` rounded a double's product where Java's is a
      float: 5 of an item times 0.7 asked for 3, not 4. The base game's own numbers don't meet it, a rule or a mod can.
    - `ItemModule.sum`, a tile's flammability, wasn't rounded at each item. `TeamData.getClustered` compared with a sum
      that wasn't a float.
    - `UnitType`'s constructor looked its entity up by the name it was given, not the one a mod's content gets.
    - `Sector.iconChar` errored on an icon that this version doesn't have. `Item.getAllOres` was missing.
    - **Read whole, both sides, so nobody has to again:** `src/core/ai` but `Pathfinder`, `ControlPathfinder` and
      `PathClock`, with `entities/units/AIController`; all of `src/core/game`, `src/core/maps`, `src/core/type` (with
      `WeatherStateComp`) and `src/core/entities/abilities`.
    - Left as they are, since nothing shows them: scratch vectors that a method leaves alone where Java writes `Tmp`; the
      last bit of a build radius plus a tile in `Teams.anyEnemyCoresWithinBuildRadius`; an error that Java throws at a
      null and ours doesn't. A `basepartnames` file must not end in a newline (Java's `split` drops the empty last name).
    - Every `round`, `ceil`, `floor` and `(int)` of a product outside of drawing was looked at in all of `src/core`: no
      other lacks its rounding.
16. **`lane/units-16-second-reading`: a second reading next to the Java** of the payload and campaign blocks and of the
    input, which other lanes ported. One difference, a case of `Reading.spec` that failed first, held to
    `VectorsUnitsReading.java`:
    - `BuildPayload.draw` worked out a carried building's layers in doubles, and a layer is the part of drawing that is
      rounded at each step (docs/lanes/defense.md). Some came out one float off, and a layer that ties with another in
      Java, where the first drawn stays under, didn't tie here: what is asked for at 35 and at 35.0001 on a belt.
    - **Read whole, both sides, so nobody has to again:** all of `src/core/world/blocks/payloads` (`BlockProducer`,
      `BuildPayload`, `Constructor`, `Payload`, `PayloadBlock`, `PayloadConveyor`, `PayloadDeconstructor`,
      `PayloadLoader`, `PayloadMassDriver`, `PayloadRouter`, `PayloadSource`, `PayloadUnloader`, `PayloadVoid`,
      `UnitPayload`), of `src/core/world/blocks/campaign` (`Accelerator`, `LandingPad`, `LaunchPad`) and of
      `src/core/input` (`Binding`, `DesktopInput`, `InputHandler`, `MobileInput`, `Placement`, `PlaceMode`).
    - Left as they are, since nothing shows them: `InputHandler.flipPlans` makes a config's 0 a -0, which packs, prints
      and compares as 0; `DesktopInput` draws the plans of a line with the answer `validPlace` has just given instead of
      asking again; positions and sizes in drawing are doubles on purpose.

## Decisions

- **Names that clash with a field** (CLAUDE.md, rule 3): `Weapon`'s protected `shoot` and `bullet` are `shootUnit` and
  `bulletUnit`. A controller's `unit(Unit)` is `setUnit(unit)`, and its `unit()` is the field `unit`. A bullet's
  `rotation(float)` and `rotation()` are called as `setRotation` and `getRotation`.
- **`instanceof` an entity interface** reads the entity's `components` table (`components.BulletComp == true`), as the
  entities lane's classes give it.
- **Sounds are nil** (LICENSES.md) and play nothing, but the random pitch Java draws for each is still drawn, so
  `Mathf.rand` stays in step with Java's.
- **A dumped weapon's `mountType`** is a lambda the dump can only mark: `UnitType.init` gives it its class's `newMount`.

- **`src/core/entities/units/Needs.luau`** is how the abilities and `UnitType` reach the classes that would load in a
  circle: each is required at its first call.
- **A getter that only returns its field** is a read of the field (docs/ENTITY_COMPONENTS.md): `unit.isShooting`.
  A building's `damage(Team, float)` is `damageTeam`, since `damage(amount, withEffect)` is HealthComp's.

- **The dump's parts** are plain tables until `Weapon.load` gives them their classes, with the view lane's
  `DrawPart.adopt`. A server never loads, so it never needs them. A copy of a weapon shares its parts, as Java's does.
- **`Renderer.unitLaserOpacity`**, a static of Java's, is a field of `Vars.renderer`, and 1 without one.
- **`SuppressionFieldAbility`** seeds its particles from `hashCode()`, an identity hash that differs in each run of Java's
  too. The vectors fix it.

- **`WeatherStateComp`** is nested in `Weather.java`. It is in `entities/comp`, where `EntityComps.spec` finds it, and
  the class it generates is `entities/WeatherState.luau`. A pooled state keeps the wind it was made with, as Java's does.

- **A spec that sets `Vars`, makes a `World` or adds entities** goes through `tests/keep.luau`. `WeaponTargeting.spec`
  once left its world's listeners behind and broke specs that shared its process, in CI only. The runner now names one
  that does.

## A large fight on the screen

What a frame costs Roblox grows with the sprites that stand, so that is what is counted. `STANDS=1` with `FRAME=1` says whose they are, and
how many of each a frame moves, gives another image part or color, or another size (`tools/frame/stands.luau`). `tools/crowds/apart.txt` is a
crowd around the player on a client that is late (`LATE=1`: all rough ways on) or exact (`LATE=0`):

```sh
STANDS=1 LATE=1 UNITS=300 ROOM=10 FRAME=1 FPS=20 MODE=crowd WINDOW=911x416 sh tools/play/run.sh tools/crowds/apart.txt
```

At 300 units, late, 1,211 sprites stood: 291 of units, 93 of bullets, 260 of effects, 241 of puddles, 74 marks around the player for enemies that
are out of view, 50 scorches and wrecks, 183 of buildings.

- **A puddle is one sprite** (`src/view/Spills.luau`), not four circles. All puddles of a liquid have the same shape, so it is painted once,
  and each keeps its sprite for as long as it is seen. One run each, before and after:

| Units | Sprites that stand | Of puddles | Moved a frame | Another size a frame |
|---|---|---|---|---|
| 100 | 624 to 558 | 89 to 23 | 222 to 203 | 59 to 41 |
| 300 | 1,211 to 1,107 | 241 to 62 | 501 to 413 | 147 to 75 |
| 600 | 1,775 to 1,342 | 573 to 146 | 651 to 511 | 231 to 98 |

The units in view differ a little from run to run (114 and 121 at 300), so only the puddles' own column is the change's alone: a quarter.

- **In the fog of war enemies are a crowd too** (`Pictures.join`), as without it: each is asked whether the player's team sees it. Before, every one
  drew itself.
- **The fog itself**: `FogControl` puts the circles of all units together row by row before it sets any bit, and `FogRenderer` draws the dynamic fog
  only for the pictures in which its image is made anew, every sixth (`FogRenderer.stands`, which `Stage` sets).
- **The marks around the player** are 4 degrees apart and not 2 while the client is late (`Stage.MARKS_LATE`, from `Stage.LATE` on): at 300 units 57 in
  place of 78, at 600 70 in place of 112.

- **A bullet is one sprite** (`src/view/Bolts.luau`), not its back and its front. Neither color changes as it flies, so each type's two are painted into
  one image, which has every pixel they had. It is so whatever the load, and for the player's own bullets too. A type whose two sprites have different
  sizes in pixels keeps both (`mine-bullet` on `large-bomb-back` is one). `BOLTS=0` leaves it out of the scene, to compare:

| | Bullets' sprites | moved a frame | another color | another size |
|---|---|---|---|---|
| 300 units | 90 to 56 | 66 to 40 | 11 to 3 | 18 to 9 |
| 400 on tower defense lanes, 93 in view | 20 to 11 | 12 to 6 | 0 | 4 to 2 |

- **With no unit in sight** (a new world, a core and the player's unit, `FPS=60`) our script takes 1.7 ms a frame here with the profile's clock on: the
  interface 0.7, the world's picture 0.4, the game's update 0.25, the input 0.2. It is spread over a hundred small things, of which the largest, a
  quad's place on the screen, has 0.17. There is nothing there to take away at once.

The same fight of 300 with `SKY` (`tools/crowds/apart.txt`). The scene is the same from run to run, so the counts are too:

| | nothing | rain | sandstorm | night, 100 lamps | fog, before | fog, now |
|---|---|---|---|---|---|---|
| Sprites that stand | 1,107 | 1,163 | 1,068 | 1,116 | 1,070 | 963 |
| Of units | 338 | 312 | 313 | 327 | 417 | 324 |
| Moved a frame | 432 | 439 | 486 | 469 | 452 | 365 |
| Commands of the world | 359 | 408 | 384 | 617 | 1,072 | 522 |
| ms a frame here, one run | 24.0 | 26.3 | 25.3 | 27.5 | 32.8 | 27.0 |

Rain, a sandstorm and the night cost little on top. In rain it is `Fx.wet`, 70 sprites for units that are wet.

**What is left at 300 units**, late, of 1,052 sprites: units 338 (some 60 of them hit flashes and engines' glows), effects 289 (`melting`, `burning` and
`ripple` are nearly half of them), buildings 184, puddles 62, bullets 56, marks 57, scorches and wrecks 50.

### A fight in which everybody shoots

`lane/fast-units-04-crowd`. With 300 units in sight most of a frame was the game's own update on a client. The server says who is hurt and where everybody is, so
what a client works out for others' units and bullets is for the eye only, and may be rough. It is so once `CrowdUnits.FROM` units are in view (the
client's host: 40), and rougher up to four times as many. The player's own unit, its shots, and whom it aims at are as ever.

- **Units that shoot have fewer steps** (`CrowdUnits.GAP`, 0 without a host, 20 ticks in ours): at the most one shot of each weapon in a step. One that aims at
  the player's unit has at least 3 ticks between two (`AIMS`) and fires 19 of 20 shots. Of the others, in the largest crowd, a dagger and a nova fire half of
  their shots, a zenith seven in nine and a fortress five in six.
  One out of view has a step every 48 ticks. Fliers are part of a crowd now too.
- **A bullet flies without an update of its own** (`src/view/CrowdShots.luau`). As it is shot, its line is held once against the units near it and the buildings on it, and until
  it is there a frame only adds its speed. No tree or square is filled for it. One that seeks or weaves is asked every 8 ticks, one near the player's
  unit every 4. Beams, flak, bullets with a trail and those that stick or turn are as before.
- **Trees are filled when they are asked, with where everybody is by then** (`LateTree.live`), so nobody is noted before.
- **Only the bodies in the layer of the player's unit** are kept up for pushing (`PhysicsProcess`). It is pushed as ever, to the bit.
- **Puddles** have an update every 12 ticks (`Shots.PUDDLE`), and dry as fast.
- **Between two pictures half of the units glide in each frame,** by turns (`WorldView.TURNS`), from a crowd of 70 in view on. Bullets, effects and the player's unit do in each.

Counts of a frame, `lune run tools/states crowd300` and `crowd600`, before and after:

| | 300 units | 600 units |
|---|---|---|
| Calls of our functions | 50,727 to 29,109 | 89,972 to 42,846 |
| The same, in the longest frame | 89,003 to 55,886 | 138,822 to 84,622 |
| Parts moved | 792 to 535 | 1,139 to 717 |
| Sprites that stand | 988 to 662 | 1,361 to 870 |
| Another size | 164 to 132 | 223 to 162 |
| Another color | 311 to 211 | 409 to 247 |
| Hidden sprites shown again | 3.5 to 5.4 | 2.9 to 5.6 |

The sprites are fewer because there are fewer shots, and so fewer bullets, flashes and hits. `tools/crowds/battle.txt` plays Studio's scene (its first lines say how). With 300 units,
two runs each: `Logic.update` 10.2 and 10.2 ms before, 5.3 and 5.5 after; its units 4.5 to 2.2, its bullets 3.5 to 1.7.

To compare in a running place: `CrowdUnits.GAP = 0`, `CrowdShots.on = false`, `WorldView.TURNS = 1`, each by itself.

**A bug found on the way:** a far unit with an ability other than to repair, a force field for one, could stop a frame with an error as it came into view (`UnitSteps.wake`). It
took a certain moment of the clock, so the spec that met it had passed until then. It tries eight of them now.

**What is left of a frame at 300:** the picture itself, about every fifth frame, which is what the longest frames are; and parts that go from one end of the view to the
other, since a sprite is given to whatever is as far down the list.

**The hidden sprites shown again** are labels of units that are kept as one part (`Groups`): with the fewer steps 51 units a picture stay so and not 20, and one that is hit gains and
loses a label for its flash. For each such unit it is less than before, 0.11 for 0.16.

## Only what changed is told

`Letters`, `ScreenBackend`, `PartBackend` and `Groups` told Roblox the color and the transparency of a sprite each time one of the two was another, and a group's label all of its look.
Now each property is told only when it is another (`tests/roblox/Told.spec.luau`). Of a fight of 100 units most of it was text: "Use [WASD] to move." fades in, a new
transparency in each frame, and "Core is under attack!" flashes, a new color in every second.

Properties set in a frame of Studio's fight on a late client, without the parts that move, before and after:

| | 100 units | 300 units |
|---|---|---|
| The 22 properties told most, together | 179.9 to 129.0 | 194.0 to 144.5 |
| Of texts | 63.6 to 32.1 | 64.3 to 32.1 |

**Tried, and left out:** to have each part stay with the unit or bullet that had it (match by owner, then by nearest). In a crowd of 300 it set more properties, not fewer: 427 a frame
for 391 on a client that keeps up, and 157 for 159 on a late one, though half as many parts went far. The next sprite in the list is mostly of the same look anyway, and
an effect is another picture in each frame, whoever has it. A way within a cell of 128 studs costs next to nothing, and the crossings of cells stayed at 7.6. To match a sheet's
sprites by the cell that they show saved 4 to 6 in a hundred of the world's, for one more look at each sprite: not worth it, as long as there are no more parts than show (below).

## A fight over a factory

What a frame costs Roblox goes by the parts that move and by those that lie in the cells of 128 studs that a moved part wakes, the hidden ones too: in Studio some 0.4 us each in every
frame. Over a factory of 5,977 buildings those cells held four times the hidden parts that they do in the open. Half were the belts' other pictures, a third walls and
routers that the view had left behind.

- **A late client's belts have two pictures and not four, and a group of them turns in every second drawn picture** (`BoardParts.late`, from a load of `WorldView.BELTS` on). A client that
  is late now and then keeps the two: it goes back to four after 300 drawn pictures without a late one, a few parts a frame, and shows a picture only once all of its parts are there.
- **A hidden image waits in its cell for 40 pictures and not 300** before it goes far away (`WorldView.LIES`), where it costs nothing.

Hidden parts in the cells, 300 units over the factory, counted headless: 3,193 to 943 on a late client, whose hidden images wait for 10 pictures only, and 3,388 to 1,033 on one that keeps
up (1,987 with the parts of the next section). What is shown is the same. In Studio the first half of this was worth some 0.35 ms a frame, no more than its captures differ by themselves. To compare in a running place: `WorldView.BELTS = math.huge` and `WorldView.LIES = 300`.

## A next step is another part

A decal that is told another part of its image (`UVOffset`, `UVScale`) costs Roblox 6 to 23 us in Studio, the more the more parts show that image, and a part that moves some 4. Effects and
units go through the cells of their sheets, so a client that keeps up told some 180 decals a frame.

- **A sheet's sprite takes a part that shows its cell already** (`SpriteFrame`'s ofCell, `WorldView.CELLS`), and its pool may have up to twice as many parts as show, and 64 more, so that one is there.
- **So does a crowd's unit** (`Herd.SWAPS`): the sprites change places, the level stays with the unit.
- **A late client makes no such parts** and lets go of hidden ones after 10 drawn pictures: it draws the world in one frame of eight, so there a part that lies in a cell costs more than it saves.

Decals told something dear in a frame of 300 units over the factory on a client that keeps up: 182 to 100 in the first seconds, while the pools fill, and 70 later. In the open, told another
`UVOffset`: 187 to 90, and 75 later.

## Who is near, asked less often

Where a late client's Luau goes in a fight of 300 is flat: of 19 ms a frame headless, with a clock around each function, none has more than 1 for itself. Two of the larger ones went
through all units in each frame for something that few ask:

- **A crowd's bullets note where the units are once in 4 ticks** (`CrowdShots.HOLD`), and not in each frame in which one of them is planned. Whom a bullet meets is still asked with where
  that one is as it gets there. What can be seen: a bullet may pass one that has just come.
- **One that is due asks for buildings at the end of its way only** (`CrowdShots.ENDS`): the rest was free as it was planned.
- **Who could touch the player's unit is noted once in 4 ticks in a crowd** (`PhysicsProcess`), and only they are asked in between. If one does, all goes on as ever, so the unit is pushed
  as before, to the bit, by all that go no faster than a unit can. One that is put on it from afar pushes it up to 4 ticks later.

## Next

The lane's row in LANES.md and the seven fragments of `mindustry/ui/fragments` are ported, and nothing of the lane's is
`todo` or `partial`. The specs give `MinimapFragment` and `HudFragment` a stand-in for `MinimapRenderer`, as the recorders
do; the real one has every method they call.

Each fragment is a case of `VectorsUnitsFragments.java` or a recorder of its own, and has a spec of its own, on
`tests/fragments.luau`. Run the recorders together: `VectorsUiStyles`, `VectorsUiScreens`, `VectorsUnitsScreens`,
`VectorsUnitsFragments`, `VectorsUnitsHints`, `VectorsUnitsPlacement` (with `VectorsUnits`), `VectorsUnitsHud`. Their
fonts have only the letters "abcxMFE" and the icons: text of others draws nothing, so give a case that draws digits a
font of its own (`digits()`).

## Needs

- **view:** `Effect.at` and `Effect.shake` on a client. Headless they do nothing, as Java's do.
- **systems:** its `lane/systems-05-sounds` gives this lane's weapons, abilities, unit types and weather their sounds.
  `Weapon` and `Weather` are whole with it, and with the power lane's `StatValues.ammo`. It conflicts with slice 9 in a
  few headers and lines beside `addStats`: keep both.
- **systems:** `Logic.updateWeather` and the weather part of `play` can use `Weather` now: `Weather.createWeather`,
  `isActive`, and `Groups.weather` for the environment's attributes.

## Open problems

- Making a unit draws from `Mathf.rand` (`resupplyTime = Mathf.random(10f)`), so a vector must seed it after making one.
  Making a Puddle draws twice.
- `EntityGroup.intersect` finds nothing while the group is empty, whatever its tree holds. A vector that fills only
  `Groups.bullet`'s tree agrees with Java while testing nothing; the mutants showed it. Keep one entity in the group.
- In a second worktree, exclude the symlink to `upstream/` as `/upstream`. Without the slash git also ignores new files
  under `data/upstream` and `tests/upstream`, and a spec passes only where its vectors were written.
