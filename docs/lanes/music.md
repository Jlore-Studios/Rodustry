# Lane: music

See [LANES.md](../LANES.md). Music that is there while somebody plays for ten minutes. [sounds.md](sounds.md) has the pack and the engine.

## Slices

1. `lane/music-01-always`: the option `music` of `Server.start` (docs/API.md, "Music"), and the loading screen's music.
   - `SoundControl.always`, which the client sets if the place says `"always"`: `goOn` is a frame of such a world. Without it `SoundControl` is upstream's, call by
     call (`Audio.spec`).
   - `roblox/client/audio/Opening`: the main menu's track from the loading screen's first frames. `SoundControl.goesOnWith` takes the same Music over, so there is one Sound.
   - `SoundEngine` ends a voice that Roblox refuses (`Speakers.refused`, `ContentProvider:GetAssetFetchStatus`), and doesn't ask for it again for a minute.
   - A client that is a backdrop kept its settings, a volume of 0 among them, as the player's, if its place had a `store`. Now it keeps nothing.

   - `MusicAlways.spec` and `MusicMissing.spec` have it in a whole client at the tracks' real lengths, `Opening.spec` the loading screen's fade. Eight mutants of the new
     lines each fail one of them or `Backdrop.spec`.

## Found, so nobody has to look again

- By `ffmpeg`'s `loudnorm`, a world's tracks have -20.7 to -15.7 LUFS, a boss's -15.0 and -16.2, the menu's -23.1. Rodustry's own effects have about -27 to -32. So a world's track at
  full volume drowns them, and at half it is about as loud as the menu's.
- Upstream fades out the first track of a world that was entered while nothing played (`silenced` is false then). It hardly ever happens there. With `always` it
  would each time that a server's round begins, so there it is set.
- Upstream's track stays silent to its end if a player turns the music to 0 and up again. With `always` it fades in again.
- The defaults of the settings come with the interface. Before that `getInt("musicvol")` is 0, so the loading screen asks with 100 as the default.
- In frames longer than four ticks the game's clock is slow, and so the pauses are longer (`Time.delta`).

## Open

- Nobody has heard it on Roblox. Whether `GetAssetFetchStatus` tells of a sound that was refused is only seen there. If it doesn't, a world waits 20 seconds and takes another track.
