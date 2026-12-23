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

**Not proven yet.** Only the links, the configs and `canPlaceOn` have a spec. The buildings' updates are translated line
by line, but nothing has run them against Java: that needs the world lane's `Building` base (see Needs).

## Conventions and decisions

- An inner building class is a field of its block's module under its Java name. Its metatable is its parent class.
  `X.new()` is `Building.new()` with `X` as its metatable, then `X.construct(self)` sets the fields (and calls the
  parent's). What Java reads off the enclosing block is `self.block`.
- A field that shares its name with a method takes the `Field` suffix, as CLAUDE.md says: `warmupField`, `heatField`,
  `totalProgressField`, `sideHeatField`.
- The core only runs on the server, so upstream's `net.client()` checks are left out, and `headless` ones that redraw the
  minimap are the view's.

## Next

1. `tools/extract/VectorsPower.java`: small headless worlds of power blocks, ticked in Java, into
   `data/upstream/vectors/power*.json`, and a spec that replays them here.
2. `ConsumeGeneratorTests` and `DirectConsumerTests` (upstream's `tests/.../power`), and `PowerTestFixture` on real
   blocks and tiles.
3. Reactor failures: `onExplosion`'s Damage, Fires, Puddles and `ConstructBlock.deconstructFinish`.
4. `world/meta`: `BuildVisibility`, the `localized` names, `Stats.statInfo` and `StatValues`' displays.

## Needs

- **world**: `Building`'s update, consumption, dump, proximity, `front`/`back`, `configure`, `kill` and `sense`, `Tile`'s
  `setBlock` and `nearby`, `Block.sumAttribute`, the link walks in `BuildingComp.getPowerConnections` and
  `powerGraphRemoved`, and how `Block.newBuilding` finds a block's inner class.
- **entities**: `Groups` (`lane/entities-01-base` has it in progress).
- **bullets**: Damage, Fires, Puddles, for the explosions.
- **arc** and **ui**: `Core.bundle`, tables and bars, for the stats' names and displays and the blocks' bars.
- **view**: Draw, for the blocks' rendering.

## Open problems

None.
