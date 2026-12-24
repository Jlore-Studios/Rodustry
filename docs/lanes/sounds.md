# Lane: sounds

See [LANES.md](../LANES.md). The music and the sounds, as far as their terms allow. The lane owns `tools/sounds` (but for
`tools/sounds/made`, which is the lane `effects`'), `roblox/client/audio` and `data/sounds`.

## Slices

1. `lane/sounds-01-terms`: whose each of upstream's 221 files is, in `data/sounds/terms.json`, and in words in `LICENSES.md`. 16 may be
   used. `tools/sounds/Terms.luau` reads the table, and `Terms.allowed` is the only way for a file of upstream's into a pack.
2. `lane/sounds-02-pack`: the way into a place.
   - `lune run tools/sounds pack` makes `build/sounds/pack`, with a page to listen to. With a key and `user <id>` or `group <id>` it uploads,
     and writes `build/RodustrySounds.luau`, a line for each sound: name, asset, second it begins at, length, whose.
   - The effects go into one file for each folder of theirs, so that a changed sound costs one upload. 0.5 s are between two. One that
     goes round has itself around it in place of silence. Which those are, the samples say: a sound that ends is at 0 by then (all 90
     of the effects lane's that end are, and its 11 loops are at 900 and more of 32767).
   - `SoundPack` calls a part of a file `<asset> <from> <to>`, and `Speakers` makes it the Sound's `PlaybackRegion` and `LoopRegion`.
   - `Sound`, not `AudioPlayer`: Speakers already used it, and its page describes the regions the same way.
3. `lane/sounds-03-credits`: `SoundPack.credits`, which the About screen shows under the rest (`Notices.heard`). Without a pack it says nothing.

## Next

4. The playing itself, against Java and with the real lengths.

## Found right, so nobody has to look again

- The music's history, read commit by commit with git: 15 of 16 files are Anuken's alone since the first of the present ones.
- A text too long for a phone's screen scrolls in any dialog already (`Fitting`), so the About screen needs no pane of its own.
- No two of the 221 files hold the same audio.

## For a person

- `land.ogg` as it was until 2024 (Mindustry's a8aedbed13, 2022) was Anuken's alone. Leo-MathGuy attached the LMMS project of his own to
  pull request 10330: whoever opens it sees which samples it uses.
- Whether Roblox keeps the seconds of a file when it makes it into its own format is only seen in Studio (the steps are in the pull
  request of slice 2).
- Roblox's two pages disagree on how many audio files an account may upload in 30 days: `docs/audio/assets` says 2,000 if it is ID
  verified and 100 if not, `docs/cloud/guides/usage-assets` 100 and 10.
