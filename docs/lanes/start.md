# Lane: start

The time before one plays, and the change from one world to the next. Before it: [arrive.md](arrive.md), whose tools and tables this goes on
from. The lane owns `roblox/first`, `tools/arrive`, and of `roblox/client` the entry script, `Launcher`, `Arriving`, `Interface`, `Breaks`, `Later`,
`Files`, `Spreading`, `Foresight`, `Ahead` and `Modules`.

The aim: no frame of ours above 25 ms from the first one on, and half the time from joining to the first picture.

## Measuring

```sh
STRAIGHT=1 MODE=campaign SECTOR=serpulo-170 sh tools/arrive/run.sh tools/arrive/straight.txt
EACH=5 STRAIGHT=1 MODE=campaign SECTOR=serpulo-170 sh tools/arrive/run.sh tools/arrive/straight.txt    # each piece of 5 ms or more, in order
lune run tools/arrive/modules          # writes roblox/client/Modules.luau
lune run tools/arrive/modules times    # what the modules' own code takes
```

`EACH` lists every module and every function of at least so many ms in the order they come, with "a frame ends" where the client waits. The
profiler makes all of it half as long again, so the lengths of frames are read from a run without it.

**What the tool doesn't see.** The specs' stand-in for a client has loaded some 720 of the client's 1,346 modules for itself before the client begins, and
a real one loads them too. `tools/arrive/modules times` has them all: 200 ms of their own code in this container, to which Roblox adds unpacking them.

## The start, piece by piece

groundZero, straight into the world, interpreted, on `main` of 2026-12-30, all that takes over 5 ms, in the order it comes. Milliseconds under the profiler,
so by a third to a half too long. Before this lane a frame ended where the third column says so.

| piece | ms | before, a frame ended |
|---|---|---|
| **the scripts begin** | | |
| 1,346 modules, their own code (measured alone) | 200 | never: one frame |
| of it `Launcher` asking for the classes' names (`Class.scan`) | 20 | |
| of it `Edges`: 24 polygons that nothing asks for | 18–32 | |
| `Assets.parse`: the sprites' list | 25 | never |
| `Vars.loadSettings`: the texts' bundles | 59–70 | seldom |
| `OwnName.texts` | 13 | never |
| `Sprites.atlas` | 86 | once |
| `Launcher.setup` | 15 | |
| **the loading screen** | | |
| its picture, each time: 34, then 91 to 98 as the list of what is loaded grows | 98 | never |
| `createBaseContent`: `Blocks.load` 74, `ContentData.finish` 216 | 355 | each 50 ms |
| the content's `init`: the planets' sectors, `GlobalVars.init` 10 | 64 | each 50 ms |
| the content's `load`: the sun's mesh 39 | 93 | each 50 ms |
| `settleClasses` | 11–15 | |
| `UI.loadSync`: textures, styles, the content's icons | 17 | never |
| `UI.init`: `MapEditorDialog` 48, `SettingsMenuDialog` 44, `ResearchDialog` 43, `HudFragment` 21, `LanguageDialog` 11, `PausedDialog` 9 | 231 | each 50 ms |
| with a menu: `MenuFragment.build`, its floor 97 and that floor's pictures 145 | 428 | never |
| `SoundControl.reload` | 33 | never |
| **the world** | | |
| `WorldPack.unpack` | 53 | each 50 ms |
| the rules' JSON | 15 | |
| `SaveVersion.readFloors` | 32 | each 50 ms |
| `World.endMapLoad`: `addDarkness` 112, `WaveSpawner.reset` 19, `FloorRenderer.reload` 67, `BlockRenderer.reload` 84 | 364 | each 50 ms |
| the first picture (`WorldView.show`) | 38 | |
| **the first second** | | |
| `PlacementFragment.rebuild` | 6–11 | |
| beside the game: `Foresight.kinds` 190, the pictures that become white 300 | 490 | a part of each frame |

## Short frames: 01

