# Lane: world

See [LANES.md](../LANES.md). The rules for a block's building class are in
[ENTITY_COMPONENTS.md](../ENTITY_COMPONENTS.md).

## Done

- Slice 1 (`lane/world-01-building`): how a block's building class is defined and made (`buildClass`, `construct`,
  `Building.instanceOf`, `BuildClasses`), `timerField`, and calls that reach a subclass's override in the methods
  BuildingComp already had.

## Next

1. Building's behavior (`BuildingComp.java` whole): update, consumption, proximity, items, liquids, power links, damage,
   heal, team changes, logic access. With it, the events, `Rules` fields and local `Call` it needs.
2. Tile and World through a loaded `Vars.world`, and the writes `Build.beginPlace` and `beginBreak` stop at.
3. `ConstructBlock.ConstructBuild`, `constructFinish`, `deconstructFinish`, `constructed`; `BuildingTetherComp`; the
   rest of the `world/blocks` root files.

## Needs

- `entities`: `Groups.build` and entity ids (on `lane/entities-01-base`).
- `pathfinding`: BlockIndexer and Pathfinder. `bullets`: Damage, Puddles, Fires, Units. `game`: FogControl.

## Open problems

- `Building.update` still chains HealthComp's. The generated class runs BuildingComp's alone; slice 2 replaces it.
