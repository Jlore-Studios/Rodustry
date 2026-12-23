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

- `tools/extract/VectorsPower.java`: 17 small headless worlds of power blocks run in Java, tick by tick, into
  `data/upstream/vectors/powerworld.json`, and `BuildVisibility`'s answers in every state into `buildvisibility.json`.
- `BuildVisibility`, all but the block indexer.
- In the shared content code: a content-built block's configs run (they had lost their handlers to the dump's markers),
  and so do its consumers' multipliers.

`lane/power-02-proofs`, pushed as work in progress, no pull request yet. It holds the replay of `powerworld.json`
(`tests/powerreplay.luau`, now 20 worlds), upstream's `ConsumeGeneratorTests` and `DirectConsumerTests`, and
`PowerTestFixture` on real blocks. On the branch they run on `tests/powershim.luau`, a throwaway stand-in for the
Building base, over `lane/payloads-01-buildings` for `Groups`.

**On the real base, too:** in a scratch merge of `lane/world-02-building-behavior` (5b5cf47), `lane/bullets-01-status`,
`lane/pathfinding-02-indexer` (4893984) and this branch, all 20 worlds match Java bit for bit, with `Block.sumAttribute`
stubbed and `Vars.indexer` set by hand. `ConsumeGeneratorTests` pass there too. Those two branches were still work in
progress, so nothing of them is merged here.

## Conventions and decisions

- The building classes follow "A block's building class" in [ENTITY_COMPONENTS.md](../ENTITY_COMPONENTS.md), from the
  world lane's `lane/world-01-building`, which this branch contains.
- A field that shares its name with a method takes the `Field` suffix, as CLAUDE.md says: `warmupField`, `heatField`,
  `totalProgressField`, `sideHeatField`.
- The core only runs on the server, so upstream's `net.client()` checks are left out, and `headless` ones that redraw the
  minimap are the view's.

## Next

1. When the four branches above pass their checks: merge them into `lane/power-02-proofs`. The `game` lane has the whole
   of `GameState`, `Rules` and `Attribute`: take its side of every conflict there. Then delete `tests/powershim.luau`,
   `tests/PW.spec.luau` and `tests/PT.spec.luau`, make the replay `tests/core/world/blocks/power/PowerWorld.spec.luau`,
   and set the tracker entries.
2. Reactor failures: `onExplosion`'s Damage, Fires, Puddles and `ConstructBlock.deconstructFinish`.
3. The blocks' rendering, once `view` has `Drawf`, the drawers and `Block.load`.
4. `world/meta`: the `localized` names, `Stats.statInfo` and `StatValues`' displays.

## Needs

- **world** (its slice 2): the Building base, `Tile` and `World` (`lane/world-02-building-behavior`, in progress), and
  `Block.sumAttribute`, for `ThermalGenerator`.
- **entities**: `Groups` (`lane/entities-01-base`).
- **bullets**: a headless `Effect.at` (`lane/bullets-01-status`), and Damage, Fires, Puddles, for the explosions.
- **pathfinding**: `Vars.indexer` (`lane/pathfinding-02-indexer`), which fills the building trees that nodes search for
  links, and answers `BuildVisibility.coreZoneOnly`.
- **production**: `GenericCrafterBuild`, for `DirectConsumerTests`.
- **arc** and **ui**: `Core.bundle`, tables and bars, for the stats' names and displays and the blocks' bars.
- **view**: `Drawf`, the drawers and `Block.load`, for the blocks' rendering.

## Open problems

None.
