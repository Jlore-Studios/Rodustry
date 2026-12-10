# Rodustry's public API

`src/api` is the only module code outside this repository may require. Rodustry-Official, the private game, reaches
the port through it and nowhere else, and never writes to a table it returns (tables it hands out are frozen).

It is built in milestone M15 ([PLAN.md](PLAN.md)). What it will offer:

- Worlds: create, load and save a world, and step it.
- Intents: apply a player's intent (validated, or rejected with a reason).
- Snapshots: per player, as a buffer codec with deltas, respecting fog of war.
- Events: a round result (placements, hexes held, wave reached), a player joining and leaving.
- Appearance: a skin id and a name-style id per unit, building and player, which the renderer reads.
- Content filter: which planets' content a world allows.
- Rule presets: Hex PvP, Tower Defense and the standard modes.
- Schematics: encode and decode Mindustry schematic strings.

## Today

| Field | What it is |
|---|---|
| `upstream` | The pinned upstream versions (`src/core/Upstream.luau`): `MINDUSTRY_TAG`, `MINDUSTRY_COMMIT`, `ARC_COMMIT` and their repos. |
