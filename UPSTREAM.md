# Upstream

Rodustry ports one pinned version of each upstream. [`tools/upstream.env`](tools/upstream.env) holds the pins,
[`tools/fetch-upstream.sh`](tools/fetch-upstream.sh) fetches them into `upstream/` (never committed), and
[`src/core/Upstream.luau`](src/core/Upstream.luau) mirrors them (a test holds the two together).

| Upstream | Version | Commit | License |
|---|---|---|---|
| [Mindustry](https://github.com/Anuken/Mindustry) | `v160.8` ("v8 Build 160.8", GitHub's latest release on 2026-12-10) | `19a0f40d44514f4802a8b79770456e7e32e34da0` | GPL-3.0 |
| [Arc](https://github.com/Anuken/Arc) | the commit Mindustry v160.8 builds with (`archash` in its `gradle.properties`) | `7445105cd2683daf5b9ac7033ebb07265d3e814d` | Apache-2.0 |

Why v160.8: it is the newest release GitHub marks as Latest. Its v160 notes call it the last feature release of v8,
with only bug fixes after it, so the port's target holds still while the work runs.

Moving the pin is a deliberate change of its own: update `tools/upstream.env` and `src/core/Upstream.luau`, rerun
the extractor and the tracker (docs/PLAN.md, M2), and port what changed.