- **A rest every 18 ms while something loads** (`Breaks.LOADING`), where it was 50 ms (`Breaks.LONGEST`), which still holds for a game that is being played. `Breaks.loads(true)` begins it: the
  entry script, asking for a world, a world's first packet, `WorldLoadBeginEvent`. It ends once a world has been shown for ten frames. Behind a place's own menu it is 8 ms.
- **`Threads.rest(true)`** before something long that has no place to rest: it has a frame of its own if a quarter of that time is over.
- **The modules one after another** (`Ahead`, `Modules`). A `require` loads all that the module needs within one frame, so the entry script's first ones were a frame of over a
  second on a slow computer. `Modules` lists all of them in the order in which they'd come anyway, and `Ahead` rests after each. A module that isn't listed is loaded by whoever needs
  it, so an old list only makes a frame longer. `tests/roblox/Ahead.spec` says when it is too old.
- **`Class.scan(rest)`** goes through the classes' names ahead: `Launcher` asked as it loaded, which was 20 ms in one piece.
- **More places to rest**: after each dialog and fragment (46 of `UI.init`'s own for 26), in the atlas, the bundles, the sounds, the menu's floor, the research tree, a planet's
  sectors, `WaveSpawner.reset` and a chunk of the floor.
- **Work that is gone**: the polygons of `Edges` are made when asked for, and the loading screen lays out only those names that its panel shows (`LoadRenderer.tail`, a host's switch).

Three runs each, in turns, before and after, the same container. Script in ms, and how long the longest frames were (the first has the modules that the tool sees):

| | script, before | after | longest frames, before | after |
|---|---|---|---|---|
| the scripts begin | 190 192 208 | 208 311 206 | 122 121 125 | 22 25 26 |
| the loading screen | 853 879 894 | 711 770 699 | 54 56 64 | 32 30 24 |
| the menu's first frame | 41 42 39 | 21 16 14 | 41 42 39 | 21 16 14 |
| until the world is there | 424 706 436 | 412 424 410 | 52 80 67 | 38 39 39 |
| until the player is there | 106 150 106 | 109 111 103 | 27 43 29 | 18 18 18 |

With `Threads.rest(true)`, two runs more: the loading screen's longest are 31 and 24, the world's 24 and 24.

**What it costs.** Every rest gives Roblox a frame. The tool counts 8 ms for each, and by that the whole start takes 3.5 s for 3.2 s, though it is less script (1.9 to 2.1 s for 2.1 to 2.5). Where Roblox needs less for the
loading screen it is less. The time itself is the next part.

In Studio, into the same sector (the coordinator's, two runs each): the first frame 3,678 ms before and 2,407 to 2,556 after, where an empty place has 2,461; the longest after it 279
before and 237 to 242 after; the world stands after 7.1 s before and 6.2 to 6.8 after.

## The change between worlds, and a shorter start: 02

`tools/arrive/change.txt` measures a change: with `OWNERS=Ana STRAIGHT=1 MODE=campaign SECTOR=serpulo-170` a launch to the next sector, with `STRAIGHT=1 MODE=hexPvp` the next round.

**What a client does while it changes worlds** is what it does for its first one, but for the content and the interface, which stay. `World.addDarkness`, the floor's chunks and the
buildings' trees are of that world and are made anew.

- **Loading lasts until one sees the world**: 60 frames after the player's unit is there, and at most 180 frames for who watches (`Launcher`'s `SHOWN`, `APPEARS`). It had been ten frames after
  the world, and the longest come later: the first picture, and for a campaign's owner the news of the whole campaign, which had one of 60 ms (`OwnerCampaign`: the research tree is remade, the content reads all of it).
  `Threads.rest(true)` counts only while something loads. The floor's chunks in view rest too (`FloorRenderer`'s `pause`).
- **The content's data in parts.** `src/core/content/data` was 7.8 MB in thirteen modules, and a client took each in one piece, blocks a 3.3 MB one: 227 ms in Studio. A large type now has its entries in
  `src/core/content/parts`, modules of at most 100 kB, and writes once what most of its entries have alike (`DataType`): 3.8 MB. They load while the loading screen is up, with a rest after each, and not ahead of it.
  Lune's own `require` takes longer for 43 modules than for seven, 0.5 s for each process of the tests that makes the content.
- **`ContentData.finish`** makes no list of an entry's fields and no path for a plain value.
- **`World.addDarkness`** goes inward from the darkened tiles' edge, where upstream goes four times over all of them. A test compares it with upstream's four passes.
- **The sun's mesh** is made as it is first drawn, or beside the menu, as the planets' (`SunMesh.later`).
- **The map editor and seven dialogs** (`UI.later`: colors, effects, bans, admins, traces, long texts, the end of a campaign) are made as somebody opens them, and 28 modules load then. The settings', the languages'
  and the pause menu's stay: they register the settings' defaults, or a place sets their fields at the start.
- **The server is asked in the client's first lines** (`Asking`): for the files a player keeps, which it may have to get from the store, and for upstream's that the start reads. Both had waited for all modules, over a second
  in Studio.

**The data alone** (compiled, loaded and made, interpreted, three runs each): 335 351 340 ms before and 167 164 167 after; the longest piece 147 153 149 and 6 5 5; 6,028 kB of bytecode and 3,266.
`addDarkness` on 300 by 300 tiles, nine calls, the middle: 65 ms and 23. `ContentData.finish`, five runs: 216 to 237 ms and 186 to 192.

**A client**, before (`main` before 01) and after 02, side by side, script in ms and in brackets the longest frame:

| straight into groundZero, four runs | before | after |
|---|---|---|
| the scripts begin | 206 to 241 (130 to 156) | 229 to 325 (21 to 34) |
| the loading screen | 885 to 1,382 (55 to 100) | 746 to 993 (22 to 31) |
| until the world is there | 512 to 802 (53 to 89) | 378 to 621 (21 to 27) |
| until the player is there | 126 to 156 (28 to 41) | 115 to 147 (14 to 26) |
| the first second | 606 to 663 (39 to 46) | 600 to 656 (39 to 47) |
| all of it | 2,459 2,598 3,048 3,328 | 2,165 2,368 2,398 2,493 |

| a change, three runs | before | after |
|---|---|---|
| launch, the old world's end | 795 865 1,115 (63 70 76) | 716 737 822 (20 22 22) |
| launch, until the player is there | 621 643 665 (54 47 50) | 568 651 668 (20 21 20) |
| next round, the old world's end | 678 839 942 (67 65 61) | 533 560 819 (24 26 21) |
| next round, until the player is there | 294 316 324 (70 86 93) | 272 283 378 (21 20 24) |

In Studio, to see it: log each piece over 26 ms in `Breaks.rest`, play into Ground Zero, launch to a neighbor as the campaign's owner, and let a round of Hex PvP end. `Blocks.load`, `Bullets`, `Planets`, `UnitTypes`, `loadTree` and
`SectorPresets` should be gone from the log. Then open the map editor from the menu's maps: it comes a moment later than before the first time, and as before after that.

What the tool can't tell: it counts no compiling and no way to the server, which are what the parts and `Asking` save. The frames of the first second that are over 25 ms in it decode a PNG file, which
is the tool's stand-in for Roblox loading an image. The time on the screen is no shorter in it (3.5 to 4.5 s before, 4.3 to 4.7 after), as it counts 8 ms of Roblox's for each frame and there are more of them. Half the time from joining to the
first picture isn't reached.

## A server that is found early: 03

**What a player waits for in their own world, in its order.** A client's scripts begin while the server's first world is still being made whenever the two start together: a new server for one player, as a campaign's or a private
round's, and always in Studio. Then:

| who | what | before | with the option `early` |
|---|---|---|---|
| Roblox | the place's files come | then | then |
| client | its modules, a rest after each | beside the server's start | the same |
| server | its modules, the content, the first world | nobody finds the server until it is over: "The server is starting" | the same, and the client goes on meanwhile |
| client | asks for the kept files and the texts, and waits for the answers | after the server's world | while the server loads |
| client | the content, the interface, the pictures | after that | while the server loads |
| client | asks for the world, and has it | after that | asks when it is ready, and has the world as soon as there is one |

So the wait was the server's first world and then the client's loading, and is the longer of the two. A server that had its world before the first client came is as it was.

- **`early`** ([API.md](../API.md), "A server that is found early") makes the remotes and what answers them (`serve` in `roblox/server/init.luau`) before the first world. What a client wants of the world waits for it. It is off by default:
  without it a client finds nothing until the world is there, as `tests/roblox/Start.spec` says.
- `tests/roblox/Early.spec` counts beats of the server: the files are answered before the world is made, and a player who has asked is in the world two beats after it is.

**A stopwatch for Studio.** The same text as a LocalScript in ReplicatedFirst and as a Script in ServerScriptService. It changes nothing, and prints each step with its time since the script began and by the server's clock, by which both sides'
lines can be laid beside each other. The wait is from the client's first line to "in the world".

```lua
local Players, Storage = game:GetService("Players"), game:GetService("ReplicatedStorage")
local side = if game:GetService("RunService"):IsServer() then "server" else "client"
local begun = os.clock()
local function say(what: string)
	print(string.format("[stopwatch] %s %6.2f  %.2f  %s", side, os.clock() - begun, workspace:GetServerTimeNow() % 1000, what))
end
local function when(what: string, is: () -> any)
	task.spawn(function()
		while not is() do
			task.wait()
		end
		say(what)
	end)
end
local function remotes(): any
	return Storage:FindFirstChild("RodustryRemotes")
end
say("begins")
when("the server can be found", function()
	return Storage:FindFirstChild("RodustryKept")
end)
when("a world is there", function()
	local about = remotes() and remotes():FindFirstChild("About")
	return about and about.Value ~= "" and not about:GetAttribute("Making")
end)
if side == "server" then
	local function came(player: Player)
		say(player.Name .. " has joined")
		when(player.Name .. " is in the world", function()
			return player:GetAttribute("RodustryName")
		end)
	end
	Players.PlayerAdded:Connect(came)
	for _, player in Players:GetPlayers() do
		came(player)
	end
else
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui")
	when("the place has come", function()
		return game:IsLoaded()
	end)
	when("the game's loading screen", function()
		return gui:FindFirstChild("Rodustry")
	end)
	task.spawn(function()
		local isFirst = true
		Storage:WaitForChild("RodustryRemotes", 600):WaitForChild("Packets").OnClientEvent:Connect(function()
			if isFirst then
				isFirst = false
				say("the world's first packet")
			end
		end)
	end)
	when("the first floor", function()
		local floor = workspace:FindFirstChild("Floor", true)
		return floor and #floor:GetChildren() > 0
	end)
	when("in the world", function()
		return Players.LocalPlayer:GetAttribute("RodustryName")
	end)
end
```

## Where the seconds go: fast 01

`roblox/shared/Marks` writes down what each step of a start took, on the client and on the server: the script's own work, and what it waited for (frames that it gave away, the server's answer, Roblox), with
one clock for both. It says nothing until somebody sets the attribute `RodustryMarks` to true on ReplicatedStorage, before the start or at any time after it; then each side prints all of its lines.
`MARKS=1` has them in `tools/arrive/run.sh`, and `RATE=60` counts the time as a screen has it that shows so many pictures a second.

