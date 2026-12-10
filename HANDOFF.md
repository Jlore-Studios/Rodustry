# Handoff

Where the port stands. Every session reads this first and updates it before it stops.

## Done

- M0 bootstrap: the license and notices, the upstream pin (Mindustry v160.8, Arc 7445105cd2), the toolchain
  (`rokit.toml`, `tools/install-tools.sh`), the Lune test runner, the purity, header, upstream and API specs, CI
  (`.github/workflows/ci.yml`), and the demo place (`demo.project.json`).

## Next

1. M1: the license audit (`LICENSES.md`).
2. M2: the tracker (`tools/inventory`, `port/status.json`, `PORT_STATUS.md`, the `tracker` job), then the content
   extractor and the parity harness.

## Required checks

`main`'s branch protection should require these CI jobs: `format`, `lint`, `types`, `test`, `build`. Later milestones
add `tracker`, `content`, `parity` and `bench`. Add each to the protection once it exists.

## For the person

- The repository was created private. Switch it to public (Settings, General, Danger Zone, Change visibility) so
  GitHub's standard runners are free. Until then CI uses the organization's private-repo minutes.
- Once it's public, protect `main` with the required checks above, and allow auto-merge.

## Open problems

- None yet.
