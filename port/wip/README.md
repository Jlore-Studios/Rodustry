# Unfinished work from stopped subagents

These patches are work two subagents had under way in their own worktrees when they were stopped. **Nobody has
reviewed or checked them.** No formatter, lint, type check, test or tracker run has passed on them. They are here so
the work isn't lost with the container. Take what helps, check it like new work, and delete each patch once its
content is on `main` or thrown away.

| Patch | Base | What it holds |
| --- | --- | --- |
| `block-wip.patch` | `8525d59` | `Block` (about 1,400 lines, partial) and the environment blocks (`Floor`, `StaticWall`, `OreBlock`, `Prop`, `TreeBlock` and the rest), the meta classes (`Attribute`, `BlockFlag`, `BlockGroup`, `BuildVisibility`, `Env`), `Attributes`, `CacheLayer`, `BuildingCacheLayer`, `Layer`, `Category`, `TargetPriority`, a `UI` stand-in, `content/Blocks`, a second `Pal`, a second `ItemStack`, and edits to `Vars`, `Rules` and `ContentLoader`. |
| `modules-wip.patch` | `8525d59` | `ItemStack` (the whole class) and `BlockModule`. |

## Applying one

```sh
git switch -c wip-block            # or work in a worktree: git worktree add ../rodustry-wt/block -b wt/block
git apply --3way port/wip/modules-wip.patch
git apply --3way port/wip/block-wip.patch
```

`modules-wip.patch` applies cleanly to `main` at the time of writing. `block-wip.patch` conflicts on three files.
Resolve them this way:

- `src/core/graphics/Pal.luau`: keep `main`'s (generated from Pal.java, held to `team.json`). Drop the patch's copy.
- `src/core/type/ItemStack.luau`: keep `modules-wip.patch`'s. The block patch's is a smaller copy.
- `src/core/game/Rules.luau` and `src/core/core/ContentLoader.luau`: `main` has since added `defaultTeam`,
  `waveTeam`, the MODULES registry, and the `UnitCommand`, `UnitStance` and `Weathers` loads. Keep all of it and add
  the patch's lines by hand.
- Each new content class gets a line in `ContentData`'s MODULES registry (sorted by Java class name), not an `if`
  chain. The block patch predates the registry.

Then run every check in `docs/HANDOFF_PROMPT_PART1.md` (The validation loop), set each file's tracker entry, and
shrink `port/content-pending.json` where the content check now passes.