A start of groundZero in Studio, a server and a client on one PC with some 45 % to do (one of fifteen, 2026-12-31), seconds:

| the client's step | in all | our own work | given to Roblox |
|---|---|---|---|
| the modules | 13.32 | 1.63 | 11.69 in 82 frames |
| the list of images, the texts, the settings, the atlas | 0.31 | 0.28 | 0.03 |
| the loading screen, up to where the world is asked for | 1.46 | 0.97 | 0.49 |
| the rest of the interface, the game comes up | 0.49 | 0.42 | 0.07 |
| the world | 0.36 | 0.29 | 0.07 |
| until the player's unit is there | 0.37 | 0.30 | 0.06 |

- **It is the modules, and of them the waiting.** While Roblox itself starts each of its frames takes 85 to 245 ms, and the client did 18 ms of work in each. Over the starts as they are that was 10.6 to 29 s for 1.6 to 2.8 s of work.
  Begun once Roblox was done loading, the same modules took 2.1 s.
- **What takes nothing**: `game.Loaded`, finding the server and the kept files, 0.00 to 0.01 s each. In Studio, that is, where the place needn't come over a network.
- Not known: whether the app has the same long frames at its start.

## Larger pieces before the loading screen: fast 02

Until the loading screen has its first picture nothing of the game's moves. There a piece between two rests is as long as Roblox itself had of the frame before, or of the one before that if it was longer, at least
18 ms (`Breaks.LOADING`) and at most 100 (`Breaks.HIDDEN`). Where Roblox's frames are short that is 18 ms, as it was. From the first picture on, and behind a place's own menu, nothing is different.
The attribute `RodustryRests` = "before" on ReplicatedStorage, set before the start, is without it.

