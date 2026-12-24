# Lane: sounds

See [LANES.md](../LANES.md). The music and the sounds, as far as their terms allow. The lane owns `tools/sounds` (but for
`tools/sounds/made`, which is the lane `effects`'), `roblox/client/audio` and `data/sounds`.

## Slices

1. `lane/sounds-01-terms`: whose each of upstream's 221 files is, in `data/sounds/terms.json`, and in words in `LICENSES.md`. 16 may be
   used. `tools/sounds/Terms.luau` reads the table, and `Terms.allowed` is the only way for a file of upstream's into a pack.

## Next

2. `tools/sounds`: packs the files that may be used and the made ones, and uploads them.
3. The credits, in the About screen.
4. The playing itself, against Java and with the real lengths.

## Found right, so nobody has to look again

- The music's history, read commit by commit with git: 15 of 16 files are Anuken's alone since the first of the present ones.
- No two of the 221 files hold the same audio.

## For a person

- `land.ogg` as it was until 2024 (Mindustry's a8aedbed13, 2022) was Anuken's alone. Leo-MathGuy attached the LMMS project of his own to
  pull request 10330: whoever opens it sees which samples it uses.
- Roblox's two pages disagree on how many audio files an account may upload in 30 days: `docs/audio/assets` says 2,000 if it is ID
  verified and 100 if not, `docs/cloud/guides/usage-assets` 100 and 10.
