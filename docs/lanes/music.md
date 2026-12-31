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

2. `lane/music-02-lighter`: the specs of it are lighter, and what they shared their process with.
   - A client of a spec stayed in memory after its test, up to 90 MB each: by the icons of `Fonts`, by the content's icons, whose page is the client's font, and by the
     tooltips' manager. `clients.playing` lets go of them, for every spec with a whole client, and `ClientGone.spec` holds it.
   - `tools/memory/heap` gave up over some 3 GB: there the garbage of one cycle is more than 2 GB. Its end goes by what was in use before, and is 8 GB at most.
   - A loading screen that a spec holds back waited a tenth of a second or more for each frame, by the machine's clock.

3. `lane/music-03-everywhere`: no silence but the player's own, on the order of the game's owner. The pause of 20 seconds between two tracks, which slice 1
   had, is gone by it.
   - `roblox/first` begins the menu's track, before the rest of the place is there. `audio/First` is how the client gets that Sound: `Speakers.start` takes it over instead of
     making one, so it neither stops nor begins again. How loud it is, `First.told` says as the player's files come (`Asking`), and the teleport setting before that.
   - With `always` nothing that plays ends before what follows has loaded: `SoundControl.goOn` in a world, `play` in the menu. `Speakers.prepare` has Roblox load a track that
     doesn't play yet. A world's next is chosen 30 seconds before the end, its first one on the loading screen (`beginAhead`). If nothing new comes, the last one plays again.
   - `SoundEngine` ends a music's voice that Roblox has stopped before its time, after half a second, so another begins.
   - `MusicWhole.spec` counts the silent seconds of a whole visit where each track takes three seconds to come. Without the 30 seconds ahead nothing is silent, for the last
     track plays again, but each plays twice: so the spec also wants another track after each, and after one that is refused or never comes.
   - `First.into`: if the player's file didn't arrive, the music is as loud as in the place before, for `Opening` and the game too, whose own setting would be 100.