Starts of groundZero in Studio on a busy PC, by turns (2026-12-31), the modules and from the first line to the player's unit, seconds:

| | the modules | to the unit |
|---|---|---|
| before | 18.2, 26.4, 17.6 | 21.0, 31.6, 23.4 |
| a piece as long as the SHORTER of Roblox's last two waits | 20.1, 12.5, 15.7 | 25.7, 17.3, 18.7 |
| each piece 100 ms, whatever Roblox does | 6.2 | 12.4 |
| begun when Roblox was done: 18 ms before, and with longer pieces behind the loading screen too | 1.9, 2.5 | 4.5, 5.8 |

- **The longer and not the shorter**: Roblox's frames come long and short by turns, and by the shorter one most pieces stayed small.
- **Tried, and not done**: pieces that grow behind the loading screen for as long as a frame stays within 1/30 s. By `tools/arrive` they'd save a third at 60 frames a second. In Studio 31 frames of 141 were over 35 ms in place of 7 of 132, and nothing was won.
- With one piece for all of the modules they took 2 s, but frames of 0.7 to 1.7 s came after it, and the unit was there after 13.1 and 17.6 s. Roblox has work of its own to do on that thread.

## Next

- What the loading screen needs first. Of the client's 1,341 modules about 575 are under what makes it (the host, `Interface`, `Screen`, `LoadRenderer`), counted from their requires. The others could come behind it, so that it is there
  sooner. `Screen` alone has 528, for the most part by `Turns` and `Behind`.
- The dialogs, the research tree and the settings after the first picture of the world, in pieces under 4 ms, and at once when somebody presses for one.
- `ContentData.finish` and the atlas as tables that a tool makes, only if Studio shows that reading them is faster.
- Where a place comes over a network `game.Loaded` may take long, and the entry script waits for it only to learn whether there are images. An attribute on ReplicatedStorage could say so with the first instances.
- Behind a place's own menu a piece could follow Roblox's frames too, as a small part of them: 8 ms of each of 200 is a long wait for its battle. The menu has to answer as it does.
- `ResearchDialog`'s tree, 25 ms at the start and once more for a campaign's owner, could wait until somebody opens it. Another lane works on that file.
- `SettingsMenuDialog`, 25 ms: its pages could wait, its defaults can't.
- The modules: in this container their own code takes 0.2 s and compiling them, which Studio does and a published place's client doesn't, 0.7 s. The blocks' classes are an eighth of that, and the content needs all of them.
- The server's part of a join, and what a lost sector and the next world of a show do beyond a launch.
