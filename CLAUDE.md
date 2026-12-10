# Rodustry: instructions for agents

Rodustry ports Mindustry (Java) to Luau for Roblox. This repository is public and GPL-3.0. [docs/PLAN.md](docs/PLAN.md)
is the plan: the ground rules and the milestones M0 to M17, in order. [HANDOFF.md](HANDOFF.md) says where the work
stands: read it first, and keep it current.

## Rules

1. **License.** Every Luau file starts with `--!strict` (other `--!` directives may follow), then its header.
   A file translated from upstream:
   `-- Rodustry: derived from Mindustry <upstream path> at v160.8 (GPL-3.0, Anuke and contributors).`
   `-- Translated to Luau by Jlore Studios, <YYYY-MM-DD>. Changes: <one line>.`
   An Arc file says `derived from Arc <path> at 7445105cd2 (Apache-2.0, Anuke and contributors).` instead.
   An original file: `-- Rodustry: original file (GPL-3.0).` `tests/Headers.spec.luau` enforces all of this.
   If the upstream file carries its own copyright notice (some Arc files do: libGDX's, TimSort's), copy that notice
   verbatim under these two lines. Never commit upstream source. It lives in `upstream/`, fetched by
   `tools/fetch-upstream.sh`. [LICENSES.md](LICENSES.md) says which upstream assets may be used. Sounds and music
   may not, until a person settles their terms.
2. **Purity.** `src/core`, `src/view`, `src/net` and `src/api` never touch Roblox, the clock or an unseeded random
   source. That means no `game`, `workspace`, `script`, `Instance`, `task`, `tick`, `time`, `os.time`, `os.clock`,
   `DateTime`, `wait`, `math.random` or `Random`. Randomness goes through the ported `Rand`, seeded from world state.
   Three checks enforce it: `tests/Purity.spec.luau`, selene's plain-Luau std, and luau-lsp's standard platform.
   The same seed and the same intents must give the same state hash.
3. **Translate, don't redesign.** Keep upstream's names and structure, one Luau module per Java class where
   practical, so a reader can diff a module against its Java file. Java semantics to watch:
   - `float` is 32-bit and Luau's numbers are doubles. Parity compares with tolerances.
   - Integer `/` and `%` truncate toward zero, where Luau's `//` and `%` floor. Use the `idiv` and `imod` helpers.
   - `int` wraps at 32 bits. Use the int32 helpers.
   - Java is 0-based. Keep 0-based indices in anything saved, sent or packed.
   - Never let behavior depend on `pairs()` order.
4. **Numbers.** Every rules number comes from upstream content (`data/upstream/`) or a named constant in a config
   module.
5. **Tests are the definition of done.** A milestone is done when its ported upstream tests, its specs and its parity
   scenarios pass in CI. Never skip, weaken or delete a test to get green.
6. **Requires** are relative strings (`require("./Mathf")`), which Lune and Roblox both resolve. In an `init.luau`,
   `./` means the folder's parent; use `@self/child` for the folder's own children. The Roblox layer may require by
   Instance when it reaches into `ReplicatedStorage`.
7. **Style.** `--!strict` everywhere. `--!native` on hot modules once a benchmark shows it helps. No per-tick table
   allocation in hot loops: use buffers. The pure layers take no third-party dependencies.

## Commands

```sh
sh tools/install-tools.sh && . tools/env.sh     # the pinned toolchain (rokit.toml) on PATH
sh tools/fetch-upstream.sh                       # Mindustry v160.8 and Arc into upstream/
lune run tests/run [Name ...]                    # the tests (CI: test)
stylua --check src roblox tests tools            # CI: format
selene src tests tools && (cd roblox && selene .)   # CI: lint
luau-lsp analyze --platform standard src         # CI: types, for the pure layers
rojo sourcemap demo.project.json -o sourcemap.json && luau-lsp analyze --platform roblox \
  --definitions=@roblox=.tools/globalTypes.d.luau --sourcemap sourcemap.json roblox   # CI: types, for roblox/
rojo build demo.project.json -o build/RodustryDemo.rbxl                                # CI: build
lune run tools/tracker check                     # CI: tracker (needs upstream/); `report` after editing port/status.json
```

In a cloud container, `cd roblox && selene .` can fail: selene downloads Roblox's API dump with its own TLS roots,
and a container's proxy certificate isn't among them. CI's runners have no such proxy, so CI runs that lint.

## The tracker

`port/status.json` lists every in-scope upstream file (Mindustry's `core/src/mindustry`, Arc's `arc-core/src/arc`) with
a status: `todo`, `ported` (with `luau`), `tested` (with `luau` and `tests`), `replaced` (with `by`) or `skip` (with
one of the reasons in `tools/tracker/lib.luau`). When you port a file, set its entry in the same change, then run
`lune run tools/tracker report` to regenerate `PORT_STATUS.md`. Part 1 is done when nothing is `todo`.

## Working

- One milestone, or one slice of one, per pull request into `main`. Merge only when every check is green. Turn on
  auto-merge once it's ready.
- Commit each step as it goes green. Push at checkpoints: a cloud container's unpushed work dies with it.
- Before you stop, or when the usage limit is near: finish the step in hand, push, and update HANDOFF.md (what's
  done, what's next, open problems).
- Ask the person only for: a license question the audit (M1) can't settle, a blocked network host, repository
  settings, or a Hex PvP or Tower Defense design choice docs/PLAN.md doesn't make.
