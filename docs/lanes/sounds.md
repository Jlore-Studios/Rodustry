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
     goes round has itself around it in place of silence. Which those are, `tools/sounds/made/Sounds.luau` says. (Until slice 4 the
     last samples said it, and of 204 sounds took one loop, `wind2`, for one that ends.)
   - `SoundPack` calls a part of a file `<asset> <from> <to>`, and `Speakers` makes it the Sound's `PlaybackRegion` and `LoopRegion`.
   - `Sound`, not `AudioPlayer`: Speakers already used it, and its page describes the regions the same way.
3. `lane/sounds-03-credits`: `SoundPack.credits`, which the About screen shows under the rest (`Notices.heard`). Without a pack it says nothing.

4. `lane/sounds-04-playing`: the playing itself, by a whole client with the real lengths (`tests/roblox/SoundPlay.spec.luau`), and
   three faults.
   - A track whose file came late lost its end. Now a voice begins when its Sound has loaded (`Speakers.ready`).
   - The healing beam of a unit out of view was heard in one frame of 24 (`FarUnits`, on a client in a server's game).
   - A sound's group let nothing important go for something less important. Arc's library does.

## What Arc's library does

Its code isn't in the fetched trees, but the library is: `upstream/arc/natives/natives-desktop/libs/libarc64.so`. A small Java class in the
package `arc.audio`, compiled with `Soloud.java` and `ArcRuntimeException.java`, can call it. It wants a sound device: a file with
`pcm.!default { type null }` and `ctl.!default { type null }`, named in `ALSA_CONFIG_PATH`, is one. Time runs some 2,000 times too fast on it,
and stands still after `Soloud.pauseDevice()`.

- A group (`maxConcurrent`): the oldest goes, whatever its priority and that of the one that comes. The most and the
  `minConcurrentInterrupt` are those of the one that comes. A protected one stays, and if none may go, the new one gets the voice 0.
  Two buses don't make two groups. One goes at most, also if the most was lowered meanwhile.
- All voices: 98, and the two buses. The oldest of the lowest priority goes, if that isn't above the new one's. How loud it is
  and `minConcurrentInterrupt` count for nothing, and a protected one stays.
- A bus that stops takes its voices with it and no other bus. One that is stopped takes no sound (voice 0).
- `pauseAll(false)` lets go what was paused by itself, too.

Ours has 48 voices (`SoundEngine.MOST_VOICES`). With every sound of the game there, 120 units before a base ask for 66 at once in
their worst moment: 15 seconds of it cut 213 of 1,583 sounds off early and left out 56. With the pack as it is the coordinator
counted 25 at most in Studio, in a battle of 120 units, so 48 is enough today. More is one number, once somebody has tried it on a phone.

## Found right, so nobody has to look again

- The music's history, read commit by commit with git: 15 of 16 files are Anuken's alone since the first of the present ones.
- A text too long for a phone's screen scrolls in any dialog already (`Fitting`), so the About screen needs no pane of its own.
- No two of the 221 files hold the same audio.
- `SoundControl`, `Sound`, `Music`, `AudioBus` and `SoundLoop` against their Java files, line by line, and `Audio.spec` holds them to
  Java's calls step by step.
- In a whole client: the menu's track goes round, the planet screen's and a world's fade in and out in two seconds, a world's
  first comes after three minutes and ends with its file, and none comes twice in a row. The volumes are heard at once and
  are there on the next visit. A drill's loop is as loud and as far to a side as `Sound.calcFalloff` has it, is quiet far away and
  in a pause, and ends with the drill.
- `music/land` isn't in a pack, so a landing has no music. Nothing waits for it.
- Buildings that rest are as loud as ones that don't: what `ambientVolume` and `shouldAmbientSound` read is held to upstream's by
  `tools/bases --check`, and a turret doesn't rest while its loop sounds. Those far from the view (`FarBuildings`) have none that
  play a loop by themselves: theirs are the ambient ones, which `SoundControl` asks for.
- With all 204 effects of the effects lane the pack is 24 files. `loops.wav` is the largest, 19.0 of the 20 MB that Roblox takes; what
  is more goes into a second one.
- In Studio (the coordinator, with the pack as local files): each sound stays within its part of the file, checked in every frame for
  40 s, the console is clean, and the sounds take 4.5 MB in that battle.

## Not this lane's

- Below 15 frames a second the game's clock is slower than the world's: `Time.updateGlobal` adds the capped `Time.delta`
  where Java adds the frame's real length. `Time.millis` goes by it, so there a world's music comes later than after three
  minutes. `Time.luau` says that it is meant so.

## For a person

- `land.ogg` as it was until 2024 (Mindustry's a8aedbed13, 2022) was Anuken's alone. Leo-MathGuy attached the LMMS project of his own to
  pull request 10330: whoever opens it sees which samples it uses.
- Nobody has uploaded a pack yet, nor heard one. Whether Roblox keeps the seconds of a file when it makes it into its own format
  is only seen after an upload (the steps are in the pull request of slice 2).
- Roblox's two pages disagree on how many audio files an account may upload in 30 days: `docs/audio/assets` says 2,000 if it is ID
  verified and 100 if not, `docs/cloud/guides/usage-assets` 100 and 10.