4. `lane/music-04-loops`: what hums costs less in a large base. `src/core/audio/Hums.luau`, whose header says how, does the passes of `SoundControl`'s ambient thread on a
   client (`AudioThread.CELL`, which its entry script sets; without that all is upstream's).
   - `AudioThread` asked 250 sources in every frame, belts among them, and a pass over a base with 3,262 of them took 13 frames. Now each says what it does by turns, and those
     beyond 20 tiles are heard a cell of eight tiles at a time. A base with less than some 60 near and 60 farther off is asked in every pass, as before.
   - The factory of `tools/factories`, the whole client, interpreted, both by turns in one process: `updateLoops` takes 0.33 ms a frame for 1.14 with the player still, and
     0.40 for 1.19 with a camera that moves. 0.1 to 0.15 of either is what each sound that plays takes in a frame, which is as it was.
   - Held to a whole pass at the same moment and glided as `updateLoops` does: drills and belts within 0.004 on average. Mixers and kilns, which start and stop every
     second, within 0.04, and the old way was as late with them, by its 13 frames. `Hums.spec` has a flight across a factory within half a decibel.

## What plays, state by state (music = "always")

| State | Before | Now |
|---|---|---|
| Roblox's own loading screen | Nothing | Nothing: no script runs yet |
| The place loads, the server starts | Nothing, some 9 seconds | The menu's track, from when Roblox has loaded it |
| The game's loading screen | The menu's track, once loaded | The same Sound goes on |
| The main menu, and its pages | The menu's | The same |
| The planets, from the menu | The menu's fades out, silence while the launch's loads | The menu's until the launch's is there |
| A world's first seconds | The menu's fades out, a second, silence while the next loads | The menu's until the world's is there. That loads since the loading screen |
| Between two tracks | 20 seconds, and the loading | At once |
| Pause, settings, research, planets, database | What plays goes on | The same |
| Another sector, a lost or won round, Start Again | It fades out, silence until the next world's track has loaded | It goes on until that is there |
| A boss's wave | What plays fades out, silence while the boss's loads | What plays goes on until the boss's is there |
| A track is late or refused | Up to 20 seconds each | Another one is asked for while the last one plays, or plays again |
| The music at 0, and up again | It fades in | The same. If it ended meanwhile the next one loads first |
| A phone's call, the app in the background | Silence until the track's end by the game's clock | Another track after half a second, if Roblox doesn't go on with it by itself |
| A map or a round with `disableMusic` | None | None: the map's choice |

## To play in Studio, and on a phone

Give this LocalScript to `ReplicatedFirst` of a trial place. It writes a line for each second without music, and the count when `workspace:SetAttribute("MusicTold", true)` is set.
What is longer than 40 seconds counts as music.

```lua
local SoundService = game:GetService("SoundService")
local began, seconds, silent = os.clock(), 0, 0
local function heard(sound)
	if not sound.IsPlaying or not sound.IsLoaded or sound.TimeLength < 40 then
		return nil
	end
	local volume, group, chain = sound.Volume, sound.SoundGroup, sound.SoundId
	while group ~= nil do
		volume *= group.Volume
		chain ..= ` > {group.Name} {group.Volume}`
		group = if group.Parent:IsA("SoundGroup") then group.Parent else nil
	end
	return if volume > 0.02 then `{chain}, {volume} in all` else nil
end
local function heardPlayer(player)
	if not player.IsPlaying or not player.IsReady or player.TimeLength < 40 then
		return nil
	end
	local fader = player.Parent:FindFirstChildOfClass("AudioFader")
	local volume = player.Volume * (if fader ~= nil then fader.Volume else 1)
	return if volume > 0.02 then `{player.Asset} > {if fader ~= nil then fader.Name else "no fader"}, {volume} in all` else nil
end
workspace:GetAttributeChangedSignal("MusicTold"):Connect(function()
	print(`music: {silent} of {seconds} seconds silent`)
end)
local last = nil
while true do
	local now = nil
	for _, child in SoundService:GetDescendants() do
		if child:IsA("Sound") then
			now = now or heard(child)
		elseif child:IsA("AudioPlayer") then
			now = now or heardPlayer(child)
		end
	end
	seconds += 1
	if now == nil then
		silent += 1
		print(`music: SILENT at {math.floor(os.clock() - began)} s`)
	elseif now ~= last then
		print(`music: {math.floor(os.clock() - began)} s, {now}`)
	end
	last = now
	task.wait(1)
end
```

1. Join: music within a second or two of the dark screen, without a second beginning as the loading screen, and then the world, comes.
2. The first minute of a level, then a whole track to its end: the next one begins within a second.
3. Pause, settings, research, the planets and the database, ten seconds each.
4. Launch to another sector, lose one, and Start Again: what plays goes on, then the new world's.
5. A wave with a boss: 8 to 15 seconds after it began what plays fades out, and the boss's begins.
6. The music at 0, half a minute, and up again. At 0 leave and come back: nothing is heard, but for the first seconds if you come from outside.
7. On a phone: the home button, half a minute, and back. Then a call or another app's sound.
8. Shots, alarms and a wave's horn beside the loudest track (`game9`) with the settings as they come: are they heard?

## Found, so nobody has to look again

- `IntSet.findNextIndex` isn't the sounds'. A set's table never gets smaller, and `each` goes through all of it: one that had 40,000 keys once has 65,536 slots, and takes 8 ms
  here while it is empty. `MinimapRenderer.updates` is gone through like that in every second frame.
- Some tracks have silence in them, under -45 dB: `game2` 5.7 seconds at its end, `game1` 3.5, `menu` 1 at its beginning and 1.9 at its end (so 3 each time that it goes round), `game3`,
  `game4` and `boss2` 1.5. The pack's lines can leave it out (docs/API.md, "Music").

- Luau's `debug` can't list what a closure holds. What kept a client was found with a weak table of its parts, by stopping its launch at one step after another.
- The first client of a process still stays, once.

- By `ffmpeg`'s `loudnorm`, a world's tracks have -20.7 to -15.7 LUFS, a boss's -15.0 and -16.2, the menu's -23.1. Rodustry's own effects have about -27 to -32. So a world's track at
  full volume drowns them, and at half it is about as loud as the menu's.
- Upstream fades out the first track of a world that was entered while nothing played (`silenced` is false then). It hardly ever happens there. With `always` it
  would each time that a server's round begins, so there it is set.
- Upstream's track stays silent to its end if a player turns the music to 0 and up again. With `always` it fades in again.
- The defaults of the settings come with the interface. Before that `getInt("musicvol")` is 0, so the loading screen asks with 100 as the default.
- In frames longer than four ticks the game's clock is slow, and so the fades are longer (`Time.delta`).
- In Studio, before slice 3: 9 silent seconds as the place loaded, 20 after each track, and none by a dialog, a launch or a lost sector (377 seconds, 2026-12-30).

## Open

- Nobody has heard slice 3 on Roblox. What only that can show: how long the menu's track takes to load there, what a phone does in the background, and whether `GetAssetFetchStatus` tells of a sound that was refused. If it doesn't, another track is chosen after 20 seconds, while the last one plays.
- Between two places of an experience Roblox stops all sounds. Nothing can play from then until the next place's `RodustryFirst` runs.
