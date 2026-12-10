# Handoff

Where the port stands. Every session reads this first and updates it before it stops.

## Done

- M0 bootstrap: the license and notices, the upstream pin (Mindustry v160.8, Arc 7445105cd2), the toolchain
  (`rokit.toml`, `tools/install-tools.sh`), the Lune test runner, the purity, header, upstream and API specs, CI
  (`.github/workflows/ci.yml`), and the demo place (`demo.project.json`).

- M1 license audit: `LICENSES.md`. Code: Mindustry GPL-3.0, Arc Apache-2.0 (some Arc files carry their own notices,
  which derived files keep). Sprites, maps and translations: usable under GPL-3.0. **Sounds and music: unclear**
  (third-party freesound.org and OpenGameArt material, no per-file terms, no composer credits), so they stay out of
  every manifest until a person settles them. The main UI font and some icon glyphs are third-party too, but the Roblox
  UI doesn't need them.

## Next

1. M2: the tracker (`tools/inventory`, `port/status.json`, `PORT_STATUS.md`, the `tracker` job), then the content
   extractor and the parity harness.

## Required checks

`main`'s branch protection should require these CI jobs: `format`, `lint`, `types`, `test`, `build`. Later milestones
add `tracker`, `content`, `parity` and `bench`. Add each to the protection once it exists.

## For the person

- The repository was created private. Switch it to public (Settings, General, Danger Zone, Change visibility) so
  GitHub's standard runners are free. Until then CI uses the organization's private-repo minutes.
- Once it's public, protect `main` with the required checks above, and allow auto-merge.

## Open problems

- Sounds and music terms (LICENSES.md, What follows): a person asks Anuke, or decides to replace them. This blocks
  nothing until Part 3 ships assets.
