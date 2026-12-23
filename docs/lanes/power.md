# Lane: power

See [LANES.md](../LANES.md). It owns `world/blocks/power`, the power graph and its updater, and `world/meta`.

## Done

`lane/power-01-buildings`:

- Every power block's inner building class, in its block's module: `PowerGenerator.GeneratorBuild`,
  `SolarGenerator.SolarGeneratorBuild`, `ConsumeGenerator.ConsumeGeneratorBuild`, `HeaterGenerator.HeaterGeneratorBuild`,
  `ThermalGenerator.ThermalGeneratorBuild`, `NuclearReactor.NuclearReactorBuild`, `ImpactReactor.ImpactReactorBuild`,
  `VariableReactor.VariableReactorBuild`, `Battery.BatteryBuild`, `PowerDiode.PowerDiodeBuild`, `LightBlock.LightBuild`,
  `PowerNode.PowerNodeBuild`, `LongPowerNode.LongPowerNodeBuild` and `BeamNode.BeamNodeBuild`.
- `PowerNode`'s configs, link rules, `getPotentialLinks` and `getNodeLinks`, `ThermalGenerator.canPlaceOn` and
  `Attribute.env`.

- `tools/extract/VectorsPower.java`: small headless worlds of power blocks run in Java, tick by tick, into
  `data/upstream/vectors/powerworld.json`, and `BuildVisibility`'s answers in every state into `buildvisibility.json`.
- `BuildVisibility`, all but the block indexer.
- In the shared content code: a content-built block's configs run (they had lost their handlers to the dump's markers),
  and so do its consumers' multipliers.

`lane/power-02-proofs`, on the real Building base:

- `PowerWorld.spec` replays `powerworld.json` (`tests/powerreplay.luau`): 20 worlds with every power block, bit for bit.
- Upstream's `ConsumeGeneratorTests` and `DirectConsumerTests`, and `PowerTestFixture` on real blocks.
- `Logic.updateEntities`, the weather's attributes in `Logic.update`, and `Groups.clear` in `Logic.reset` (the `game`
  lane's file): without them nothing in a parity scenario updates. The parity harness runs headless with a block
  indexer, as `ParityRun` does.
- The parity scenarios `power-diode` and `power-floor` agree with Java.
- The mutation check: 938 mutants of the lane's files. What survives changes nothing Java would show (an effect's
  place, a second check of what a first one ruled out, a base method that does nothing), or is in the explosions.

`lane/power-03-meta`, the text of stats:

- `Stat`, `StatCat` and `StatUnit`'s `localized()` and icons, `Stats.statInfo`, `BuildVisibility.coreZoneOnly`, the
  `StatValues` that are plain text, `StatValues.statusText`, and the reactors' meltdown and warmup figures.
- `StatTexts.spec` holds them to `stattexts.json`: the stats of all 681 contents Java has, in order, and the text of the
  2,600 values that are plain text. An empty bundle answers `???key???`, so no upstream text is in it. Its `WAITS` list
  names what another lane's file still lacks; one that lands is compared from then on, and its line can go.

`lane/power-04-explosions`, a generator's explosion (`PowerGenerator.onExplosion`) but its fireballs:

- 13 more worlds in `powerworld.json`: each reactor's explosion on its own (damage, fires, puddles, boulders), then
  meltdowns, a flux reactor's instability, a neoplasia reactor bursting and chains of them.
- The 8 where something is destroyed match Java up to `Building.onDestroyed`, which waits for the world lane
  (`PowerWorld.spec`'s `waiting`). With a throwaway `onDestroyed` in a scratch copy, 6 matched to the end; the other 2
  reach `Bullets.fireball`, for burning arkycite.

## Conventions and decisions

- The building classes follow "A block's building class" in [ENTITY_COMPONENTS.md](../ENTITY_COMPONENTS.md), from the
  world lane's `lane/world-01-building`, which this branch contains.
- A field that shares its name with a method takes the `Field` suffix, as CLAUDE.md says: `warmupField`, `heatField`,
  `totalProgressField`, `sideHeatField`.
- `Block.init` turns off the buffer of a consumer that gives no power, so `PowerGraph.distributePower`'s buffered branch
  only runs on a graph a test builds by hand. `PowerGraph.spec` holds it.
- The core only runs on the server, so upstream's `net.client()` checks are left out, and `headless` ones that redraw the
  minimap are the view's.
- Specs share a process in CI (`lune run tests/run --jobs 4`): run that before a slice's last push, since each spec alone
  hides what one leaves behind. A class that listens to events (`BlockIndexer`, `World`, `Logic`) is made inside
  `tools/listeners.luau`'s `capture`, and listens only while the replay or the harness runs.

## Next

1. The `reactor-*` scenarios, and `PowerWorld.spec`'s `waiting` list, as what they wait for lands (below).
2. `StatValues`' other displays (items, liquids, ammo, weapons...), once the scene's elements are there.
3. The pending `power-*` and `sandbox-power` scenarios, as what they wait for lands (below).
4. The blocks' rendering, once `view` has `Drawf`, the drawers and `Block.load`.

## Needs

- **distribution**: `PowerSource`'s and `PowerVoid`'s buildings (`power-beam`, `sandbox-power`), `ItemSource`'s
  (`power-node`) and `LiquidSource`'s (`power-generators`, `reactor-flux`, `reactor-impact`, `reactor-neoplasia`).
- **defense**: `Wall`'s building (`reactor-thorium`).
- **world**: `Building.onDestroyed` and `splashLiquid`, now that `Damage` and `Puddles` are in (`power-links`, and every
  world where a power block is destroyed).
- **bullets**: the bullet entity, for `Bullets.fireball.createNet` (`explosionFireballs`).
- **pathfinding**: `Vars.init` making `Vars.indexer`. Until then a spec or harness sets it, or nodes find no links.
- **arc** and **ui**: tables, images and bars, for the stats' displays and the blocks' bars.
- Stat text any lane can port now, in its own files (`StatTexts.spec`'s `WAITS`): **world**, `Block.setStats`' "none"
  line; **distribution**, `Junction`'s capacity and `MassDriver`'s reload; **defense**, `ShockMine`'s damage; **payloads**,
  `RepairTurret`'s booster; **units**, `UnitType`'s leg splash, `getRequirements` (it returns nothing, though the unit
  factories are ported) and what it reads of its sample's class (`Payloadc`, `WaterMovec`).
- **production**: `Pump.setStats` rounds `60 * pumpAmount * size * size` once, and Java rounds each step: an impulse pump
  shows 118.8 where Java shows 118.799.
- **view**: `Drawf`, the drawers and `Block.load`, for the blocks' rendering.

## Open problems

None.
