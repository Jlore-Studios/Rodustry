# Parity

Rodustry's proof that the port plays like Mindustry (docs/PLAN.md, M2). Each scenario here runs twice: in real
Mindustry v160.8, headless (`tools/parity/ParityRun.java`), and in the Luau port (`tools/parity/lib.luau`). Each run
writes a digest, a few numbers sampled every so many ticks, and the two digests must agree.

```text
parity/
  scenarios/<name>.json   what to run
  expected/<name>.json    Java's digest of it (generated: never edit by hand)
  tolerances.json         how far each metric may drift
```

## Running

```sh
lune run tests/run Parity          # the port against the committed Java digests (CI: test)
lune run tools/parity check        # the same, scenario by scenario, with each difference listed
lune run tools/parity luau <name>  # the port's digest of one scenario
sh tools/parity/run.sh             # regenerate expected/ in real Mindustry, then check (CI: parity)
```

`run.sh` needs `upstream/` (`sh tools/fetch-upstream.sh`) and JDK 21. CI's `parity` job runs it and fails if
`expected/` changed, so a committed digest can't go stale.

## A scenario

```json
{
  "about": "What it shows, in a sentence or two.",
  "map": {"width": 32, "height": 32, "floor": "stone"},
  "rules": {"waves": true, "waveSpacing": 120, "canGameOver": false},
  "ticks": 600,
  "sample": 30,
  "metrics": ["wave", "wavetime", "updateId"],
  "tolerances": {"wavetime": {"abs": 0.01}}
}
```

- `map`: a generated map, every tile the named floor. Later milestones add blocks, units and the built-in maps.
- `rules`: fields of `Rules`, booleans and numbers. Unset fields keep upstream's defaults.
- `ticks`: how many updates to run. Each update is one `logic.update()` with `Time.delta` fixed at 1, starting from
  game time 0.
- `sample`: a digest every this many ticks, plus one at tick 0, right after `logic.play()`.
- `metrics`: what each digest holds. `wave`, `wavetime`, `enemies`, `updateId`, `gameOver` and `time` (game time).
  The Java side also has `units`, `buildings` and `bullets`, which the port gains with its entity groups.
- `tolerances` (optional): per-metric overrides of `tolerances.json`.

## Tolerances

A metric passes when `|luau - java| <= abs + rel * |java|`. A metric that `tolerances.json` doesn't list must match
exactly, so counts match exactly unless a scenario says otherwise. Java's floats are 32-bit and Luau's numbers are
doubles. The port rounds to 32 bits where upstream's float arithmetic shows (`src/core/java/Num.luau`), and the
tolerances absorb the rest.

## Adding one

1. Write `scenarios/<name>.json`.
2. `sh tools/parity/run.sh` writes `expected/<name>.json` from Java and checks the port against it.
3. If the port can't run it yet, `lib.run` names what's missing (a metric, a rule, a map feature) instead of
   passing. Port that first, or leave the scenario for the milestone that does.
