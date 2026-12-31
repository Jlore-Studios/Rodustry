# Rodustry's public API

Rodustry is Mindustry, a game of factories and defense, written again in Luau for Roblox. This page is for who builds something on it:

- **A Roblox place with the game in it**: [Places](#places). Rodustry brings the whole server and client, and you write one script. That part is all
  you need. Begin with [Your project](#your-project) and [A whole script](#a-whole-script), and look up the rest as you need it.
- **A server or a client of your own**, or the game with neither: [The API by itself](#the-api-by-itself), a module that knows nothing of Roblox.

What some words mean here:

| Word | |
|---|---|
| upstream | Mindustry itself, in the version that Rodustry was made from |
| tick | A 60th of a second in the game |
| content | What the game is made of: blocks, units, items and so on. Each has Mindustry's name for it, such as `"core-shard"` |
| world | One map with a game on it. A server has one at a time |
| round | In a place: a world from its beginning until it is won, lost or ended. Then the next round begins, in a new world. Only a campaign is one round with many worlds |
| core | A team's main building. It holds the team's items, and who loses the last one has lost |
| sector | One of the maps of a campaign, on a planet: Serpulo or Erekir |
| save | A world in a buffer, to go on with later |
| host | The code that runs a world: Rodustry's server in a place, or yours |
| intent | What a player wants to do, as data |

## Places

The folder `roblox` is a whole server and client for a Roblox place. Your own script starts the server, and needs nothing of the demo place's.

### Your project

You need [Rojo](https://rojo.space), and this repository in the folder `rodustry` of your project (a git submodule, say). Read
this page in the version that you take: an older release has less than the newest page says.
Your project has two files of your own beside it, `server.server.luau` with [your script](#a-whole-script) and `default.project.json`:

```json
{
	"name": "MyPlace",
	"globIgnorePaths": ["**/*.md", "**/selene.toml"],
	"tree": {
		"$className": "DataModel",
		"ReplicatedStorage": {
			"Rodustry": { "$path": "rodustry/src" },
			"RodustryShared": { "$path": "rodustry/roblox/shared" },
			"RodustryImages": { "$path": { "optional": "rodustry/build/RodustryImages.luau" } },
			"RodustrySounds": { "$path": { "optional": "rodustry/build/RodustrySounds.luau" } }
		},
		"ReplicatedFirst": {
			"RodustryFirst": { "$path": "rodustry/roblox/first" }
		},
		"ServerStorage": {
			"RodustryFiles": { "$path": { "optional": "rodustry/build/files" } }
		},
		"ServerScriptService": {
			"RodustryServer": { "$path": "rodustry/roblox/server" },
			"MyServer": { "$path": "server.server.luau" }
		},
		"StarterPlayer": {
			"StarterPlayerScripts": {
				"RodustryClient": { "$path": "rodustry/roblox/client" }
			}
		},
		"Lighting": { "$properties": { "Technology": "Voxel" } },
		"TextChatService": { "$properties": { "ChatVersion": "TextChatService" } }
	}
}
```

Then:

1. Make `rodustry/build`, by the commands that follow. The uploads need a key from Roblox's Creator Dashboard with the Assets API's Read and Write,
   and the id of the user or the group that will own the place.
2. Back in your project's folder (`cd ..`, in the same shell), `rojo build -o MyPlace.rbxl` makes the place, to open in Studio. If you installed the
   tools with Rokit, copy `rodustry/rokit.toml` there first: Rokit goes by the folder.
3. To see the game before you write more, this is enough of a `server.server.luau`. Press Play in Studio, and choose Join Game:

   ```lua
   local ServerScriptService = game:GetService("ServerScriptService")
   local Server = require(ServerScriptService:WaitForChild("RodustryServer"))

   Server.start({ rounds = Server.playlist({ mode = "survival" }) })
   ```

4. Publish it to Roblox, where a new experience is private, and allow the game to make images (see the end of this list) before you let players in.

- `rodustry/build` isn't in the repository. You make it once for each release, in the folder `rodustry`, with a shell (on Windows, WSL):

  ```sh
  sh tools/install-tools.sh     # lune and rojo, for Linux; elsewhere: rokit install
  . tools/env.sh
  sh tools/fetch-upstream.sh    # Mindustry's own files
  sh tools/sprites/run.sh       # the images; needs a JDK 21
  lune run tools/files          # build/files: the texts and maps, without which the client doesn't start
  ROBLOX_API_KEY=... lune run tools/upload user 1234567     # the images onto Roblox; or: group 7654321
  lune run tools/sounds/made    # the effects
  ROBLOX_API_KEY=... lune run tools/sounds user 1234567     # the effects and the music onto Roblox; or: group 7654321
  ```

  In this order: `tools/files` makes the pictures of Mindustry's maps too, for which it needs the images. If it says that there is no
  `block_colors.png`, each player's game makes the pictures itself, and stands still for some twenty seconds as it starts.
- `Rodustry`, `RodustryShared`, `RodustryFiles`, `RodustryImages` and `RodustrySounds` are found by these names, there. `RodustryServer` is a
  ModuleScript, which may have any name and be anywhere on the server. It does nothing by itself.
- `RodustryClient` is a LocalScript. It starts by itself, once, and waits for the server's game to be there. Between places
  nothing differs in it: what a place says of it are options of the server ([How players come and go](#how-players-come-and-go)).
- `RodustryFirst` is a LocalScript for the seconds between Roblox's own loading screen and the game's. Who comes from another place of
  your experience sees on what that place showed as it sent them, if it gave the teleport a screen (`TeleportService:SetTeleportGui`), and
  who comes from elsewhere sees a dark one. It goes when the game's loading screen is drawn, or when there is something to tell the player:
  that the server is starting, or hasn't. It begins the [music](#music) too. Leave the script out if your place has one of its own there: then they see an empty world for
  a moment, unless yours shows something. A ScreenGui in the PlayerGui with the attribute `RodustryArriving` is taken away the same way.
- A place that is built from a file has Roblox's old chat, unless the project names the `ChatVersion` as here. In the old one players
  see neither name styles nor titles, and the chat window lies over the game's own texts. A script can't change it.
- **Upload under the user or the group that owns the place.** Roblox lets the game read no others' images, and plays no others' sounds.
  `tools/upload` writes `build/RodustryImages.luau`, and
  `tools/sounds` `build/RodustrySounds.luau`. Build the place after them.
- Without the images everything is plain rectangles, and without the sounds the game is silent. They are 15 of Mindustry's tracks, and
  effects of Rodustry's own. `lune run tools/sounds pack` only packs them, to listen to, and says how many files it is: an account may
  upload only so many in a month.
- **Before you let players in, allow the game to make images**: in Studio, Experience Settings, Security, "Allow Mesh / Image APIs", or in the
  Creator Dashboard, Configure, Settings, "Enable Mesh / Image APIs". A published game may make none otherwise, however right all
  looks in Studio, and the baked floors, the shadows, the fog, the lights in the dark and sloped shapes are such images.
  The game goes on without them, plainer and with none of these, and the client's log says once what to turn on.
- `Server.dataStore` and `Server.campaignStore` keep nothing in Studio unless Experience Settings, Security, "Enable Studio Access to API
  Services" is on. The server's log says that files weren't loaded. Studio has the same data stores as your published game then,
  so do that in a place for tests.
- The game draws its world in the Workspace, moves the camera itself, and makes no characters. Leave the Workspace empty.
  Reset Character in Roblox's menu gives players a new unit from their core, so leave `ResetButtonCallback` to the game too.

### A whole script

A place where friends play in a world of their own, which goes on where they left it, and are back in a lobby when they leave. Whoever has
the game pass has a golden name:

```lua
-- server.server.luau
local DataStoreService = game:GetService("DataStoreService")
local EncodingService = game:GetService("EncodingService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local Server = require(ServerScriptService:WaitForChild("RodustryServer"))

local LOBBY = 1234567 -- your lobby's place id
local GOLD_PASS = 7654321 -- your game pass
local worlds = DataStoreService:GetDataStore("Worlds")

-- A reserved or a private server has an id of its own, and is the only one that has it: its world is kept under that. Of a place's
-- public servers many run at once, and would write over each other's world. Theirs isn't kept.
local key = if game.PrivateServerId ~= "" then "world_" .. game.PrivateServerId else nil

-- The world as this server's last visit left it. A data store keeps text, up to 4 MB of it, and a save is a buffer.
local text = nil
if key ~= nil then
	local found, problem = pcall(function()
		text = worlds:GetAsync(key)
	end)
	if not found then
		-- It is still there: don't write over it.
		warn("The world couldn't be loaded, so this one won't be kept: " .. problem)
		key = nil
	end
end

local function start(save)
	return Server.start({
		save = save,
		rounds = Server.playlist({ mode = "survival", seed = math.random(1, 1e9) }),
		name = "The long game",
		most = 20,
		isAdmin = Server.admins("12, 34"), -- user ids: put yours here
		mayEnter = function(player)
			if player.AccountAge < 1 then
				return false, "Come back tomorrow."
			end
			return true
		end,
		store = Server.dataStore(),
		straight = true,
		paused = { "settings", "database", "quit" },
		nameStyles = { gold = { colors = { "ffd700", "fff3a0" } } },
		onLeave = function(player)
			TeleportService:TeleportAsync(LOBBY, { player })
		end,
		onEvent = function(event)
			if event.type == "failed" then
				warn("The game stands still: " .. event.problem)
			end
		end,
	})
end

local played, server = pcall(function()
	return start(if text ~= nil then EncodingService:Base64Decode(buffer.fromstring(text)) else nil)
end)
if not played then
	-- A save that can't be played is no reason to have no game. It is put aside, so that you can look what is wrong with it.
	local problem = server
	server = start(nil)
	warn("The saved world couldn't be played: " .. tostring(problem))
	if text ~= nil and not pcall(worlds.SetAsync, worlds, key .. "_unread", text) then
		key = nil
	end
end

local function keep()
	local save = server:save()
	if save ~= nil and key ~= nil then
		local ok, problem = pcall(function()
			worlds:SetAsync(key, buffer.tostring(EncodingService:Base64Encode(save)))
		end)
		if not ok then
			warn("The world wasn't kept: " .. problem)
		end
	end
end

task.spawn(function()
	while true do
		task.wait(300)
		keep()
	end
end)

game:BindToClose(function()
	keep()
	server:stop("The server is closing.")
end)

local function dress(player)
	if MarketplaceService:UserOwnsGamePassAsync(player.UserId, GOLD_PASS) then
		server:setAppearance({ player = player }, { nameStyle = "gold", title = "VIP" })
	end
end
Players.PlayerAdded:Connect(dress)
-- Some came while the server started.
for _, player in Players:GetPlayers() do
	task.spawn(dress, player)
end
```

The lobby is a place of the same experience. It sends friends to a server of their own, and keeps the code of that server to send them to
the same world another day:

```lua
-- In the lobby, on the server
local TeleportService = game:GetService("TeleportService")

local GAME = 2345678 -- the place with the other script

-- code: what this returned for their world the last time, or nil for a new one.
local function send(players, code)
	local options = Instance.new("TeleportOptions")
	if code ~= nil then
		options.ReservedServerAccessCode = code
	else
		options.ShouldReserveServer = true
	end
	local result = TeleportService:TeleportAsync(GAME, players, options)
	return code or result.ReservedServerAccessCode
end
```

### The server

`Server.start(options)` makes the first world, starts the game, and returns the running server. It is for once in a server. An
option or a first world that can't be is an error that says why: then nothing has begun, no client has seen anything of
it, and you may call it again with something else. It turns `Players.CharacterAutoLoads` off, for players are units of the game.
**It yields**, for some seconds, more on a busy server: Roblox stops a script for good that runs about ten without a pause, so it
rests ten times a second as it loads the content and makes the first world. Connect what your script mustn't miss before it.
Players who come meanwhile read that the server is starting. If it still hasn't after 40 seconds, they are told, and get a button
to leave.

| Option | What it is |
|---|---|
| `rounds(round)` | What each round plays, `round` counting from 1: the options of its world, and the name of its map if that has none of its own (one that a player wrote goes through the text filter first). Each round is a world of its own, so let the answer depend on `round`: the same options with the same `seed` are the same world again. The options are `createWorld`'s ([Options](#options)), or `{ save = data, seed?, planets? }` to go on with a save (`planets` only says what `packs` may show then). |
| `save` | A save, as `server:save()` gives it, to go on with as the first round. `status()` and the events call that round 1 again. If there is `rounds` too, it says what is played from round 2 on. If not, each round begins from the save. One of the two has to be there, or `campaign`. |
| `campaign` | A campaign that the server plays, in place of `rounds` and `save` ([A campaign's server](#a-campaigns-server)). |
| `name` | What the server is called where a player joins it: `"Rodustry"` if nil. |
| `most` | How many players may be in the world at once, admins aside: `Players.MaxPlayers` if nil. |
| `mostWatchers` | How many may watch ([Who watches](#who-watches)), admins aside: no limit if nil. They don't count for `most`. |
| `isAdmin(player)` | Whether they may use the game's own admin tools: kick, ban, trace, switch teams, skip a wave. Nobody may, if nil. Asked each time a player enters the world. They find the tools in the list of players. A ban lasts as long as the server runs, in every round: for a longer one there is Roblox's `Players:BanAsync`. |
| `mayEnter(player)` | Whether they may enter the world: `true`, or `false` and why, a text for them to read. Everyone may, if nil. `true, { watch = userId }` lets them in to watch only ([Who watches](#who-watches)). Asked each time a player enters, and not for a new round of those who are in. |
| `store` | Where the players' settings, saves and schematics are between visits. Nothing is kept, if nil. |
| `mostSchematics(player)` | How many schematics this player may keep, a whole number, or nil for no limit but that of all their files (1,000, and what a data store's key takes). The same if there is no such option. Only counts with a `store` or with `schematics`. ([How many schematics a player keeps](#how-many-schematics-a-player-keeps).) |
| `schematics` | Your own functions `list`, `save`, `rename` and `delete`, if the players' schematics are in a store of your own and not in `store`'s files ([Schematics in a store of your own](#schematics-in-a-store-of-your-own)). |
| `packs` | Images and Instances that show the content, a list ([Packs of a place](#packs-of-a-place)). Content of your own is `createWorld`'s option `packs`, in what `rounds` returns. |
| `nameStyles` | The colors that a player's name can have, by the ids that `setAppearance` takes ([Name styles](#name-styles)). |
| `skins` | The skins that units and turrets can have, by the ids that `setAppearance` takes ([Skins](#skins)). |
| `robloxList` | `true` for Roblox's own list of players, with its tabs Friends and Global, in place of the game's ([The list of players](#the-list-of-players)). |
| `leastLight` | The least light there is at night, a number from 0 to 1, for a place whose players find the nights too dark. 0, if nil: as dark as Mindustry has it (the middle of a night in Frozen Forest takes 0.68 of the light). With `0.5` a night takes half of it at most, and with `1` nothing is ever dark. Only what players see changes: the day goes on, and a solar panel makes at night what it did. |
| `frameReport` | `{ seconds = 60 }`, or `{}` for the same: the players' clients count their frames, and you hear how the game runs for them, as the event `frameReport` ([How it runs for your players](#how-it-runs-for-your-players)). Nothing is counted, if nil. |
| `voice` | Who hears a player who talks: `"everyone"` in the place, or `"team"` for those who play for the same one. Nobody, if nil ([Voice](#voice)). |
| `music` | When a world has music, if your place has any: `"always"`, one track after another from its beginning, or `"sometimes"`, as in Mindustry, after minutes and by chance ([Music](#music)). `"sometimes"`, if nil. |
| `launchData(player, friend)` | What a friend brings along who comes by an invite of this player's, a text of 200 letters at most, or nil for nothing ([Invites](#invites)). |
| `straight`, `menu`, `paused`, `onLeave(player)` | The way into the world and out of it ([How players come and go](#how-players-come-and-go)). |
| `early` | `true`: the players' games load while the first world is made ([A server that is found early](#a-server-that-is-found-early)). Not with `backdrop`. |
| `backdrop` | `true` for a world that is only there to be looked at, behind a menu of your place's own ([A world behind a menu](#a-world-behind-a-menu)). It needs no `rounds`. |
| `onEvent(event)` | Hears everything that happens ([What a place hears](#what-a-place-hears)). |
| `bannedBlocks` | Blocks that this server has in no world, a list by name, `{ "canvas", "large-canvas" }`: whatever a round's rules, its map, a save or a campaign say, nobody can build one, menus and the tech tree don't show it, a schematic is read without it, and what stands of it is taken down as a world begins. Not for cores. A sandbox may have all; a place that wants no pictures that its players draw bans those two and `"logic-display"`, `"large-logic-display"` and `"tile-logic-display"`. None, if nil. |
| `source` | Where the source code of what this place runs is, for the credits that its players read, `"on GitHub, Me/MyRodustry, release 3"`: `"on GitHub, Jlore-Studios/Rodustry"` if nil. See [Whose work it is](#whose-work-it-is). |

What is there to fill them in with:

- `Server.playlist({ mode?, maps?, seed? })`, for `rounds`: a mode, `"survival"` if nil, `"attack"`, `"sandbox"`, `"pvp"`, `"hexPvp"` or
  `"towerDefense"`, and its maps in turn, by name with commas between them, `maps = "veins, glacier"`. For Mindustry's own modes that is its own maps, if
  `tools/files` put them in `ServerStorage.RodustryFiles`, named as in `rodustry/upstream/mindustry/core/assets/maps/default`, or `"ridges"`, which is
  always there, and is all they play without `maps`. `"attack"` and `"pvp"` need `maps`, for they want an enemy's core: the error says which have one.
  `"towerDefense"` plays all of its own in turn without `maps`, and `"hexPvp"` makes its own and takes none. Another `seed` for each server gives
  each its own rounds.
- **A map of your own**, for `rounds`: a file that Mindustry's editor saves is a buffer in `map`, `{ mode = "survival", map = data }`. Put its Base64 text into
  the place, in StringValues of 200,000 letters at most (Rojo makes one of each `.txt` file), and put it together:
  `EncodingService:Base64Decode(buffer.fromstring(first.Value .. second.Value))`.
- `Server.dataStore(name?)`, for `store`: a data store of your experience, `"RodustryFiles"` if it has no name. A store of your own is a
  table with two functions, which may yield, and error when it can't be done now:
  `store:load(userId)` returns the player's files, a buffer by name, and `store:save(userId, files, leaving)` keeps all of them, and
  returns `false` if another server has them by now.
- `Server.admins("12, 34")`, for `isAdmin`: those with these user ids.
- `Server.packsIn(folder)`, for `packs`: those in a folder of ModuleScripts.

**Your functions** may yield, and may fail. Each call has a thread of its own, so nothing waits for one but what it is about, and an
error is a warning in the server's log:

- While `rounds` has no answer, the round that is over stays on. If it fails, or what it returns can't be a world, the last
  round is played again.
- The next round's world, or a campaign's next sector, is made the same way, a tenth of a second at a time, and the game stands
  still until it is there: nothing ticks, who comes or goes waits, and the players see that a world loads. What you call of the
  server yields until then, but for `say`, `tell`, `setStats`, `save` and `saveCampaign`.
- While `mayEnter` or `isAdmin` has none, that player waits. If `mayEnter` fails, they are told that the server couldn't find out,
  and may try again. If `isAdmin` fails, they are no admin.
- `mayEnter` returns `true` or `false`, on each way through it. For anything else, nothing too, the player is kept out, and the log
  says that it was no answer. So it does of a reason that can't be shown.
- Nobody enters under an advertisement. While a player's `Presence` is `Loading`, they are neither asked about nor in the world: no wave
  begins for them, and no round waits for them. They enter when it is `Connected`, and their loading screen stays until then.
- While `mostSchematics` has none, the changes of that player's schematics wait, 5 seconds at most, and nothing else of theirs
  does. If it takes longer, fails or returns what is no whole number, its last answer for that player counts. If there is none yet
  they have no limit, for a fault in your script shouldn't cost a player their work, and it is asked again for the next schematic.

**What `start` returns** has these functions. A text that you give for players to read (a reason, a text of `say` or `tell`, the server's `name`, a
map's name) is UTF-8 and has 10,000 bytes at most. A `player` is a `Player`. Anything else is an error, before anything is done:

| Function | What it does |
|---|---|
| `server:status()` | The [world's `status()`](#a-world), and `number` (the round's, which `round.number` is too in Hex PvP and Tower Defense), `map` (its map's name), `left`, the ticks until the next round once this one is over, and `length`, how many ticks each update of the world has now: 1 while the server keeps up, and 2 or 3 while it doesn't ([Steps](#steps)). Nil after `stop`, and once no world can be made any more (`failed`). |
| `server:players()` | Those in the world, as the world's `players()` has them ([Players](#players)), each with `player`, the Roblox `Player`. After them come those who only watch, with `watcher = true` ([Who watches](#who-watches)). |
| `server:save()` | The game as it is now, a buffer. Nil after `stop`, when a world has failed, and as long as one is being made. It doesn't wait for that, so whatever it returns is whole and may take the place of the save you have. Always nil in `"hexPvp"` and `"towerDefense"`: no save holds their rounds, and the next server begins with a new one. |
| `server:writeSave()` | What `save()` gives, for a script that can wait: the world is written beside the game, some ms after each update, and this yields until it is there, some ticks or seconds. [Which of the two](#saving-without-a-jerk). |
| `server:campaignStatus()` | How the campaign stands, as the world's `campaign()` has it ([The campaign](#the-campaign)). Nil if none is played. |
| `server:saveCampaign()` | The whole campaign as it is now, a buffer, or nil if there is none to give. It is for who keeps the campaign without a `store` ([A campaign's server](#a-campaigns-server)). |
| `server:writeCampaign()` | What `saveCampaign()` gives, for a script that can wait, as `writeSave()` does. [Which of the two](#saving-without-a-jerk). |
| `server:setAppearance(target, look)` | As the world's ([Appearance](#appearance)), and `{ player = player }` takes a `Player` or a user id, as a number or a text. They keep it from world to world until they leave the place. Before they have entered, give the `Player`: an id is only known from then on. |
| `server:setStats(player, stats)` | Gives this `Player` up to four short values with names, `{ { name = "Wins", value = 12 } }`, in place of those they had ([The list of players](#the-list-of-players)). Returns `true`, or `false` if they have left the place. |
| `server:letOut(player, reason)` | Out of the world, with a text that their game shows them. They are still in the place and may enter again, if `mayEnter` lets them. Returns whether they were in. |
| `server:watch(player, how)` | Has one who is in the world only watch from now on, and `false` has them play again ([Who watches](#who-watches)). Returns `true`, or `false` and why. |
| `server:look(player, view, seen?)` | Has this `Player` see another view of a backdrop, and says how much of it your menu leaves to be seen ([A world behind a menu](#a-world-behind-a-menu)). Returns `true`, or `false` if they have left the place. |
| `server:prepare(player, view)` | Has this `Player`'s client make a view ready that they may see next, while it goes on showing what they see ([A world behind a menu](#a-world-behind-a-menu)). Returns what `look` does. |
| `server:say(player, text)` | Shows this `Player` a text over their game, which stays until they press OK, also into the next round. They stay in the world and play on. Who isn't in the world sees it once they are, while a round changes too ([What a player is told](#what-a-player-is-told)). Returns `true`, or `false` if they have left the place. |
| `server:tell(player, text)` | Shows this `Player` a line at the top of their screen that goes away by itself after some seconds ([What a player is told](#what-a-player-is-told)). Returns the same. |
| `server:nextRound(options?, name?)` | Ends the round now. The next is what `rounds` says, or, with `options`, the world that they say: they are what `rounds` returns, and `name` is the map's. Those who are in come along. Returns `true`, or `false` and why, also if it is `rounds` that failed: then the last world is played again. While `rounds` has no answer it is `true`. It yields until the world is there, for seconds. If a world is being made already, it waits for that one first and then ends it: of two calls at once each gets its round, one after the other. |
| `server:stop(reason?)` | For a shutdown: everyone is let out and told the reason, the world is gone, and the players' files are saved, for which it yields. If a world is being made, it waits for that first. For good. |

The players' files are also saved as a player leaves and, whatever your script does, as Roblox closes the server. The world isn't.
To keep it, save it in time, as [the script](#a-whole-script) does.

#### What a place hears

`onEvent` hears each event of the world ([A world](#a-world), and [Rounds](#rounds-hex-pvp-and-tower-defense)), in order, after the tick in which it came. An event's `player`
is the user id as a text. You may do anything to the server as you hear of one.

- Each round is a new world, so `joined` comes again for everyone who came along, without a `left` before it. To count visits, count
  those of a player who hasn't `left` since, or go by Roblox's `PlayerAdded`.
- `round` in the events of Hex PvP and Tower Defense is the number that `world` said.

Besides the world's there are:

- `world`: another one has begun. `round`, its number, and `map`, its map's name. Units and buildings of the last one are
  gone, and whatever looks you gave them. Each sector of a campaign is one, in the same round: there `joined` doesn't come again for
  those who go along.
- `failed`: the game stands still, for it has failed three times in a row, each within a minute, or neither the next round's world
  nor the last one's can be made. `problem` says how.
  `server:nextRound(...)` starts it again.
- `schematicsFull`: a `player` wanted to keep or change a schematic and has no room by `mostSchematics`. `count` is how many they have, and
  `most` how many they may. They needn't be in the world: the main menu has the schematics too. It comes no more than ten times
  in a row for one player, and then every five seconds at most.
- `pressed`: a `player` has pressed an entry of your own in the menu ([Entries of your own](#entries-of-your-own)), the one with the
  `id`. Their client says so.
- `whole`: the `view` of a backdrop that a `player` looks at, or that you had made ready for them, is there on their screen or ready beside it, all of it
  ([A world behind a menu](#a-world-behind-a-menu)). Once for each `look` at another view and each `prepare`. Their client says so.
- `inviteClosed`: a `player` has closed the window for invites ([Invites](#invites)). Their client says so.
- `frameReport`: how the game has run for a `player` of late, if you asked for it with the option of that name: for each of the `states` that
  their game was in how long its frames took, for how many `seconds`, and roughly what they play on, as `input`, `display`, `screen`, `quality`
  and `memory` ([How it runs for your players](#how-it-runs-for-your-players)). Their client says so.
- `campaignNotKept`: the campaign couldn't be saved. `problem` says why, and `over` whether another server has it by now, so
  that this one won't save it any more. If not, it tries again.

#### How players come and go

Without any of these options it is as in Mindustry: the game opens with its main menu, where players join the server's world by
Join Game or play games of their own, and whoever leaves the world is in the main menu again.

| Option | What it is |
|---|---|
| `straight` | `true`: a player whose game has loaded goes into the world at once and doesn't see the main menu. |
| `onLeave(player)` | Hears a player who is done here, so that you send them elsewhere (`TeleportAsync`, say). They are out of the world by then, and see "Leaving..." instead of the main menu. |
| `menu` | The entries of the main menu, a list of names: `"campaign"`, `"join"`, `"custom"`, `"load"`, `"schematics"`, `"database"`, `"about"`, `"editor"`, `"mods"`, `"settings"`, `"quit"`. The game's order counts, not the list's. All, if nil. |
| `paused` | The entries of the menu in the server's world, besides Back (its button is at the top left, and at a computer Backspace and the key under Escape open it too, since Escape is Roblox's own): `"settings"`, `"save"`, `"load"`, `"database"`, `"host"`, `"invite"`, `"players"`, `"quit"`. `"players"` is only there with `robloxList`, at a computer. `"database"` is only a phone's, and `"load"` and `"host"` can't be used in a server's world anyway. `"invite"` is in the place of `"host"` for a player who can invite friends ([Invites](#invites)). Tables among the names are [entries of your own](#entries-of-your-own). In a campaign the menu also has Planet Map and Research, whatever this says. All, if nil. |

- `onLeave` hears who chose Quit, in the world or in the main menu, and who was let out (`letOut`, a kick, `mayEnter`, `stop`) once they
  have read why. It hears nobody who only leaves the place: that is Roblox's `PlayerRemoving`. Nor does it hear who leaves a game
  of their own for the main menu.
- If a player is still there 15 seconds later, they get a button that brings them back: into the world with `straight`,
  else to the main menu. So `onLeave` may fail, and may be called again for the same player.
- A client says that its player is done, so take it for a wish: a changed client can say so at any time, but only of its own
  player, and not more often than about every ten seconds.
- With `straight` and no `onLeave`, who leaves is in the main menu. Leave them a way on there: `"join"` at least.
- The game's credits are in `"about"` ([Whose work it is](#whose-work-it-is)). If players never see that entry, with `straight` or because `menu` leaves
  it out, it is in the menu in the server's world, whatever `paused` says.

#### Entries of your own

`paused` may have tables among its names. Each is a button of yours in the menu in the server's world:

```lua
Server.start({
	rounds = Server.playlist({ mode = "survival" }),
	paused = { "settings", { id = "shop", text = "Shop", icon = "star" }, "players", "invite", "quit" },
	onEvent = function(event)
		if event.type == "pressed" and event.id == "shop" then
			openShop(event.player) -- a user id, as a text
		end
	end,
})
```

| Field | |
|---|---|
| `id` | What you know it by: 1 to 32 letters, digits, `_` and `-`. No two have the same, and none has the name of one of the game's. |
| `text` | What the button says, in one line of 32 letters at most. One that begins with `@` is a text of the game's, `"@database"`, in the player's language. |
| `icon?` | The picture beside it, by a name of the game's icons (`Iconc.NAMES` in `src/core/gen/Iconc.luau`): `"star"`, `"players"`, `"chat"`, `"map"`. Without it there is only the text. |

- **Where it stands:** before the next of the game's names in the list, or at the end if none follows. The game's own keep the game's order.
- When a player presses one, the menu closes, and you hear the event `pressed` with the `player` and the `id`, by `onEvent` and by
  messages alike. Those who watch have the menu too: `server:players()` says who does.
- The server takes only ids that you named, only from who is in the world, and from one player three at once and two a second after
  that. A changed client can say that it pressed one at any time, as any player can: what the button gives is yours to check.
- There are 12 at most. With many, or on a low window, the buttons are smaller and in more columns.
- By messages it is the same: `paused` in `start`, and `Told` with `"event"`.

#### Who watches

You say who only watches, and whom, as they enter:

```lua
mayEnter = function(player)
	local friend = wantsToWatch[player] -- a user id, by your own scripts
	if friend then
		return true, { watch = friend }
	end
	return true
end,
```

| Field | |
|---|---|
| `watch?` | The user id of the player whom they watch, who has to be in the world, or `true` for whoever plays, as without it. |
| `everything?` | `true`: they see the whole world without its fog, and follow nobody unless `watch` says so. They may be there while nobody plays. |
| `canStep?` | `true`: they may go on to other players themselves. With fog only to those of the same team, unless they have `everything`. |
| `canPlay?` | `true`: they may leave off watching and play, if `most` has room for them. `mayEnter` isn't asked for that. |

`server:watch(player, how)` takes the same table for a player who is in the world, and `false` for one who watches and is to
play. Their game loads the world again. For one who watches already the table only says anew what they may do, and whom they
follow.

- **They have no part in the game**: no unit, no core, no team, no vote and no word in the chat, whatever a changed client
  sends. They see what the team of the player they watch sees, with its fog, its chat and its pings, and are sent no other
  team's units or words.
- **They don't count**: not for `most`, not for a mode that waits for players or ends with the last one, and not in `placements`
  or other results. While nobody plays the world stands still, also if somebody watches.
- `server:players()` has them after the players: `{ player, id, name, team = "derelict", admin = false, watcher = true,
  watches?, x, y }`. `watches` is the id of whom they follow now, a text as every `id`, and `x` and `y` are where they look.
  **If you count the players by this list, leave out those with `watcher`.**
- The events `joined` and `left` have `watcher = true` for them, and `watches`. `watches` is an event of its own too, when one
  goes on to another player. Nobody reads in the chat that they come or go, but the players' clients are told who watches whom.
- `letOut`, `say`, `tell`, `setStats` and `stop` are for them as for players.
- **When the player they watch leaves the world**, they are let out, with a text that says so, and you hear `left`. One with
  `canStep` goes on to the next of the same team first, and one with `watch = true` to whoever plays. One with `everything`
  stays. A player who has lost, or who loads the world again, hasn't left: they are still watched, and so they are in the next
  round.
- If the player isn't in the world as somebody comes to watch, or `mostWatchers` are there, they are told so and aren't let in.
  With a table that makes no sense nobody is let in either, and the server's log says what is wrong with it.
- What they see on their screen, and what they press, is in [Watching](#watching).

#### A world behind a menu

Your place can have a menu of its own, a lobby say, with a battle that goes on behind it:

```lua
local server = Server.start({ backdrop = true })
-- When a player's menu has opened, and as they point at something in it:
server:look(player, "hex")
-- And as a page of the menu covers it, and lets it through again:
server:look(player, "hex", "none")
server:look(player, "hex", "all")
-- What they will probably see next, some two seconds ahead:
server:prepare(player, "towers")
```

and in your project the client's script gets an attribute, the color that the players see as long as there is no battle to be seen:

```json
"RodustryClient": {
	"$path": "rodustry/roblox/client",
	"$attributes": { "RodustryBackdrop": "14171c" }
}
```

- **The server** lets everyone in whom `mayEnter` lets in, to watch all of the world ([Who watches](#who-watches)), and takes nobody as a player. The world
  goes on as long as somebody looks, and stands still else. Unless you give `rounds`, `save` or `campaign`, it is
  [the show](#the-show), whose four battles are the views that `look` takes. Of these only those have updates at which somebody looks, and one that rested goes
  on from where it stood. Each update has two ticks, for the clients move everything in between: a battle takes a server 1 to 3 ms in each sixtieth of a second.
- **The client** only shows the world: it has no interface, hears no key, makes no sound (unless you give the option `music`: then it has the world's [music](#music), and no other sound), keeps nothing
  of a player's settings, and leaves Roblox's own windows, the chat and the touch controls
  as your place has them. It loads nothing before the player's first `look`, for that takes a client some seconds. If the game
  fails, the color stays, and nobody is taken out of the place.
- **The server's start takes some two seconds of work.** Everything else that runs on your server, your lobby's scripts above all, waits as long as a piece
  of it takes, so it is done in pieces of some 15 ms, one in each of a hundred or so frames. Loading the game's modules is a part of it. With [messages](#by-messages) and the attribute `RodustryLater`
  that goes piece by piece too, by itself. If you require the server, have its modules loaded so before, as `require` alone loads all of them within one frame:

  ```lua
  local folder = ServerScriptService:WaitForChild("RodustryServer")
  require(folder.Ahead).load() -- Yields until they are there.
  local Server = require(folder)
  ```
- **`server:look(player, view)`** has a player see another view: one of `world:views()` by its name, or any place of the world as `"x,y,width,height"`, in tiles, whose
  middle is `x`, `y`. The camera is as near as it can be with all of that on the screen. What they saw stays until the next is there, all of it. Then the
  one goes and the other comes within a quarter of a second, by way of the color of `RodustryBackdrop`. That color stays for longer only before their first battle, and between two views that
  overlap or lie within ten tiles of each other. It returns whether there is such a view, and that the player is still in the place. They needn't be in the world yet.
- **`server:prepare(player, view)`** has their client make a view ready before they look at it. It takes and returns what `look` does, and never waits. The client goes on
  showing what it shows and makes the next one beside it, a small piece in every other frame, which takes some two seconds. A `look` at a view that is ready then has
  it there within a quarter of a second. Without a `prepare`, or before it is done, `look` works all the same: the old one stays until the new one is ready, made in the same pieces.
  One view is ready at a time: another `prepare` takes its place, and a `look` ends it. The server works out both battles meanwhile, so prepare what is likely, not everything in turn.
  The event `whole` ([What a place hears](#what-a-place-hears)) says when a view is there, after either. A view that touches the one they see can't be made ready
  beside it, and has no `whole` until they look at it.
- **`server:look(player, view, seen)`** says how much of it your menu leaves to be seen, too. The less that is, the more of the player's frame is yours:

  | `seen` | For | What their client does |
  |---|---|---|
  | `"all"`, or nothing | An open menu | What goes in the battle moves in every frame. The rest is drawn 15 times a second |
  | `"dimmed"` | A page that lets a part of the light through | It draws the battle four times a second, and it stands still between those |
  | `"none"` | A page that covers the whole screen | It draws nothing, works nothing out, and has nothing of the battle on the screen. The music goes on |

  Say it with every `look`: one without it means `"all"`. Under `"none"` the screen has the color of `RodustryBackdrop`, and the battle that they saw last is back, all of it, in the frame in which the client
  hears that it is seen again. A view that is new to them is made ready first, behind your page. On the server a battle that is covered for all who look at it rests, and goes
  on from there.
- The word from your server takes a moment. So say `"all"` as a page begins to go, not once it is gone, or have your own LocalScript say so at once, before the server does the same:
  `Players.LocalPlayer:SetAttribute("RodustrySeen", "all")`.
- All that this client draws has a `DisplayOrder` below 0, so your menu's ScreenGuis lie over it. Have what fills their screen a little
  transparent.
- Tell your players whose work they see there, and under which license ([Whose work it is](#whose-work-it-is)): this client has no About screen.

#### Music

The tracks are those that `tools/sounds` put into `RodustrySounds` ([Your project](#your-project)). Without them all of this is silent.

| | `music = "always"` | `music = "sometimes"`, or no such option |
|---|---|---|
| A world's first track | As soon as it has loaded, which begins on the loading screen. What played before goes on until then and fades out in two seconds | After three minutes or more, by chance, or some seconds after a wave has begun |
| The next | At once: it loads 30 seconds before the last one's end | Minutes later, by chance |
| From one world to the server's next | What plays goes on until the next world's own is there | It fades out |
| How loud | Half as loud as in Mindustry, so that shots and buildings are heard over it | As in Mindustry |

- Which track it is, Mindustry says: calm ones, dark ones while a core is damaged or many enemies are there, and a boss's own 8 to 15 seconds after its wave began. With `"always"` what
  plays then fades out for the boss's, once that has loaded. No track comes twice in a row, unless no other has loaded.
- **The way in has music** either way: `RodustryFirst` begins the main menu's track before the rest of the place is there, and the loading screen and the menu go on with
  it. Have the place's project tell the script which asset that is, or it waits for `RodustrySounds`: the attribute `RodustryMusic`, `"1234567"`, or with the
  seconds that it goes round between, `"1234567 1 68.2"`, as the pack has them. It plays as loud as the player last had the music in this place or in the one they come from
  (Roblox's teleport setting `RodustryMusic`, from 0 to 1). Who comes from elsewhere hears it at full volume until their files are there, a few seconds later.
  If those don't arrive, it stays as loud as in the place before, also in the game's settings.
- **Silence at a track's ends** needn't be played: a line of `RodustrySounds` has the second where the track begins, or `-`, and how long it plays, `music/game1 1234567 0 91`.
  Six of Mindustry's have some at an end, up to 5.7 seconds of it.
- **A player's own settings count first**: their music's volume, at 0 of which nothing is even loaded, and Mindustry's setting "Always Play Music", which leaves
  no pauses. The rules `disableMusic`, `musicVolume`, `ambientMusic` and `darkMusic` of a map or a round count too.
- A track that Roblox doesn't give, because it isn't your place's to play or was moderated, is passed over, and another comes.

#### What a player is told

| | `server:say(player, "Your clan has won the week.")` | `server:tell(player, "Clan points: +5")` |
|---|---|---|
| For | What has to be read | What needn't be |
| Where | Over the game, until they press OK. A long text can be scrolled | A line at the top of the screen, in the middle, beside the game's own boxes. It takes no click |
| How long | Until they press OK, also into the next round | 5 to 12 seconds, by its length |
| How much | 10,000 bytes | 160 letters are shown, and "..." for the rest |
| How many | Any number, over each other | Three under each other, and the oldest goes first |
| Not in a world yet, or in the main menu | It waits until they are in one | The same. It isn't seen while the player has hidden the interface |

For both:

- Ten texts of both kinds together can wait for a player who isn't in a world, and of more the oldest are dropped. Who leaves the place never sees what
  still waited.
- They never yield, so call them as a player comes to the place, or from `onEvent`.
- A text that is empty, longer than 10,000 bytes or not UTF-8 is an error.
- Mindustry's markup works: `[accent]gold[]`, `[#ff8800]orange[]`, and `[[` for a `[` that is one.
- **Roblox's text filter is yours to use** if a player wrote the text or a part of it, the name of a clan for example: the server shows it as
  you give it.

#### Name styles

`nameStyles` says at the start which there are, and `server:setAppearance` which player has which:

```lua
nameStyles = {
	gold = { colors = { "ffd700" } },
	sunset = { colors = { "ff8800", "ff69b4", "c9a0ff" } },
	wave = { colors = { "00ffff", "ffffff" }, moves = 4 },
},
```

```lua
-- After Server.start, which takes seconds: some players are there by then.
local function dress(player)
	server:setAppearance({ player = player }, { nameStyle = "wave" })
end
Players.PlayerAdded:Connect(dress)
for _, player in Players:GetPlayers() do
	task.spawn(dress, player)
end
```

- `colors` are one to eight, each a text of six digits, red, green and blue. One is the color of the whole name. Several go along it, the
  first at the first letter and the last at the last.
- `moves` is in how many seconds the colors go once around along the name, 2 to 60. Without it they stand still.
- A name has its style over the player's unit, in the list of players (Tab), where the game's chat says who comes, goes or calls a vote, and in
  Roblox's chat window. In both chats a moving one stands still. A player doesn't see their own name over their unit, as in Mindustry.
- A player keeps it through every round, also as they only watch, and until they leave the place. It is set anew on the next visit.
  Give it as they come to the place, as this script does, and the line that says they are here has it too. Many may have the same.
- **What can't be is an error at the start:** a color too dark to read on every floor, and the error names the nearest that isn't; and a style
  whose colors are all like that of one of Mindustry's teams, or the one that admins write in. An admin's name keeps its sign beside it,
  in the color that they chose. With `nameStyles`, `setAppearance` errors for an id that it doesn't have.
- Everyone else's name is as the game has it, and costs nothing.
- Roblox's chat window asks one function for all its names, `TextChatService.OnIncomingMessage`. The client sets it if there are `nameStyles`, or once a player gets a title.
  Of two scripts that set it only the later one counts, so leave it alone, or keep both out of the chat by setting it later. A
  script that shows the names itself finds them on every client, in the attributes `RodustryNameStyle` (the style's id) and `RodustryTitle` of the `Player`.

#### Skins

`skins` says at the start which there are, and `server:setAppearance` who has which on what they make:

```lua
skins = {
	forest = { colors = { "10160c", "3c4b2a", "8a9c62", "dfe8bd" }, pattern = "camo", paint = { "2a331c", "5a4a2b" } },
	lava = { colors = { "0b0708", "3a2a2a", "a58a80" }, pattern = "cracks", paint = { "ff5418", "ffd24a" }, glows = true },
	silver = { colors = { "202428", "e8eef2" } },
},
```

```lua
server:setAppearance({ player = player }, { skin = "lava", units = "lava", turrets = "forest" })
```

- `skin` is that of the unit the player is, `units` that of all units that come out of factories they built, and `turrets` that of the turrets they
  built. Each player's own things have their own skins, side by side, and those of who has none look as ever.
- `server:setAppearance({ team = "sharded" }, { units = "lava", turrets = "lava" })` is for the units and turrets of a team of which this server
  doesn't know who made them, such as those of a save or a campaign. Those of players who are known to have made theirs keep to what the player has.
- No image is uploaded for a skin: each player's own device paints the game's sprites in it. `colors` are two to six, each a text of six digits, from
  what is darkest in a sprite to what is lightest. `pattern` is painted over that, one of `camo`, `circuit`, `cracks`, `hive`, `shine`, `stars`,
  `stripes` and `tiger`, in the colors of `paint`, one to three. With `glows` the pattern shines instead of being shaded.
- The colors that say whose a unit is stay, and so do the strong colors by which one knows a turret, outlines, and what shines as a weapon heats up.
- A sprite is painted the first time that it is seen in a skin, beside the frames, and shows as it is for that moment.
- There can be 100. What can't be is an error at the start.

#### Titles

A title is a short word behind a player's name, such as a rank or what they have bought. It needs no option:

```lua
server:setAppearance({ player = player }, { nameStyle = "wave", title = "Champion" })
```

- It is one text of 1 to 16 letters, in light gray in every place, whatever style the name has. Brackets are only brackets: `"[VIP]"` shows as
  that. Line breaks and other letters that can't be seen, the game's icons, and a space before or behind it are an error.
- **`setAppearance` gives all of a player's looks at once.** To give a title to somebody who has a skin or a name style, name those again.
- It is where the name style is: over the unit, in the list of players and in both chats. Over the unit it is left out where it would go
  over the edge of the view or over another player's name, and in the list where the name leaves no room in its line. A chat
  has always room.
- If players write their titles themselves, filter each with Roblox's TextService before you give it: this doesn't.

#### The list of players

Tab, or its button on a phone, shows who plays. In a server's world Roblox's part is there for everyone, and a place does nothing for it: a
player's friends come first and have a mark, each has their Roblox picture with their unit in its corner, and a plus opens Roblox's own window
that asks somebody to be a friend. It opens only when the player presses it.

The server puts the name by which its world has a player in the attribute `RodustryName` of the `Player` while they are in the world. It is their
display name, or `@` and their user name while another there is shown by the same one.

`server:setStats` puts values of yours under a player's name there:

```lua
server:setStats(player, { { name = "Wins", value = 12 }, { name = "Rank", value = "Gold" } })
```

- It takes four at most, in the order in which they are shown. A name has 1 to 16 letters, and a value is a number or as short a text: what
  can't be in a title can't be in these. Anything else is an error. nil or `{}` takes them away.
- Each call gives all of them. They stay until the player leaves the place, in the world or not, and calling it never yields.
- They are values in the folder `leaderstats` of the `Player`, as Roblox has them, so Roblox's own list and your other scripts read them there. A place
  that makes `leaderstats` itself needs no `setStats`: the game's list shows the first four that are in it, by `IsPrimary` and `Priority`.
- The list of players is no place for texts that players write, unless you filter them first.

With **`robloxList = true`** players have Roblox's own list in place of the game's, for its tabs Friends and Global, which show an ordered data
store that you register in Creator Hub.

- At a computer Roblox draws it at the top right, over the minimap. So it isn't there from the start: Tab opens it, and closes it again. The
  game's own list is in the menu, as Player List, since only that one has the votes to kick somebody, an admin's tools, and Invite Friends.
- On a phone it is in Roblox's menu at the top left, and the game's button for players still opens the game's list.

#### Invites

A player in the server's world has a button Invite Friends, in the menu in the place of Host Multiplayer Game and in the list of players. It opens Roblox's own window, and is
only there if Roblox says that this player can invite (`SocialService:CanSendGameInviteAsync`). A place does nothing for it, and has
none if its `paused` leaves `"invite"` out.

`launchData` says what the friend who comes by it brings along:

```lua
launchData = function(player, friend)
	return "party:" .. partyOf(player)
end,
```

- It is asked each time, as the player presses the button and before the window opens, so the player waits for it. It may yield for a second
  or two. `friend` is the user id of whom the invite is for, or nil if the player has yet to choose, as in the window of these two buttons.
- If it fails, has no answer in 3 seconds, or answers with more than 200 letters or no text, the window opens without one, and the server's
  log has a warning.
- The friend's server has the text: `player:GetJoinData().LaunchData`, in the place where the game begins. `ReferredByPlayerId` there is the user
  id of who invited them, with or without `launchData`. Take the text for a wish: a changed client can have any in it.
- `onEvent` hears `inviteClosed` when the window is closed. **Roblox no longer says whom a player invited, or how many**, so
  it may have been nobody: give nothing for it. What to reward is a friend who comes, by `ReferredByPlayerId`.

#### Voice

Roblox lets players be heard from their characters, and the game has none: without this option nobody hears anybody. With `voice` those who
may talk do so equally loud wherever they are, `"everyone"` in the place or a `"team"` among itself.

- In Studio, enable the experience's Voice Chat (Experience Settings, Communication), and in `VoiceChatService` set `UseAudioApi` to Enabled and
  `EnableDefaultVoice` to false. The server warns if these two aren't so. A place for more than 100 players has no voice.
- Who may talk at all, and with whom, is Roblox's to say, by age and settings. Players mute themselves and others with Roblox's own buttons.
- Who joins or changes teams is heard by the right ones within a second. With `"team"` those who aren't in the world hear nobody, and nobody hears them.
  Those who only watch talk among themselves, and hear none of the teams.

#### Gamepads

A player with a gamepad and no mouse, as on a console, plays with a pointer of the game's own. To let consoles in, choose them in your experience's settings: Roblox asks for a
content rating too.

A window of your own over the game has the gamepad while Roblox has something of it selected (`GuiService.SelectedObject`): the game then
lets go of what was held and hears of no button. The game turns `GuiService.GuiNavigationEnabled` off as it meets the first gamepad, so turn it
on while your window is open, and back to what it was afterwards.

| Button | |
| --- | --- |
| Left stick | Moves the unit, or the view without one. In menus it moves the pointer, and in the research the tree |
| Right stick | The pointer. It comes to rest in a button, or in the middle of a tile that can be built on or mined |
| A, right trigger | The left mouse button |
| B, left trigger | The right mouse button. In menus B goes back |
| X | Picks the block under the pointer |
| Bumpers | The mouse wheel |
| Y | Control: with A it takes over a unit, with the bumpers it zooms while building |
| Left stick pressed, right stick pressed | Shift: commands units, or flies. R: turns a built block, with the bumpers |
| D-pad left and right, up and down | The block to build before or after, and the kind of blocks. In menus the pointer goes to the next button that way |
| Y held, and D-pad up, down, left, right | The map, pause, clear the plans, hold the building |
| View (Xbox), Create (PlayStation) | The game's menu |

#### How many schematics a player keeps

`mostSchematics` gives some players more room than others:

```lua
mostSchematics = function(player)
	return 10 + (player:GetAttribute("MoreSchematics") or 0)
end,
```

- It is asked when a player's files are loaded, and again whenever they want one more than its last answer allows. So more room
  counts at once: change what it returns, and the player only has to save again.
- When they are refused, `onEvent` hears `schematicsFull`: the moment to offer them more room.
- Who has more than they may, since you allow fewer now, keeps them all. They can use, copy, export and delete them, but neither add nor
  change one until they are within the limit. Nothing is ever deleted for a player.
- The player reads how many they may keep before anything is lost, and what they have just drawn stays in their hands to build with.
  Their schematics screen shows how many they have, `7/10`. Without a limit it shows nothing.
- The server decides, whatever a client says. What a map, a server's rules or a core brings along is no file of the player's
  and doesn't count.

#### Schematics in a store of your own

With `schematics` the game's schematics screen shows what you have, one collection for each player, and you hear of each change
before it counts:

```lua
schematics = {
	list = function(player)
		return { { id = "a1", text = "bXNjaAF4n..." } }
	end,
	save = function(player, id, name, text)
		if not mayHave(player, name) then
			return false, "This name is taken."
		end
		keep(player, id, name, text)
		return true
	end,
	rename = function(player, id, name, text)
		keep(player, id, name, text)
		return true
	end,
	delete = function(player, id)
		forget(player, id)
		return true
	end,
},
```

- `list(player)` returns all of theirs, a list of `{ id, text }`, and an empty one if they have none. It is asked once in a visit,
  as their game loads, so what you change in your store yourself they see on their next visit.
- `text` is what Mindustry's players copy and paste, with the name in it: `Rodustry.readSchematic` reads it ([Schematics](#schematics)).
  Keep it as it is. `id` is how you know it again: 1 to 64 letters, digits, `-` and `_`, no two alike for one player.
- `save` is for a new one, with an id that the server made up, and for one of yours that is another now, with your id. `rename` is
  for one where nothing but the name is another. Its `text` has the new name in it. Without a `rename`, `save` hears of those too.
- Each of the three returns `true` once it is done, or `false` and why, a text of 300 letters at most. The player reads that, and
  what they have is again what it was: a new one is gone, a changed one has its old name and blocks, a deleted one is back. Several
  that you refuse at once are one message, with the first reason.
- They may yield. A player's changes come one after the other, each some seconds after the player made it, and also as they leave:
  `player` may have left the place by the time you hear of the last ones, so go by its `UserId`.
- A function that fails, returns anything else or has no answer in 30 seconds has refused, in the game's own words, and the server's
  log has a warning. If it was `list`, the player reads that their schematics couldn't be loaded, and can't save or
  change any on this visit: none of what you have is lost for it.
- What `list` has that is no schematic is left out, with a warning. A player's machine gets the first 1,000, 4 megabytes together.
- `mostSchematics` counts here too, and says no before you are asked. A player who changes too much in too short a time, and what
  is no schematic, don't get to you either.
- Names, descriptions and labels are what a player typed. No text filter has seen them, for the
  game shows a player's schematics to nobody else. Filter them if you do.
- Settings and saves are `store`'s still, and nobody's if there is none. The schematics that it has from before are neither shown nor
  touched. To take them over, `store:load(userId)` has them: each file whose name begins with `schematics/` is one, and its bytes in
  Base64 are its `text`.

#### Packs of a place

A pack brings images and Instances for what the game has already. It is `{ name, planets?, sprites?, instances? }`: `sprites` is by the names of the game's sprites,
`{ image, width, height, left?, top?, pageWidth?, pageHeight? }` each, and `instances` a list. A player's client gets those whose content their world has.
`left` and `top` are for a sprite on a page of many. Such a page is taken to be 1024 by 1024 pixels, as `tools/upload` makes them: if yours has other sides, say
so in `pageWidth` and `pageHeight`, or its sprites show the wrong part of it.
**A skin** is images too: the sprite `dagger@gold` is what `dagger` looks like for whoever has the skin `gold` by `setAppearance`. It is as large as
the sprite's own image, and what a skin has no image for shows as it is.

As a ModuleScript in a folder, a pack returns the table, its Name is the pack's and its children are the `instances`.

These packs show the content of the game. New content is a content pack ([Packs](#packs)), an option of a round's world, and brings
its sprites itself. The game's sounds are in neither: `tools/sounds` puts them into the module `RodustrySounds` ([Your project](#your-project)).

**Content that a save or a map's file brought** has no sprites, for they aren't in the file: it shows as the sprite of an error. If your rounds have
content packs and your server goes on from saves, give the same sprites here too, by their names in the game:
`["dp-tin"] = { image = "rbxassetid://1", width = 32, height = 32 }`. Players get those in every world that has content of its own. Where the
world's own packs have a sprite of that name, it is theirs.

**A pack that can't be is an error as the server starts**, which names the pack and what of it, for a player's machine would only show nothing:

- In the option `packs`: a field that isn't one, two packs of one name, a planet that isn't `"serpulo"` or `"erekir"`, a sprite that the game doesn't have (a
  skin's is the game's name and `@gold`), an `image` that is no asset of Roblox's (`"rbxassetid://123"`), a side that is no whole number from 1, a sprite
  that is outside of its page, and an Instance that isn't Archivable. `Server.packsIn` says which ModuleScript can't be read.
- In a content pack: all that is an error of `createWorld`, what the world has `warnings` of, and an `image` that is no asset. In a later round
  that round isn't played but the last one again. The server's log says why, and so does `server:nextRound`.
- Whether there is such an image, and whether your game may show it, only Roblox knows, on a player's machine.

#### How much a server does for its players

The server was tried with 30 simulated players (`tools/place`), not yet with as many real ones. These limits are there so that
no player costs the others the game, and none can be set:

- In that trial, two minutes of survival, each player was sent some 12 KB a second. What changes in the world is sent some five times a second, and less often where that is much.
- Of players who all come at once, five get the world at once, and one more in each tick after it. Nobody waits for them.
- A player's machine may send 120 intents and 128 KB a second. Of what a player does, but for moving and building, the server
  takes 64 KB at once and 8 KB a second. The rest is dropped, and their client shows the building as it is.
- A player may enter the world three times in a row, and then once in ten seconds.
- What a player had is let go when they leave the place: their seat, looks and texts at once, their files once they are saved.

#### How it runs for your players

A player's phone may show 10 frames a second where your computer shows 60, and nobody tells you. With `frameReport = { seconds = 60 }`, by a message
too, each client counts its frames by what it shows, and you hear of them as an event. It costs a client some millionths of a second a frame, and nothing at all without the option.

| Field of the option | |
|---|---|
| `seconds?` | How many seconds are between two reports of a client: 60 at least, and 60 if nil. |
| `shows?` | `true`: every player has the numbers on their screen. For you alone, see below. |

A client reports at most once in that time, and once more as its player leaves something that ran badly: that stood for two seconds or
more with fewer than 30 frames a second, or with a frame of over half a second. What a player saw in the last seconds before they left the place isn't told.

```lua
{
	type = "frameReport", tick = 5400, player = "12",
	input = "touch", display = "small", screen = 360, quality = 0, memory = 1000,
	seconds = 60.1,
	states = {
		{ state = "fight", units = 50, buildings = 250, seconds = 41.3, frames = 1105, middle = 33.4, p95 = 61.2, p99 = 118.5, worst = 412.7,
			over33 = 640, over100 = 14, over500 = 0, script = 17.9, renderCpu = 11.2, renderGpu = 8.3 },
		{ state = "world", dialog = "research", units = 10, buildings = 250, seconds = 18.8, frames = 1120, ... },
	},
}
```

| Field of the event | |
|---|---|
| `player` | Their user id, as in every event. **Don't keep the numbers with it**: what you want to know is how it runs, not for whom. |
| `input` | What they play with: `"touch"`, `"mouse"` or `"gamepad"`. |
| `display` | How large Roblox says the screen is: `"small"` (phones and tablets), `"medium"` (laptops and monitors) or `"large"` (a television). |
| `screen` | Its shorter side in Roblox's pixels, as the largest of 0, 360, 480, 720, 900, 1080, 1440 and 2160 that it reaches. |
| `quality` | The level of graphics that the player has set in Roblox's menu, 1 to 10, or 0 if Roblox chooses. Which one it has chosen no script can read. |
| `memory` | What Roblox uses in MB, as the largest of 0, 500, 1000, 1500, 2000, 3000, 4000 and 6000 that it reaches. How much the device has no script can read. |
| `seconds` | How long the states took together. |
| `states` | A list of 12 at most, the longest first. What lasted less than a second is only among them if it had a frame of over 100 ms, and else is counted on for the next report. |

`input`, `display`, `screen`, `quality` and `memory` are nil if Roblox doesn't say. Each of `states` has:

| Field | |
|---|---|
| `state` | `"loading"`: from the first frame of the game's own until it is up. `"change"`: a loading screen stands, as on the way into a world and from one to the next. `"menu"`: the main menu. `"world"`: a world. `"fight"`: a world with an enemy's unit on the screen, and no dialog. `"watching"`: they [only watch](#who-watches). `"backdrop"`: a [world behind a menu](#a-world-behind-a-menu) of your own. |
| `dialog` | The dialog that is open over the main menu or a world, or nil. The names are Mindustry's own: `"paused"` (the menu in a world), `"settings"`, `"research"`, `"planet"` (the map of the planets), `"database"`, `"schematics"`, `"restart"` (the end of a game), `"content"` (what a block or a unit is), `"minimapfrag"` (the large map), `"logic"`, `"controls"`, `"language"`, `"join"`, `"custom"`, `"load"`, `"host"`, `"maps"`, `"editor"`, `"mods"`, `"about"`, `"admins"`, `"bans"`, `"traces"`, `"effects"`, `"picker"`, `"fullText"`, `"campaignRules"`, `"campaignComplete"`, and `"other"` for any that has none, as a question has. |
| `units` | How many units were on the screen, as the largest of 0, 1, 10, 25, 50, 100, 200 and 400 that it reaches. Without a dialog each of these is a state of its own. Nil without a world. |
| `buildings` | The same for buildings, about, and their mean: 0, 1, 50, 100, 250, 500, 1000 and 2000. |
| `seconds`, `frames` | How long, and how many frames in it. `frames / seconds` are the frames a second. |
| `middle`, `p95`, `p99`, `worst` | How long a frame took, in ms: half of them took no longer than `middle`, 95 and 99 in 100 no longer than `p95` and `p99`. The first three are within 2 in 100, and `worst` is as it was. |
| `over33`, `over100`, `over500` | How many took longer than 33, 100 and 500 ms. |
| `script` | How much of a frame was Rodustry's own script on RenderStepped, in ms, the mean. |
| `renderCpu`, `renderGpu` | What Roblox says that drawing took of the processor and of the graphics card (`Stats.RenderCPUFrameTime` and `RenderGPUFrameTime`), in ms, the mean. Nil where it says nothing. |

- While the player has another window in front nothing is counted, nor is a frame of over ten seconds: that is a device that slept.
- A client says it of itself, so a changed one can say what it likes, but only in this form: these names, these steps, numbers that go together, and no more
  often. Anything else you don't hear of. Nothing in it is a player's own text.
- An event has up to 3 KB as JSON, and a full server sends some each second. So keep sums, not events. They are small whatever comes, for there are only so many states:

```lua
local sums = {}
local ADDS = { "seconds", "frames", "over33", "over100", "over500" }

local function onEvent(event)
	if event.type ~= "frameReport" then
		return
	end
	for _, one in event.states do
		local name = `{event.input or "?"} {one.state} {one.dialog or ""} {one.units or ""}`
		local sum = sums[name]
		if sum == nil then
			sum = { reports = 0, seconds = 0, frames = 0, over33 = 0, over100 = 0, over500 = 0, script = 0, slow = 0 }
			sums[name] = sum
		end
		for _, field in ADDS do
			sum[field] += one[field]
		end
		-- A mean counts for as many frames as it is of. Divide by frames again to read it.
		sum.script += one.script * one.frames
		sum.reports += 1
		-- 95 in 100 can't be added up, but how many players had it bad can.
		sum.slow += if one.p95 > 50 then 1 else 0
	end
end
```

Once in some minutes, and as the server closes, add them to those in a data store (`UpdateAsync`) and begin new ones. Leave the name of your release in the key, and
you see what an update did.

**For a developer** the same numbers stand in a line at the bottom of the screen, those of the state that is on it, since the last report:
for everyone with `shows`, or for one player while their attribute `RodustryFrames` is `true` (`player:SetAttribute("RodustryFrames", true)`, from your
server or in Studio's Properties). Both need the option `frameReport`.

#### A server that is found early

A player's game waits for `Server.start` to be over before it loads anything: until then there is no server to ask. With `early` the server can be found
as soon as its options are seen to be right, and answers what a game asks as it loads (its files, the player's own, what the place says of the way in).
The game loads while the first world is made, and its player is in that world two updates after it is there.

If that world can't be, `start` is an error as ever, and you call it again with something else. The players who came by then wait for that one, behind the
loading screen, which has a button for whoever won't. They have read the first start's options by then: give the next one the same `store`, `schematics`, `packs`,
`straight`, `menu`, `paused`, `nameStyles` and `skins`. What the world is made of, and all functions, are the newer start's.

### A campaign's server

A server can play one player's campaign, or a group's ([The campaign](#the-campaign)): one sector at a time, with everyone who is
there. In a private server this one plays its owner's. In any
other, such as one that a lobby reserved ([A whole script](#a-whole-script)), it plays that of the first who comes, so have the lobby send the owner before their friends:

```lua
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local Server = require(ServerScriptService:WaitForChild("RodustryServer"))

-- Whose campaign it is: the owner's of a private server. Any other has none, and is for the first who comes.
local owner = game.PrivateServerOwnerId
if owner == 0 then
	local first = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
	owner = first.UserId
end

local server = Server.start({
	name = "A campaign",
	campaign = {
		isOwner = Server.admins(owner),
		planets = { "serpulo" },
		store = Server.campaignStore(`player_{owner}`),
	},
})
```

| Field | What it is |
|---|---|
| `isOwner(player)` | Whether the campaign is theirs: they research, launch and go to other sectors, in the game's own tech tree and planet map. Everyone else plays along. It can be true of more than one. Nobody's, if nil. Asked each time a player enters. While it has no answer they wait, and if it fails they aren't one. An owner gets in when the server is full. |
| `planets` | `"serpulo"` and `"erekir"`: both, if nil. |
| `store` | Where the campaign is between servers: nowhere, if nil. |
| `state`, `sector` | For a campaign that the store doesn't have yet: a `state` to go on with, a new campaign if nil, and the sector to begin on. |
| `seed` | As `createWorld`'s. |

- **It can begin at once.** With `straight = true` ([How players come and go](#how-players-come-and-go)) no option more is needed: a campaign that has
  nothing yet begins in the first sector of the first of its `planets`, and its owner is there as soon as their game has loaded, in the
  core, with Mindustry's own tutorial. No menu, no list of planets, no question for a difficulty.
- **It needs the game's own files** in the place, `ServerStorage.RodustryFiles` (`tools/files`): the sectors' maps and the enemies'
  base parts.
- **The whole campaign is one round.** Going to another sector ends none: whoever is there comes along, and `onEvent` hears
  `world` and `sectorStarted`. The world stands still while nobody is in it, and so does the rest of the planet.
- **It is saved** as a sector begins, is captured or lost and as something is researched, half a minute apart at least,
  every two minutes, and as the server stops or closes, whatever your script does. One that closes while the campaign still
  loads lets go of it, and `start` errors. That takes the server about as long as a save of the sector's map.
- **One server at a time plays a campaign.** `Server.campaignStore(id, name?)` is a data store, `"RodustryCampaigns"` if it has no
  name, and `id` the campaign's own, up to 30 letters. While another server has it, `start` waits ten seconds for it, and then it is
  an error, `"another server plays this campaign"`: bring the player there, or start something else. A server that crashed has it for
  five more minutes. What was saved last is there whatever happens to a save. To delete a campaign, remove the key
  `campaign_<id>` and those that begin with `campaign_<id>/`.
- **A store of your own** is a table with two functions, which may yield, and error when it can't be done now. `store:load()` returns
  the state, or nil if there is none, and errors if another server plays it. `store:save(state, leaving)` keeps it, and returns `false`
  if another server has it by now. It is called every two minutes at least, with nil in place of a state that is the same as the last
  one, and with `leaving` when this server is done with it.
- **If the game fails**, the next world is the campaign as it was saved last.
- **`server:nextRound(options)`** plays another world in between. The next round after that is the campaign again, where it was
  left.
- **A campaign that you give `nextRound`**, `{ campaign = { state = theirs }, planets = { "serpulo" } }`, is the server's own from the
  moment that the old world is gone, with its `planets` and `seed`: in `saveCampaign()`, after a fault of the game, and in the
  store from its next save on. So a server can start with an empty campaign and get its host's as they come. If the given one can't be
  made, `nextRound` returns `false`, and the server plays its last world, and its own campaign, as before.
- **If you keep the campaign yourself**, without `store`, call `writeCampaign()` every few minutes, and `saveCampaign()` as the owner leaves and as the
  server closes, and keep what isn't nil: it is what `state` takes. [Why both](#saving-without-a-jerk). Of `saveCampaign()`:
  - While a world is being made, as in a launch, it gives at once the last whole campaign that the server has kept, up to two minutes
    old, or nil if there is none: the one from before the launch.
  - It is never another campaign than the one given last. Until the server has saved that for the first time, up to two minutes after
    `nextRound`, it gives while a world is being made the `state` that you gave, or nil for a new campaign.
  - It is nil if no campaign is played, and when its world has failed.
  - Only as Roblox closes the server does it wait for the sector that is being made, 15 seconds at most, so that a launch isn't lost. It
    knows of that only if your `BindToClose` was connected after `Server.start`. Else call `server:status()` first, as here, which waits in any case:

  ```lua
  game:BindToClose(function()
  	server:status()
  	local state = server:saveCampaign()
  	if state ~= nil then
  		keep(state) -- yours: a data store, say
  	end
  	server:stop("The server is closing.")
  end)
  ```

What players write goes through the text filter as everywhere: the name that an owner gives a sector, and the texts in the blocks
that a launch brings. One that isn't taken is left out, and the launch goes.

The demo place is such a server if the attributes of its `ServerStorage` say so: `roblox/demo/server.server.luau` has them.

### Saving without a jerk

`save()` and `saveCampaign()` answer at once, and the game stands still for as long as that takes: in a large base seconds, which everyone sees. `writeSave()` and
`writeCampaign()` give the same, but yield, and most of the work is done in some ms after each update. The world itself is still written in one go, in one tick. In a base of
15,000 buildings that is 0.2 seconds, where `saveCampaign()` takes 3.6 (measured with Lune), and shorter the more of a base is walls.

| | `save()`, `saveCampaign()` | `writeSave()`, `writeCampaign()` |
|---|---|---|
| When | As the server closes, as an owner leaves, before `nextRound` | Every few minutes, while the game goes on |
| Waits | No. Only `saveCampaign()` may, as Roblox closes the server ([above](#a-campaigns-server)) | Until it is written: a second or a few, longer if the server can't keep up |
| Which tick | The one of the call | One after the call, all of it. The rest of the wait is to make it small |
| Nil | If there is nothing to give | Then, too, and if the world ends or becomes another meanwhile: a new round, a launch to another sector, a fault, `stop` |
| Can't be written | An error | An error. The next one is written in one go |

- Nil from the second pair is no fault: keep the save that you have, and ask again.
- Whoever asks while one is being written gets that one, unless its tick is already past: then the next one, so what you get is never older than your call. With a `store` it is shared with the
  server's own saves, and `writeCampaign()` doesn't put them off.
- Don't wait for these in `BindToClose`. Roblox gives a server 30 seconds, and the updates that they are written after may have ended.

```lua
task.spawn(function()
	while task.wait(180) do
		local ok, state = pcall(server.writeCampaign, server)
		if ok and state ~= nil then
			keep(state) -- yours: a data store, say
		end
	end
end)
```

### By messages

A place can have the server without one `require` of Rodustry's, as a program of its own that runs beside the place's scripts. Put `roblox/messages` into your project besides `RodustryServer`, in place of a script that starts it:

```json
"ServerScriptService": {
	"RodustryServer": { "$path": "rodustry/roblox/server" },
	"RodustryMessages": { "$path": "rodustry/roblox/messages/server.server.luau" },
	"MyServer": { "$path": "server.server.luau" }
}
```

It makes a folder `RodustryMessages` in `ServerStorage`, with two BindableFunctions and a BindableEvent, and waits:

```lua
-- server.server.luau
local ServerStorage = game:GetService("ServerStorage")
local messages = ServerStorage:WaitForChild("RodustryMessages")

local function ask(what, ...)
	local answer = table.pack(messages.Ask:Invoke(what, ...))
	if not answer[1] then
		error(answer[2], 0)
	end
	return table.unpack(answer, 2, answer.n)
end

messages.Question.OnInvoke = function(what, userId)
	if what == "mayEnter" then
		return userId ~= 13, "Not you."
	end
end
messages.Told.Event:Connect(function(what, about)
	if what == "event" and about.type == "joined" then
		ask("setAppearance", { player = about.player }, { nameStyle = "gold" })
	elseif what == "left" then
		-- about is the user id of a player who is done here
	end
end)

ask("start", {
	playlist = { mode = "survival", seed = math.random(1, 1e9) },
	name = "My place",
	store = true,
	straight = true,
	nameStyles = { gold = { colors = { "ffd700", "fff3a0" } } },
	leaves = true,
	questions = { "mayEnter" },
})
```

- **`Ask:Invoke(what, ...)`** returns `true` and the answer, or `false` and why. `what` is `"start"`, or one of the functions that `start`
  returns ([The server](#the-server)): `"status"`, `"players"`, `"save"`, `"campaignStatus"`, `"saveCampaign"`, `"writeSave"`, `"writeCampaign"`, `"nextRound"`, `"letOut"`,
  `"watch"`, `"look"`, `"prepare"`, `"say"`, `"tell"`, `"setAppearance"`, `"setStats"` and `"stop"`. They take, return and wait for what those do. What doesn't wait there answers at once here too.
- **`"start"`** takes the same options, but for the functions among them. In their place: `playlist`, what `Server.playlist` takes; `admins`,
  user ids as `"12, 34"`; `store`, `true` or a data store's name, and left out for none; a campaign's `store`, the id that `Server.campaignStore` takes; `leaves`,
  whether you hear `"left"`, as `onLeave` does; and `questions`, those that you answer. `packs` are the ones in `ServerStorage.RodustryPacks`.
  An option that is a function there, such as `mayEnter`, is an error here, also as `true`: name it in `questions`.
- **`Question.OnInvoke`** is yours to set, before you start: `"mayEnter"`, `"isAdmin"`, `"mostSchematics"`, `"launchData"` and `"isOwner"` (a campaign's), each with a
  user id, answered as the function of that name does, and `"round"`, with a round's number, answered as `rounds` does, in place of a
  `playlist`. `"listSchematics"`, `"saveSchematic"`, `"renameSchematic"` and `"deleteSchematic"` are the four functions of `schematics`
  ([Schematics in a store of your own](#schematics-in-a-store-of-your-own)): a user id, then what those take. Whoever answers one of them answers them all, but for
  `"renameSchematic"`, which may be missing. It is only asked what `questions` has.
- **A round of a playlist**, `{ playlist = { mode = "survival", seed = 3 }, round = 2 }`, can be the answer to `"round"`, and what `"nextRound"`
  takes: the first, if it doesn't say which.
- **`Told.Event`** says `"event"` and an event, and `"left"` and a user id. You may hear it late, though always in its order: where
  `Workspace.SignalBehavior` is `Deferred`, as in a new place, Roblox calls your function some time after the event. So news of the old
  world can still come after `"nextRound"` has returned. The event `"world"` is where the new one's begin.
- **The game is loaded at once**, which takes a server some seconds, so that it is there by the time you start it. If your place may never need
  it, give the script the attribute `RodustryLater`, `true`, in your project (`"$attributes": { "RodustryLater": true }`): then it is loaded as you start it.
- **A message is data**: texts, numbers, booleans, buffers, and tables of them, either a list or by names. A player is their user id. One
  with a function in it is refused. Roblox copies whatever goes over, so neither side holds anything of the other's.

Why: the GPL asks for a whole program's source once the program is given to someone. In the GNU project's reading, modules that call each
other and share their tables are one program, and programs that only send each other data usually are two, unless what they send
is their inner structures ("What is the difference between an aggregate and other kinds of modified versions?", in its FAQ on
the GPL). These messages are few and plain for that reason. If your own server code is to stay yours, keep it at this distance, keep
it out of what players are sent, and ask a lawyer.

### Whose work it is

Rodustry is free software under the GNU GPL, version 3, and so is what you make of it: code, art and maps of Mindustry's, and
Rodustry's own. A place sends its players a copy of the client, `src` and the images, so they have the license's rights to it. Nobody here
is a lawyer, but this much the license plainly asks:

- **They can read whose work it is, that there is no warranty, and the license itself.** The About screen has all three, and one
  such place is enough. Every player gets to it ([How players come and go](#how-players-come-and-go)).
- **They can get the source of exactly what you gave them.** If you use a release of this repository as it is, name that release in `source`.
  If you changed anything, publish yours under the same license, and name that.
- **On your place's page a sentence is enough**: that it is built on Mindustry by Anuke, unofficially, under the GPL-3.0 and without
  warranty, and that the credits and the source are in the game's menu. The license doesn't ask for more there.
- **Roblox allows no address of another site**, in the place or on its page, nor other efforts to send players to one (its Community
  Standards, "Directing Users Off-Platform"). So name the project and the release instead of linking to them. The License screen, which
  has the GPL and below it Arc's Apache License 2.0, leaves out the addresses in their texts, and says so.
- **It isn't Mindustry.** The license covers the code and the art, not the name or the logo. Don't call your place by that name or
  show the logo, and say that it is unofficial.
- Sounds and music aren't in this repository. Of Mindustry's you may use 15 tracks, by Anuke under the GPL-3.0, and one sound, by Iwan
  Gabovitch, in the public domain. `data/sounds/terms.json` names them and says of each other file why not (`LICENSES.md`). Don't upload
  the others: some are another's to sell, and of most nobody has said whose they are. With `tools/sounds`' pack the About screen says whose
  its music and sounds are.

What only your server runs is not given to anyone. Whether your own scripts there are still one work with Rodustry's is a question of how
close they are to it: [By messages](#by-messages) is about that.

### Which names are yours to use

- `Server`, what `require(RodustryServer)` returns: `start`, `playlist`, `dataStore`, `campaignStore`, `packsIn`, `admins`, and `MENU` and `PAUSED`, the lists of the
  menus' entries, and `Ahead.load` of its child `Ahead` ([A world behind a menu](#a-world-behind-a-menu)). Of what `start` returns, the seventeen functions of [The server](#the-server).
- `ReplicatedStorage.Rodustry.api`, on the server: this module ([The module](#the-module)), for `readPack`, `readMap` and the like. The
  server's world is its one world, and is `Server`'s to change: `createWorld` of your own would fail while it is there.

- In `ServerStorage.RodustryMessages`, if `roblox/messages` is in the place: `Ask`, `Question` and `Told`, with the messages of [By messages](#by-messages).

Everything else under `roblox` and `src` is Rodustry's own and changes without notice: the other modules in `RodustryServer`, all of
`RodustryShared` and `RodustryClient`, the fields of what `start` returns, and what goes over the remotes.

These names are taken: in ReplicatedStorage `RodustryRemotes`, `RodustryFiles`, `RodustryPacks`, `RodustryPrinted`, `RodustryKept`, `RodustryKeep`, `RodustryInvite` and `RodustryFrameReport`, which the
server makes there, in a player's PlayerGui `Rodustry`, `RodustryArriving`, `RodustryFrames`, `RodustryLayer`, `RodustryPacks`, `RodustryPrompt`, `RodustryTyping` and `RodustryWaiting`, and on a `Player` the attributes
`RodustryNameStyle`, `RodustryTitle`, `RodustryName`, `RodustryHeld` and `RodustryFrames`. `leaderstats` under it is there if you call `setStats`.

## The API by itself

`src/api` is the game without Roblox: a server of your own, a bot or a test makes a world, lets it run and gives it what players want to
do, and a client of your own reads what that server sends. A place with Rodustry's server makes no world itself, and needs of this only what [The server](#the-server)
points to. Of the port's modules it is the only one that other code may require by itself, and the
tables that it hands out are frozen.

```lua
local Rodustry = require("path/to/src/api")

local world = Rodustry.createWorld({
	map = {
		width = 100, height = 100, floor = "stone",
		ground = { { x = 20, y = 20, x2 = 24, y2 = 24, overlay = "ore-copper" }, { x = 90, y = 90, overlay = "spawn" } },
		blocks = { { block = "core-shard", x = 10, y = 10 } },
	},
	mode = "survival",
	rules = { waveSpacing = 3600, loadout = { copper = 500 } },
	planets = { "serpulo" },
	seed = 42,
})
world:step(60) -- a second
for _, event in world:events() do print(event.type, event.tick) end
world:close()
```

## The module

| Field | What it is |
|---|---|
| `upstream` | The pinned upstream versions (`src/core/Upstream.luau`): `MINDUSTRY_TAG`, `MINDUSTRY_COMMIT`, `ARC_COMMIT` and their repos. |
| `readPacket(data)` | On a client: what a server's buffer says ([Clients](#clients-what-the-server-sends-as-bytes)). |
| `packetReader()` | On a client: the same, for one that is sent deltas ([Clients](#clients-what-the-server-sends-as-bytes)). |
| `createWorld(options)` | Makes a world and starts its game. An option that can't be is an error that says which and why, and leaves nothing behind. |
| `loadWorld(data, options?)` | Makes a world that goes on where a save left off ([Maps and saves](#maps-and-saves)). `options` is `{ seed? }`. |
| `readMap(data)` | What a map's file or a save says of itself, or `nil` and what is wrong with it. |
| `mapSuits(data, mode)` | Whether a map's file is one for `"survival"`, `"attack"`, `"sandbox"` or `"pvp"`, as upstream decides which maps it offers for a mode: `attack` and `pvp` want cores of two teams, and `survival` a place where waves begin. It reads the whole map, which takes about half a second. |
| `useFiles(read)` | Before the first world: how to read the game's own files. `read(path)` returns the bytes of a file of Mindustry's `core/assets` (`"baseparts/x.msch"`), or `nil`. Worlds play without, but for what needs one, which says so. |
| `banBlocks(names)` | While no world is open: the blocks, a list by name, that the worlds from here on don't have, whatever their options, their map, their save or their campaign say. Nobody can build one, `readSchematic` leaves it out, and what stands of it is taken down as a world begins. A world is refused if one of them is no block, a core, or one that nobody builds. `{}` for none again. A client has to know them too: it puts each name in `Rules.nowhere` (`src/core/game/Rules`), as `roblox/client` does. A map's own world processors can still set one. |
| `setRest(run)` | What `createWorld` and `loadWorld` call as they go, many times a second, or nil for nothing. Roblox stops a script for good that runs about ten seconds without a pause: have `run` do a `task.wait()` when the last one is 0.1 s ago. Set it to nil once the world is there, for a step may call it too, and do nothing with the world meanwhile. `Server.start` ([Places](#places)) sees to all of this. |
| `settleClasses()` | Once, after a server's first `createWorld`: a tick takes up to a tenth less from then on, in this and every later world. The game plays the same. Not for a test that replaces a method of a class: the classes below it no longer see that. |
| `readSchematic(text)`, `writeSchematic(schematic)` | Mindustry's schematics, as plain data and back ([Schematics](#schematics)), or `nil` and what is wrong. |
| `readPack(text)` | What a content pack says of itself ([Packs](#packs)), or `nil` and what is wrong with it. |

A Luau VM holds one world at a time, because the port keeps its game in statics, as upstream does. Close one before you
create the next. The first takes a second or two, for the content; the others only as long as their map (0.07 s for 100 by 100).

## Options

What a world is made of is one of four: a `map` to make, a `map` that is a file's bytes, a `mode` of Rodustry's own, which
brings its maps, or a `campaign`.

- `map`: a buffer of one of Mindustry's map files ([Maps and saves](#maps-and-saves)), or what to make one of. Positions are tiles,
  from 0, and names are upstream's (`"core-shard"`).
  - `width` and `height`: 1 to 800, the longest side upstream's editor makes.
  - `floor`: the floor everywhere (`"stone"`).
  - `ground`: a list of `{ x, y, x2?, y2?, floor?, overlay? }`, a tile or a rectangle each. An ore and the enemies' `"spawn"`
    are overlays.
  - `blocks`: a list of `{ block, x, y, rotation?, team? }`, put down in order. `rotation` is 0 to 3, from the right,
    counterclockwise. `team` is `"sharded"` unless said. A block that sticks out of the map is refused.
- `mode`: upstream's `Gamemode`, `"survival"` (the default), `"sandbox"`, `"attack"` or `"pvp"`, or one of Rodustry's own,
  `"hexPvp"` or `"towerDefense"`, which take other options ([Rounds](#rounds-hex-pvp-and-tower-defense)).
- `campaign`: upstream's campaign with this server as its host ([The campaign](#the-campaign)).
- `rules`: fields of upstream's `Rules`, set after the mode's: numbers, booleans and strings, `defaultTeam` and `waveTeam` by
  name, `loadout`, amounts by item, and `teams`, a team's own rules by its name
  (`{ crux = { buildAi = false } }`, upstream's `TeamRule`). The waves are upstream's default ones, or the map file's.
- `planets`: the planets whose content the world allows. Blocks and units that none of them has are banned: nobody can build
  or make one. What the map itself puts down isn't checked. Every planet's content if nil.
- `packs`: content packs, a list of JSON texts ([Packs](#packs)).
- `seed`: a whole number, 0 to 4294967295 (1). The same seed, options, intents and steps give the same game.

## A world

It is a frozen handle that holds nothing. What its methods return is frozen too, all the way down.

| Method | What it does |
|---|---|
| `step(ticks?, length?)` | Runs the game on by that many ticks (1), sixty of which are a second, in updates of `length` ticks each ([Steps](#steps)). |
| `join(options)`, `leave(id, reason?)`, `players()` | Lets a player in or out, and lists those who play. A `reason`, a text, is shown to the one who is out. |
| `watch(id, watches)`, `watchers()` | Says anew what somebody may see who only watches, and lists those who do ([Watching](#watching)). |
| `packets(id, enough?)` | The bytes for a player's client since the last call ([Clients](#clients-what-the-server-sends-as-bytes)). |
| `apply(id, intent)` | Does what a player asks, or says why not. |
| `startRound(which?)`, `hexes()`, `views()`, `look(places)` | For modes that play in rounds ([Rounds](#rounds-hex-pvp-and-tower-defense)), and for [the show](#the-show). |
| `campaign()`, `saveCampaign()` | What there is of a campaign, and all of it as a buffer ([The campaign](#the-campaign)). |
| `captureCampaign(ahead?)` | The same as `saveCampaign()` gives now, by a function that you call when there is time for it. With true it is written in slices, too ([The campaign](#the-campaign)). |
| `status()` | `tick`, `wave`, `waveCountdown` (ticks), `enemies`, `gameOver`, `paused`, `units`, `buildings`, `teams`, those with a core, and `round` in a mode that plays in them. |
| `events()` | What happened since the last call, in order. |
| `schematicPlans(schematic, x, y, rotation?)` | What to build for a schematic ([Schematics](#schematics)). |
| `setAppearance(target, look)`, `appearance(target)` | The skin and the name style that clients show something with, and a player's title ([Appearance](#appearance)). |
| `packs()` | The content packs in it ([Packs](#packs)). |
| `hash()` | A string that stands for the whole state. Worlds with the same one are the same game, and stay so if stepped alike. |
| `save()` | The game now, as a buffer of a file that `loadWorld` and Mindustry read ([Maps and saves](#maps-and-saves)). |
| `capture(ahead?)` | What `save()` gives, as `captureCampaign` has it of a campaign: a function that gives the file, to the byte `save()`'s of the tick in which `capture` returned. |
| `idle(milliseconds)` | For a world that stands still because nobody plays, while someone watches ([Watching](#watching)): sends those who are in what is due after so long. The game doesn't go on, and is paused to them. |
| `isClosed()`, `close()` | Ends the world. Every other method errors from then on. |

Events have a `type` and the `tick` they came in:

- `wave`: a wave came. `wave` is the number of the next one, as upstream counts.
- `teamOut`: `team` lost its last core.
- `joined`: `player` (the host's id) is in, on `team`. For one who only watches it has `watcher = true`, and `watches`, whom they follow.
- `left`: `player` is out, with the `reason`: `"left"`, what the host gave `leave`, or why they were kicked. It has `watcher` and `watches` too.
- `watches`: `player`, who only watches, now follows `watches`, or nobody if that is `nil`. `before` is whom they followed ([Watching](#watching)).
- `blocksBuilt`: what a `player` of `team` has finished, `blocks`, how many by a block's name: `{ conveyor = 40, duo = 2 }`. It comes a second
  after the first of them at most, and once a second for one player, however much they build. A core that was made larger is in it, and a
  derelict block that was repaired. What units build by themselves isn't. Whoever takes a block down and builds it again is told of twice,
  so for a goal that counts blocks, count kinds or what stands.
- `unitBuilt`: a factory, a reconstructor or an assembler made a unit in a team that somebody plays in. `unit` is its id, `unitType` its type's
  name, `block` what made it and `team` whose it is. `player` is who built that block or set what it makes, whoever did so last, and
  nil if nobody did since the world began or they are gone. It also comes when a player gets a unit of another type from their core,
  `block`, for the first time, as after `core-foundation`: it is `player`'s. The one they come into the world with isn't told.
- `chat`: what `player` wrote, as they wrote it. `text` isn't filtered: filter it before anyone sees it.
- `roundOver`, once a world: the `winner`, the `wave`, and `placements`, a list of places from first to last, each a list of
  teams. After the winner come the teams that still have a core, then those that are out, the last to go first. Teams that
  went in the same tick share a place. The world can still be stepped.

### Steps

`step` runs one update for each tick. A `length` of 2, 3 or 4 has each update take as many ticks at once, and the last what is
left: `step(60, 4)` is a second in 15 updates, `step(3, 3)` one update of 3 ticks. Mindustry's own server does the same when it
is late, up to 4 ticks (`Vars.maxDeltaServer`), and the port plays such updates as Mindustry does. A longer one costs little more
than one of a tick, so it is how a server that is too slow keeps up:

```lua
-- The ticks that are due: 1 while it keeps up. What is later than 4 is lost.
local due = math.min(ticksDue, 4)
world:step(due, due)
```

`Server.start` does more. If the server can't keep up for a second, each update has 2 ticks, or 3 if that isn't enough, and they come evenly:
30 or 20 a second, with as many ticks a second as ever. Once shorter ones would fit again for some seconds, it goes back. It goes by what the
updates took, so a server that keeps up always has updates of one tick. `server:status().length` says how long they are now.

- Everything the API tells counts ticks, however long the updates are: `tick`, `waveCountdown`, a round's `elapsed` and `left`.
  What comes within an update has the tick it ends on, so a wave can come up to 3 ticks late.
- **The same ticks in updates of another length are another game**, with another `hash()`. To play a game again, write down the
  arguments of every `step` among the intents, in order, and give both back:

```lua
local record = {}
local function step(ticks, length)
	table.insert(record, { step = { ticks, length } })
	world:step(ticks, length)
end
local function apply(player, intent)
	table.insert(record, { player = player, intent = intent })
	return world:apply(player, intent)
end

-- Later, in a world of the same options and seed. Who joins and leaves belongs in the record too.
for _, entry in record do
	if entry.step then
		world:step(entry.step[1], entry.step[2])
	else
		world:apply(entry.player, entry.intent)
	end
end
```

## Players

`world:join({ id, name, team?, color?, admin?, mobile?, locale?, client?, deltas?, names?, owner? })` returns `true`, or `false` and why. `id` is the host's
own name for the player, a user id say, and every other method takes it. `color` is `"rrggbb"`. The mode picks the team
unless `team` does. A player on `"derelict"`, or whom no team can take, has no part in the game but still counts as a player. To let somebody look on who doesn't count, see [Watching](#watching).
`client`, `deltas` and `names` are for a player with a client ([Clients](#clients-what-the-server-sends-as-bytes)), and `owner` is for [The campaign](#the-campaign). The reasons are upstream's `KickReason`s
(`"nameInUse"`, `"idInUse"`, `"recentKick"`) or a text. How many may play is the host's to say. So is who is an
admin, each time: whoever joins without `admin` is none, even if they were one on their last visit.

`world:players()` lists `{ id, name, team, admin, unit?, x, y }` in the order they joined. `unit` is the id of the unit they
are, `nil` while they have none.

A `"pvp"` world waits, `paused`, until two teams have players, as upstream's server does. The rule `pvpAutoPause = false`
turns that off.

## Watching

Somebody can watch a world without taking part in it. `world:join({ id, name, watches = {...}, color?, mobile?, locale?, client?, deltas? })`
lets them in, and `watches` says what they may see:

| Field | |
|---|---|
| `player?` | The id of whom they follow, for as long as that player is there: also after they lose, and in the next round. If they aren't there yet, they are followed once they are. |
| `everything?` | They may see everything, and follow nobody. They do so at once if no `player` is given. |
| `canStep?` | They may step to other players themselves (the intent `watch`). |
| `canPlay?` | Their client offers them to play. It is told so and no more: whoever wants to play leaves, and joins as a player. |

With none of these, `watches = {}`, they follow whoever plays.

- **They aren't in the game.** No unit, no core, no team, and no part in anything that counts players: waves, votes, the pause of a
  `"pvp"` world, a mode's teams, places and end. `players()` hasn't got them. A world that is watched has the same `hash()` as one
  that isn't. They are no admin and no campaign's owner.
- **What they ask is refused**, whatever it is, with `"one who watches has no part in the game"`. Taken are `connectConfirm`,
  `packetsReceived`, of a `clientSnapshot` where they look (`viewX` to `viewHeight`), `requestBlockSnapshot`, `showBuildings`, and:
  `{ type = "watch" }` with one of `step` (1 or -1: the next player or the one before, with everything before the first for who
  may see it), `player` (by the id their entity has in the game) and `everything = true`.
- **They are sent what the team of the player they follow is sent, and no more**: its fog, its plans, its chat and its pings. In a
  world with fog, upstream's server sends each client every building and which ground each team has discovered, and hides units; so
  does this one, to players and to who watches. Who sees everything has the world as if it had no fog. While there is fog, another
  team's view is another world to send: it comes 3 seconds after the last one at the earliest, and until then they have what they had.
- **Whom they may step to**: with fog the players of the team they watch, without it anyone, and anyone if they may see everything.
- **Once the one they follow is gone**, who may step goes on to the next of the same team, and who may see everything does. For
  the others, and when nobody is left, it is yours to say: the event `watches` tells you, and `world:watch` or `world:leave` answers.

`world:watch(id, watches)` says anew what one of them may see. It returns `true`, or `false` and why. A player who is to watch
leaves and joins again, and so does one who watches and is to play.

`world:watchers()` lists `{ id, name, watches?, team?, everything, canStep, canPlay, x, y }` in the order they joined: `watches` is the id
of whom they follow now, and `team` whose view they have, `nil` if they see everything.
`x` and `y` are where they look.

The events `joined` and `left` have `watcher = true` for them, and in `watches` whom they follow. `joined`'s `team` is
`"derelict"`. No player is told that they came or went.

A client is told who watches: `src/net/WatchNews` reads it, from text packets of upstream's `clientPacketReliable` with the type
`rodustry-watch`. Everyone who is in gets the list, a second after the last at the earliest: the names, and whom each
follows, as the id that player's entity has. Who watches is also told whom they follow and what they may do. Their own
`Vars.player` has the team they watch and no unit.

`src/view/Watching` makes a view of it, over upstream's own interface. `Watching.listen(Vars.netClient)` once for each NetClient.
What its player asks goes through `Vars.net:send` as `{ call = Watching.CALL, intent = intent }`, for a host to pass on.
`roblox/client` has it, and this is what a player sees:

- The camera follows the unit of whom they watch, and stays at that player's core while they are dead. A drag, or the keys that
  move a unit, fly it freely. A press on the world, or on the name in the line, goes back.
- A line at the bottom has the name, the buttons for the player before and the one after (with `canStep`), and one to play (with
  `canPlay`) or else to leave. There is nothing to build with, and what they press in the world does nothing.
- In the list of players everybody finds who watches, and whom. With `canStep`, a press on a player there goes to them.
- A gamepad does all of it: a stick flies, L1 and R1 or left and right of the pad go to another player, up and down of the pad zoom,
  B goes back and Y is the line's last button.

## Intents

`world:apply(id, intent)` does what a player asks, between two steps, and returns `true`, or `false` and why. Nothing in an
intent is trusted: each field is checked before the game sees it, and then the game's own rules apply (range, team, rate
limits). An intent never raises an error, whatever is in it. `true` means the server took it. Units in a list that the player
may not command are passed over.

An intent is a table with a `type` and that type's fields. They are the calls that upstream's client sends its server, with
the same names. A tile is `{ x, y }`, a building any tile it is on, a unit its id (the unit
of a turret or another block that a player can control: a tile of the block), and content its name. Positions such as
`target`, `posTarget` and `pointerX` are in world units, 8 to a tile. A field with `?` may be left out.

| `type` | Fields |
|---|---|
| `clientSnapshot` | What the player does now, all of it: what is left out ends. `x?`, `y?`, `xVelocity?`, `yVelocity?`, `rotation?`, `baseRotation?` (where they are now if left out), `pointerX?`, `pointerY?`, `shooting?`, `boosting?`, `chatting?`, `mining?` (a tile), `plans?`, `building?` (true if there are plans), `selectedBlock?`, `selectedRotation?`, `viewX?`, `viewY?`, `viewWidth?`, `viewHeight?` |
| `clientPlanSnapshot` | `groupId`, `plans?`: the blocks the player means to build, for their team to see. `plans` is as in `clientSnapshot`, but none is `breaking`, a `config` is a number, a boolean or content, and one intent has 75 at most. More come in more intents with the same `groupId`, one after the other. A larger `groupId` replaces what was shown before. |
| `tileConfig` | `build`, `value?` |
| `rotateBlock` | `build`, `direction` (true is counterclockwise) |
| `tileTap` | `tile` |
| `requestItem` | `build`, `item`, `amount` |
| `transferInventory` | `build` |
| `dropItem` | `angle` |
| `commandUnits` | `unitIds`, one of `buildTarget`, `unitTarget` and `posTarget`, `queueCommand?` |
| `setUnitCommand` | `unitIds`, `command` |
| `setUnitStance` | `unitIds`, `stance`, `enable?` (true) |
| `commandBuilding` | `buildings` (tiles), `target` |
| `unitControl`, `buildingControlSelect` | `unit`, or `build`: becomes it |
| `unitClear` | Back to the core's unit. |
| `requestUnitPayload`, `requestBuildPayload` | `target`, or `build`: picks it up |
| `requestDropPayload` | `x`, `y` |
| `deletePlans` | `positions` (tiles) |
| `connectConfirm` | The player's client has loaded the world (`client = true`). |
| `packetsReceived` | `ranges`: what a client with `deltas` got, as `packetReader():received()` makes it. Taken while they load, too. |
| `watch` | One of `step`, `player` and `everything`: only from who watches ([Watching](#watching)) |
| `requestBlockSnapshot` | `pos` (a tile): sends the client this building's state |
| `showBuildings` | `places`: up to 256 tiles, each as `y * 32768 + x`. Sends the client what the belts, pipes and bridges there hold, what a drill on a pipe or at a belt has, and what a force projector's shield has taken, as one `blockSnapshot`. Only for who has a client, which asks as they come to its view. |
| `menuChoose` | `menuId`, `option` |
| `menuBuilderChoose` | `menuId`, `results`: what they chose in a menu that the server built (`MenuBuilder`). `results` is `{ token?, result?, values? }`: the menu's `token` as two halves, `{ hi, lo }`, the button's `result` (left out: they closed it), and `values`, a list of `{ id, value }` with a text, a number, true or false |
| `adminRequest` | `other` (a player, by the id their entity has in the game), `action` (`"kick"`, `"ban"`, `"trace"`, `"wave"` or `"switchTeam"`), `params` (the team, for `"switchTeam"`). Only from a player who joined with `admin = true`. Kicks and bans last as long as the world. |
| `textInputResult` | `textInputId`, `text?` (left out: they closed it) |
| `pingLocation` | `x`, `y`, `text?` |
| `breakVote` | `tile`: calls a vote to let anyone take this building down (`"towerDefense"`) |
| `castBreakVote` | `yes` (true or false) |
| `sendChatMessage` | `message`. One that starts with `/` is a command (`/help`). |

- A plan is `{ x, y, block, rotation?, config? }` or `{ x, y, breaking = true }`, up to 20 of them. Send them again with each
  `clientSnapshot` until they are done.
- A `value` or `config` is a text, a whole number, a boolean, nothing, or one of `{ item = "sand" }`, `{ liquid }`, `{ block }`,
  `{ unit }` (a type), `{ command }`, `{ point = { x, y } }`, `{ points = { { x, y }, ... } }`, `{ ints = { 1, ... } }` and
  `{ bytes = buffer }`.
- Send a `clientSnapshot` a few times a second. How far a player may go in one depends on the time since the last, as
  upstream checks it.

## Clients: what the server sends, as bytes

A player's machine runs the port itself, as upstream's client does: `NetClient`, `Control`, `Renderer` and `UI`, in a
world that it was sent. What goes over the wire is what upstream's server sends that player: the world when they join, then
`NetServer.sync`'s snapshots and every call, each a packet in a buffer. With fog on, a snapshot leaves out the units
the player's team can't see, as upstream's does. No second format describes the game: a client that needs something finds it
where upstream's has it (`Groups.unit`, `Vars.world`, `Vars.state`).

On the server:

- `world:join({ ..., client = true })`: this player has such a client. The world's bytes are the first thing sent. The
  player is in the game (`joined`, `players()`) once their client has loaded it and the intent `connectConfirm` says so,
  and no other intent is taken before that. Without `client`, the player is in at once and nothing is kept for them:
  bots, tests, and hosts that draw from `status()` and `players()`.
- `world:packets(id)`: what the server has sent this player since the last call, in order, as a list of `{ data, reliable }`.
  `data` is a buffer, one packet. Send the reliable ones in order over a `RemoteEvent`. The others may be lost or come
  late, and go over an `UnreliableRemoteEvent` if they fit. Call it for every player with a client after `step`, also
  after they were kicked, whose reason is among the last. What isn't taken piles up.
- `world:packets(id, enough)`: a player who comes with `deltas` is sent the world as it is at that moment, and packing it takes longer than writing it:
  0.1 s in a round of 90 hexes, 0.6 s in the largest sector, on a server without native code. `packets(id)` packs all of it. With
  `enough`, a function without arguments that says `true` once this update has had its time, the packing goes on from there at the next call,
  and until it is done the list ends before the world. Nothing overtakes it, and the client gets the same bytes. `enough` is asked every
  half millisecond or so, and only while there is something to pack. Several who came are packed one after another, in the order they came:
  call it for all of them, each with an `enough` that looks at the same clock. For who has left, `packets(id, enough)` lets go of a world that isn't packed yet.
- `world:join({ ..., client = true, deltas = true })`: snapshots, nearly all of the traffic, are only what has changed
  since what this client says it has: those of the entities, the buildings and the state. The buildings that upstream's server
  sends in one tick every six seconds come bit by bit over those six. A unit far from the view that the client's
  `clientSnapshot` names (`viewX`, `viewY`, `viewWidth`, `viewHeight`) comes once a second; without a view, all come each time. With `fog` and `staticFog`, units that see come each time wherever they are, since each client works out by itself what its team's have uncovered. In a full place of 30 players that is 13 KB a second to each instead of 32. The client
  has to read with `packetReader()` and send what its `received()` returns. Until it does, it is sent everything whole. The world comes
  packed (`src/net/WorldPack.luau`), in some half of the bytes.
- `world:join({ ..., deltas = true, names = names })`: `names` is what the client's `packetReader().names` is. If that says that the client
  has the content that the server has, by the same names, the world comes without those, which are 4 KB. Anything else is no harm.
- What a player's client asks for comes as [intents](#intents): `roblox/client/host/Outbox` makes them of the client's calls.

On the client:

- `Rodustry.readPacket(data)`: the packet a buffer is, or `nil` if it is none. Give it to `Vars.net:handleClientReceived`
  between two frames, in the order they came, as `roblox/client/host/HostNet`'s `receive` does. In this repository,
  `src/net/PacketCodec`'s `read(data, true)` is the same. Its arguments are read as it is handled, so bytes that are
  wrong raise their error there. Upstream then shows it and closes the connection.
- `Rodustry.packetReader()`: for a player who joined with `deltas`, a new one each time their client connects. It goes on from one
  world of this server to the next, and from one sector of a campaign to another. Its `read(data)` takes every
  packet, as `readPacket` does, and returns `nil` too for a snapshot that came so late that newer ones have replaced it. With `read(data, true)`, a
  snapshot that is read after a newer one has only the units that the newer hasn't, so a client that has several waiting can read the
  newest first. Its `received()` is the intent `packetsReceived`, for what came since the last call, or `nil`. Send it once for each batch of
  packets, some five times a second, over the `RemoteEvent`. Snapshots that are lost, late or doubled do no harm: nothing is
  sent against one that the client hasn't confirmed. One whose confirmation is lost is written whole after 30 snapshots at most.
- The client's own `connectConfirm`, which `NetClient` calls once the world is loaded, has to reach the server.

What to count on:

- A buffer is opaque. Its first byte is upstream's packet id and the rest is upstream's bytes, but for a delta, whose first
  byte is 253, 254 or 255 (`src/net/EntityDeltas.luau`), and for a packed world, whose first byte is 252.
- A snapshot packet holds 800 bytes (upstream's `maxSnapshotSize`) and what goes over with its last entity. Send one that
  the unreliable event can't carry over the reliable one. The world is one buffer, as large as a save: split it if the
  transport has a limit.
- A player is sent snapshots every `Administration.Config.snapshotInterval` milliseconds, 200 unless set. Have the client know it, in
  `EntityIO.leastSpacing`: two snapshots that arrive at once would have a fast unit jump otherwise. Rodustry's own host does.
- A crowd of 300 units is a dozen packets in one frame, and some 9 ms of a client's time if it reads them all there. `src/net/Intake` spreads
  them over the frames until half of the time to the next snapshot has passed, the player's own unit first. `HostNet` does it, and
  `HostNet.SHARE` is that half.

## Appearance

A host can give any unit, building or player a skin and a name style, and a player a title. The first two are ids that mean something only
to the renderer. A title is a short word that is shown behind the player's name ([Titles](#titles) says what it can be).
The game carries them to the players' clients and never reads them: they change no rule, and aren't in `hash()` or `save()`.

`world:setAppearance(target, { skin?, nameStyle?, title?, units?, turrets? })` returns `true`, or `false` and why if the target isn't there.
`world:appearance(target)` is what it was given, or `nil`.

- A `target` is one of `{ unit = id }`, `{ building = { x, y } }` (any tile it is on), `{ player = id }` (the host's id) and
  `{ team = name }`.
- `units` and `turrets` are for a player or a team, and a team has nothing else. They are the skins of what the player makes: the units that come out of
  factories they built, and the turrets they built. A team's are for all of its own that no player here is known to have made, but for
  what a core gives its players. A unit or a turret has the skin that the host gave it itself, if there is one, and else that of its maker. It
  keeps it when the player leaves.
- An id is 1 to 64 letters, digits, `_`, `-`, `.`, `:` and `/`. What is left out is taken away, so `{}` takes all of it.
- It goes with what it is of: when a unit dies, a building is gone or replaced by another block, or a player leaves. A player
  keeps theirs from round to round. For a unit that spawns or a building that is built later, set it then.
- A client is told all of it once it has loaded the world, and after that each change, also of what its fog hides: of a unit
  that is its id, of a building its tile. Set nothing that a player mustn't know of.

On the client, `src/view/Appearances` hears it, as text packets of upstream's `clientPacketReliable` with the type
`rodustry-appearance`. `Appearances.listen(Vars.netClient)` once, and its `update()` before each frame's
`Vars.renderer:update()`. Then the draw list (`src/view/DrawList`) says of each sprite whose it is: `list:look(i)` is
`{ skin?, nameStyle? }` or `nil`. A renderer makes of the ids what it likes.

- A unit without a skin has its player's, and a player without a name style their unit's.
- Only what a unit or a building draws itself is marked, not its cracks, its shadow on the ground or its team's border. Of a
  player, it is the letters of the name over their unit, not what they say. No renderer of the port's draws a name for a
  building: its name style is there for one that does.

What `roblox/client` makes of them:

- A skin is one of those that the server's option `skins` has ([Skins](#skins)), which the client paints itself (`src/view/Paints`): then the draw list has
  the painted sprites, and `look` says nothing of them. Of any other id, a skin is a set of images that stand in for sprites. The image of the sprite `dagger` in the skin `gold` is the asset
  `dagger@gold`, as large as the sprite's own, in any table given to `stage.assets:add`. A sprite that the skin has no image
  for shows as it is, and so does an id that nobody knows.
- A name style is one of those that the server's option `nameStyles` has ([Name styles](#name-styles)). A client of your own can also give an id
  one color itself: `stage.assets:addNames({ royal = Color3.fromRGB(255, 128, 0) })`.

## Maps and saves

Mindustry's maps and saves are one format, `.msav`, and the API takes and gives a file as a buffer of its bytes.

```lua
local info, why = Rodustry.readMap(data)
local world = Rodustry.createWorld({ map = data, mode = "attack", seed = 42 })
local saved = world:save()
world:close()
world = Rodustry.loadWorld(saved, { seed = 43 })
```

- `readMap` gives `name?`, `author?`, `description?`, `width`, `height`, `wave`, `version` (the format's) and `build` (the
  game's that wrote it, -1 if unsaid). It reads only the file's head, so a file it can read may still be one that no world
  can be made of. The texts are whoever's who made the map: filter them before anyone sees them. It works with a world
  open or without.
- `createWorld` starts a map as upstream's server hosts it: the map's own rules and waves, then the mode's, then `rules`.
  What the map's filters make (ores, scrap) depends on the seed.
- `save` changes nothing in the game. What a file holds is what upstream's does: tiles, buildings, units, rules, the wave,
  fires, puddles, weather. It holds no players, bullets or random state. So a world that is loaded goes on from the same
  place, but isn't the same to the bit as one that was never saved. The same save and seed always go on alike.
- Players aren't in a world that was loaded until they join again.
- A save of a world in `"hexPvp"` or `"towerDefense"` holds the map as it stands, not the rounds: it loads as a world without
  them, where `startRound` is an error.
- A map's file can bring content of its own, and `packs` adds to it: the map's comes first. A save holds the content of its
  world's packs, so `loadWorld` takes none. `packs()` doesn't list it then, and the packs' sprites aren't in the file: a server
  can give them in its option `packs` ([Packs of a place](#packs-of-a-place)).
- A file that can't be read, is larger than 800 a side, or has no core (a map) is an error that says so and leaves nothing
  behind. The size is checked as the tiles are read, whatever the file's head says. A map that no server could play is
  refused too, though the editor can save it or someone write it by hand: one whose waves bring more than 3000 units
  within a minute, or whose generation filters go around more often than the editor lets them. Nothing else bounds how
  many buildings and units a file has, so give players' own files a limit of their own.
- A map can have world processors, which are programs of whoever made it: they may do all that the game's rules may, and one
  that starts waves in a loop stops the server. For a map whose maker you don't trust, give the rule
  `disableWorldProcessors = true`: they stand in the world then, and do nothing.
- Some of Mindustry's maps have a team that builds its own bases (`buildAi`), out of the game's `basepartnames` and
  `baseparts/`. Give those to `useFiles`; without them such a map is refused, unless a rule turns that off.
- A map's file takes longer to start than a made one of its size, about a second for 200 by 200.

## Schematics

`Rodustry.readSchematic(text)` takes the text that Mindustry's players copy and paste, and gives `{ name?, description?, labels,
tags, width, height, blocks }`. `blocks` is a list of `{ block, x, y, rotation, config? }`: `x` and `y` are a block's origin tile
from the bottom left, and `config` is an intent's. `tags` is anything else it says of itself, texts by name.
`Rodustry.writeSchematic(schematic)` takes the same and gives a text that Mindustry reads. Neither needs a world. With one open,
the content of its packs counts too.

- Both give `nil` and a sentence if it can't be: a text may come from anyone. A schematic is up to 128 by 128, as upstream's,
  and a text up to 1,000,000 letters.
- A block that isn't in the game is left out, as in upstream.
- `name`, `description`, `labels` and `tags` are a player's texts. So may a `config` be (a message block's). Filter them before
  anyone else sees them.

`world:schematicPlans(schematic, x, y, rotation?)` gives the plans for one with its middle at a tile, turned by `rotation`
quarters counterclockwise. They are a `clientSnapshot`'s, in the order that upstream's client builds them, without what nobody can
build. Send them 20 at a time. Whether each may be built there is the game's to say, as for any plan.

## Packs

A content pack is a world's own content, and its changes to the game's, as one JSON text. It is no Luau table, because the
order of what is in it counts and a table has none. The packs of a world are there before its rules and its map, which can
name what is in them, and gone once it is closed. They are part of the world: every client is sent them with it.

```json
{
	"name": "tin",
	"planets": ["serpulo"],
	"content": [
		{ "type": "item", "name": "tin", "data": { "color": "aabbcc", "hardness": 2 } },
		{ "type": "block", "name": "tin-wall", "data": {
			"type": "Wall", "health": 700, "size": 2, "category": "defense", "requirements": ["tin/6"] } }
	],
	"patches": [{ "block.duo.health": 321, "block.duo.requirements.+": "dp-tin/3" }],
	"sprites": { "tin": { "image": "rbxassetid://1", "width": 32, "height": 32 } }
}
```

- `name`: its own, for messages.
- `planets`: a world whose option `planets` allows none of these leaves the pack out, and no client hears of it. Every
  world has it if this is left out.
- `content`: new content. `type` is `item`, `block`, `liquid`, `status`, `unit` or `weather`, and `data` is what the file of a
  Mindustry JSON mod holds. In the game its name has upstream's prefix for what a map brings: `tin` is `dp-tin`. That is what
  the rules, the map, intents, patches and other packs call it. The `data` of the same pack may say `tin`.
- `patches`: changes to content there is, each an upstream data patch, done in order. One with `requiredPlanets` is only done
  on those.
- `sprites`: images for the content, by the names of upstream's sprites without the prefix. The game doesn't look at them. They
  aren't sent with the world either, but come back from `world:packs()` for the host to send to whom it likes.

`world:packs()` lists the packs that are in the world, in the order given: `{ name, planets?, content, sprites, warnings }`.
`content` is a list of `{ type, name }` and `sprites` is by name, `{ image, width, height }`, both with the names of the game
(`dp-tin`). `warnings` are texts of what upstream goes on after, such as a field or a sound that isn't there, and of a sprite whose name
nothing in the packs has. `Server.start` ([Places](#places)) takes no world whose packs have any.

`Rodustry.readPack(text)` gives the same but for the warnings, with `patches` (how many) and `bytes`, and needs no world. It
reads the pack's form, not what its `data` and patches say. Only a world finds that out.

What is wrong with a pack is an error of `createWorld` that says which pack and which part, and there is no world:

- a text that is no JSON, a field that a pack doesn't have, one that is missing or no such type;
- two packs of one name, or two pieces of content of one type and name;
- an unknown planet;
- content that can't be made, or that fails as it is. All of it is told, a line each. A patch that can't be read as one is
  among these; a change in it that can't be made is a warning.

| Limit | |
|---|---|
| Packs in a world | 16 |
| Their texts together | 1,000,000 bytes |
| `content` and `patches` of a pack | 1000 each |
| A name | 50 letters, digits, `-` and `_` |
| A sprite's sides, its `image` | 1 to 2000, 200 bytes |
| Content of one type, the game's included | 32,767 |

A pack isn't code, but it can still make a world slow or a game unfair. Take packs only from people you trust with that. Its
texts (`localizedName`, `description`) go to every client as they are, so what a player wrote has to be filtered before.

This repository's server sends the players of its world those sprites, and its client has them in its atlas
(`src/view/PackSprites`) for as long as the player is in that world.

## Rounds: Hex PvP and Tower Defense

```lua
local world = Rodustry.createWorld({ mode = "hexPvp", config = { rings = 2 }, seed = 7 })
world:close() -- one at a time
world = Rodustry.createWorld({ mode = "towerDefense" })
```

These two modes make their maps themselves and play round after round in one world. Their rules are in
[lanes/game.md](lanes/game.md). They take `seed`, `packs` and `rules` (set after the mode's, in every round), and no `map` or
`planets`, for `config` has a `planet`. Packs are there before the mode's rules, so `config` can name what is in them:

- `config`: changes to the mode's numbers, by the names in `src/core/modes/HexConfig.luau` and `TowerConfig.luau`.
- `maps`, for `"towerDefense"`: the maps it plays in turn, as `TowerMaps.luau` writes them.
- `round`: what the first round is, as `startRound` takes it.

The first round is on when `createWorld` returns. When one is over the world can still be stepped, and nothing else begins
until the host calls `world:startRound(which?)`. `which` is the round's seed in `"hexPvp"` (drawn from the world's if nil) and
a map's name in `"towerDefense"` (the next one if nil). Everyone who is there plays in it. A round that is still on ends
without a result. A player with a client is sent the new world, isn't in `players()` meanwhile, and is back when their
client says `connectConfirm` again. `tick` starts over with each round.

- The mode gives out the teams, so `join` takes no `team`. In `"hexPvp"` a player for whom no hex is free watches.
- `status().round` is `{ mode, number, running, elapsed }`, with `left` (ticks) in `"hexPvp"`, and `map` and `cleared` (waves)
  in `"towerDefense"`.
- `world:hexes()` lists every hex as `{ x, y, team }`: its middle tile and who holds it. Hex 0 of an event is the first.

Their events, besides those of any world (but `teamOut` and `roundOver`, which don't come):

- `roundStart`: `round` (its number), `mode`, and its `seed` or `map`.
- `hexCaptured`: `hex` went `from` one team `to` another. A player's first hex counts. The hexes that nobody has are the team
  `"blue"`'s.
- `playerOut`: `player` lost their last hex, or left. `team`, and `hexes`, how many they held on leaving.
- `hexRoundOver`: `round`, `reason` (`"timer"`, `"lastPlayer"`, or `"empty"`), `elapsed`, and `placements`, best first:
  `{ player, name, team, place, hexes, fell? }`. Those who did as well share a `place`. `fell` is when they were out.
- `coreReached`: an enemy got through. `unit` (its id), `unitType` and the `damage` to the core.
- `towerRoundOver`: the core fell. `round`, `map`, `elapsed`, `waves` (how many were cleared) and `players`.
- `breakVote`, `breakVoteOver`: a vote for the building at `x`, `y`, called by `player`: `needed` votes pass it, and it `passed`
  or not.

In `"towerDefense"` a player begins only so many builds in a while (`placeRate`, `breakRate`). Plans over that are passed over
for now, so send them again, as clients do. Only the player who began a block takes it down, unless a vote opens it to all: the
intents `breakVote` and `castBreakVote`. So no unit is told to pick up blocks (the command `loadBlocks`), processors control none
(`logicUnitControl`), and what explodes does no damage (`reactorExplosions`, `damageExplosions`). `rules` can turn those
three rules on again. How often a player may call a vote is the host's to say.

### The show

```lua
local world = Rodustry.createWorld({ mode = "show", seed = 7 })
for _, view in world:views() do
	print(view.name, view.x, view.y, view.width, view.height)
end
```

A world to look at, with nobody in it: four battles side by side that go on for as long as it is stepped. It is what there is behind a
menu ([A world behind a menu](#a-world-behind-a-menu)). It makes its map itself and takes `seed`, `packs`, `rules` and `config` (the numbers in
`src/core/modes/ShowConfig.luau`).

- `world:views()` lists where each battle is to be seen: `{ name, x, y, width, height }`, the middle in tiles and how many of them there are from side to side and
  from top to bottom. The names are `"campaign"`, a base that takes another with its units, `"survival"`, one that holds out against waves, `"hex"`, several
  around a middle, and `"towers"`, a path between turrets. Other worlds have none.
- The guns are fed by belts and by power, as a player's would be. Only the cores are filled up for ever, and what is destroyed is built again after a while.
- `world:look(places)` says where somebody looks, as a list of views or of other `{ x, y, width, height }` in tiles. A battle is seen if a place comes within 4 tiles
  (`seenFrom`) of its open ground: the rock between them is none's. An empty list is nobody. From then on the battles that nobody sees rest,
  each once it has gone on for `ready` ticks (1200, in `config`), one of them after another. One that is looked at goes on from where it stood. `world:look(nil)` has all go on, as they do if it
  is never called. `status().units` doesn't count those who rest. A server with the option `backdrop` does this by itself. In other worlds it changes nothing.
- `status().round` is there too, with the `mode` `"show"`. The round never ends.

## The campaign

A world can be one player's campaign: it plays one of its sectors, others play along, and its owner researches and goes from
sector to sector. It is what upstream has when a player opens their campaign to others, with the server in their machine's
place. It needs the game's own files, the presets' maps (`maps/`) and the enemies' base parts (`basepartnames` and
`baseparts/`), through `useFiles`.

```lua
local world = Rodustry.createWorld({
	campaign = {
		state = kept, -- what saveCampaign() gave; a new campaign if nil
		sector = nil, -- where to begin: where it was last if nil
	},
	planets = { "serpulo" },
	seed = 42,
})
world:join({ id = "1", name = "Ann", owner = true, client = true })
world:join({ id = "2", name = "Ben", client = true })

-- What Ann's client sends once it has loaded the world. Nothing else is taken from there before ("Clients").
world:apply("1", { type = "connectConfirm" })
-- Each is true, or false and why: here that no base has the items yet, and that the sector can't be reached yet.
print(world:apply("1", { type = "research", content = "conveyor" }))
print(world:apply("1", { type = "playSector", sector = "frozenForest" }))
kept = world:saveCampaign()
```

- `planets` are the campaign's: `"serpulo"` and `"erekir"`, both if nil. A new campaign begins on the first one's first
  sector. Sectors of another planet can't be played, its content isn't unlocked, and no client is told that it is. What a
  `state` holds of one is kept, and is in `saveCampaign()` again.
- `map`, `mode`, `rules`, `packs` and the options of rounds aren't for a campaign: a sector brings its rules.
- `state` is read as a stranger's: one that can't be read is an error that says so and leaves nothing behind.
- **A sector** is a preset's name (`"groundZero"`) or `{ planet, id }`, upstream's number of it.
- **The owner** is whoever joins with `owner = true`. Their intents are refused to everyone else. Without them the sector goes
  on. More than one player can be.

| The owner's `type` | Fields |
|---|---|
| `research` | `content`: pays for it what the bases have, and unlocks it once that is all. Refused where upstream's research screen has no button for it, and if no base has anything it still needs. |
| `playSector` | `sector`, `loadout?`, `items?`: goes to a base, or launches to a sector without one, if upstream's planet map lets one. The nearest base that can pays for the core and the items. `loadout` is the core to bring, a core's name or a schematic with one ([Schematics](#schematics)), at most the best core of that base. `items` are amounts by item, as much as fits of each if nil. Neither is for a sector that has a base or that says itself what comes along. |
| `launchPadDestination` | `build` (a launch pad), `sector`: where all the launch pads of the sector that is played send to, a base on its planet. A launch sets it to the sector that it came from. |
| `redirectExports` | `build` (a landing pad with an item set): has every other sector that sends this item send to this one |
| `accelerate` | `build` (an interplanetary accelerator that is ready), `sector`: launches its core with the items in it, and goes there at once |
| `abandonSector` | `sector`: gives its base up. In the one that is played, the cores fall, and it is lost: `playSector` starts it again. |
| `renameSector` | `sector` (one that was played), `name`, up to 32 letters. Filter it before others see it. |
| `sectorIcon` | `sector` (one that was played), `icon?`: what upstream's planet map shows it by, one of upstream's icons (`"star"`) or some content that is unlocked (`{ block = "duo" }`); none if nil. |
| `lookAtMap` | None. The client of the owner is told what the sector that is played makes, sends and takes in now, and how long it was played: without it they have that as of its last save. Rodustry's own client asks it as they open the planets' map. The sectors that the map points out as new then are new no longer, on their next visit either. |
| `skipWave` | None. The next wave comes at once. Refused where upstream has no button for it: while there are enemies, or if the sector has no waves that a player can call. |
| `campaignRules` | `planet?` (the one that is played), and what changes of `difficulty` (`"easy"`, `"normal"`, `"hard"`, `"eradication"`), `fog`, `hideSpawns`, `sectorInvasion`, `randomWaveAI`, `rtsAI`, `clearSectorOnLose` and `pauseDisabled`. A planet has only those that upstream's dialog shows for it. They hold at once. |

An owner with a client is sent, beside upstream's packets, what the campaign holds, once they are in and then as it
changes: `clientBinaryPacketReliable` of the type `"rodustry-campaign"` (`src/net/CampaignNews.luau`). With
`src/view/OwnerCampaign.luau`, which the demo place's client has, upstream's tech tree, planet map, rules and launch pads
show it, and send these intents. Nobody else is sent any. An owner's client is also told when enemies come to one of their
sectors, and why one of these intents was refused, as upstream's `infoToast`: the screens it comes from have closed by then.
Their loadout screen offers only items and cores that a launch can bring.

`playSector` changes the sector at once, as `startRound` does the round: whoever has a client is sent the new one and is back
with `connectConfirm`. The sector that is left is saved, and goes on as upstream's do that nobody plays: it produces, exports
and is invaded. Loading takes seconds on a large map. `tick` goes on from sector to sector.

`world:campaign()` is `nil` in any other world. Here it is:

- `planets`, and `sector`, the one that is played: `planet`, `id`, `name`, `preset?`, `hasBase`, `captured`, `everCaptured`, `attacked`, `wave`,
  `winWave?`, `items`, what its core has, `destination?`, where its launch pads send to (`planet`, `id`, `name`), and
  `exports`, what they send each second.
  `captured` is how it stands now: an invasion ends it until it is beaten. `everCaptured` stays true then, and in a saved campaign, until the sector
  is given up.
- `lost`: the core fell. The world stays as it is, with everyone in it, until the owner goes elsewhere or lands there again. Four seconds
  later it stands still, as upstream's does, and its objectives and markers go at once. `playSector`
  with the sector that is played starts it again: from its beginning, by a launch from a base that reaches it, and else with a core alone,
  as a new campaign's first sector has it. Rodustry's own client offers the owner that as Start Again, and the planets' map if there is
  another sector to go to. No way out of its dialogs leads back into the lost world, and guests see it too and wait for the owner.
- `sectors`: the same of each sector that was played.
- `researched`: the content that is unlocked and has a place in the tech tree. `paid`: the amounts by item of what isn't yet.
- `seconds`, the universe's age, and `turn`: every two minutes the other sectors produce.
- `rules`: each planet's campaign rules, by its name.

Its events, beside those of any world (but `teamOut` and `roundOver`, which a campaign doesn't have):

- `sectorStarted`: `planet`, `id`, `name` and `launched`, or not if there was a base.
- `sectorCaptured`: the same, and `first`, whether it is for the first time.
- `sectorLost`: the same, and the `wave`.
- `sectorInvaded`: enemies come to a sector. If it isn't played, nothing more happens there until its owner goes there: it
  makes and sends nothing. The owner's own client shows upstream's warning.
- `saveBroken`: the save of the sector that the owner went to couldn't be read, so they landed there anew, as upstream does.
- `unlocked`: `content`, for whatever reason. `researched`: `content`, which was paid for. It comes with an `unlocked`.

A script that unlocks content by itself, for a test or a gift, calls `content:unlock()` on the server. `content:quietUnlock()` and
`content.unlocked = true` tell no client: its player's plans for it then vanish from their queue, though the server would build them.

`saveCampaign()` holds what is researched and paid for, every sector's save and state, the planets' rules and statistics, and
the universe's time. It is a zip like the one that Mindustry's "export data" makes, with the campaign alone in it, and an
export of Mindustry's is a `state` too: only its campaign is read. Nothing else saves a campaign, so keep it from time to
time, and after `sectorCaptured`, `sectorLost`, `sectorStarted` and `researched`. A world made of it begins on the sector
that was played last, unless `sector` says otherwise. As with `save()`, a world made of it goes on from the same place but
isn't the same to the bit.

**What it weighs.** Hardly more than its sectors' maps, however much is built there: with 1,500 buildings in each, 10 of Serpulo's sectors
are 0.43 MB as the Base64 text that a data store takes, and 26 are 1.6 MB, of the 4 MB that one key holds.
`saveCampaign()` takes a moment in which nothing else runs: 0.1 to 0.2 seconds with 10 sectors, and half a second or more with 26 on the
largest maps. So save every few minutes, not every few seconds. This was measured with Lune (`lune run tools/weight`): a busy Roblox server takes
longer.

**Saving beside the game.** Most of that time goes into making the save small, which needs nothing of the game. `captureCampaign()` only writes the
world down, and returns a function that does the rest and gives the buffer, the same to the byte as `saveCampaign()` gave in that tick. Call it once,
whenever you like: the world may have gone on by then, or be closed. It runs through unless you let it wait, by what you give
`setRest`: in a coroutine that yields there, it takes some ms after each update. A server with a `store` does this by itself for all but
its last save.

Writing the world down takes 0.3 seconds for a base of 15,000 buildings, which every player sees as a jerk. `captureCampaign(true)` is for a
coroutine of that kind, too: it writes most of it ahead, calls what `setRest` was given on the way, and you may step the world whenever that yields.
It returns some ticks later, and what its function gives is the campaign as it is in that tick, all of it: the same to the byte as `saveCampaign()` gives
then. Don't close the world meanwhile, or drop the coroutine then. Its last step can't be cut, because the game must stand still for it. Walls, nodes and whatever else
only stands there are taken over from before in it, but what moves is written in it: belts, crafters, turrets. So it is short for a base that is mostly
walls, and longer the more there is at work. Before it `setRest`'s function is called with `true`, so that you can yield at once and give it a tick of its own.
