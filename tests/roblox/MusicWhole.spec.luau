--!strict
-- Rodustry: original file (GPL-3.0).
-- A player's whole way through a place with music all the time, on a connection on which each track takes three seconds to come: how many seconds
-- of it are silent.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local Events = require("../../src/core/arc/Events") :: any
local EventType = require("../../src/core/game/EventType") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local GameState = require("../../src/core/core/GameState") :: any
local keep = require("../keep")
local Musics = require("../../src/core/gen/Musics") :: any
local SpawnGroup = require("../../src/core/game/SpawnGroup") :: any
local StatusEffects = require("../../src/core/content/StatusEffects") :: any
local tracks = require("./tracks")
local Vars = require("../../src/core/Vars") :: any

local finish, land, pass, track = tracks.finish, tracks.land, tracks.pass, tracks.track

-- What a file takes to come, and what may be silent at a time. A fade to nothing and back is some of it.
local TAKES, SILENT = 3, 0.5

-- What is before the client: its script in ReplicatedFirst, and the seconds in which the client's modules load.
local function first(world: any, heard: any)
	heard.takes = TAKES
	world.services.ReplicatedFirst = { RemoveDefaultLoadingScreen = function() end }
	world.services.TeleportService.GetArrivingTeleportGui = function(): any
		return nil
	end
	world.services.Players.LocalPlayer.WaitForChild = function(): any
		return nil
	end
	world.task.delay = function() end
	tracks.listen()
	world.load("roblox/first/init.client")
	for _ = 1, 6 * 15 do
		heard.pass(1 / 15)
		tracks.hear(heard, 1 / 15)
	end
end

local function quiet(state: string, most: number?)
	local longest = tracks.silent.longest
	assert.truthy(longest <= (most or SILENT), `{state}: {longest} seconds`)
	tracks.listen()
end

local function boss()
	local group = SpawnGroup.new()
	group.effect, group.begin, group.unitScaling = StatusEffects.boss, 0, SpawnGroup.never
	Vars.state.rules.spawns:clear()
	Vars.state.rules.spawns:add(group)
	Vars.state.wave = 2
	Events.fire(EventType.WaveEvent.new())
end

local function way(shown: clients.Shown)
	local heard = shown.heard
	-- The client's first frames went on with the Sound that was there.
	local name, sound = track(shown)
	assert.equal(name, "menu")
	assert.truthy(sound.TimePosition > 3, sound.TimePosition)
	quiet("loading", 0)
	-- And a world's first track is on its way already.
	local asked = 0
	for other in tracks.made(shown) do
		asked += if table.find(tracks.INGAME, other) ~= nil then 1 else 0
	end
	assert.equal(asked, 1)

	Vars.ui.planet:show()
	pass(shown, 8)
	assert.equal(track(shown), "launch")
	Vars.ui.planet:hide()
	pass(shown, 5)
	assert.equal(track(shown), "menu")
	quiet("the menu's planets")

	land(shown)
	pass(shown, 10)
	assert.truthy(table.find(tracks.INGAME, (track(shown))) ~= nil)
	quiet("a world's first seconds")

	for _ = 1, 2 do
		finish(shown)
		pass(shown, 1)
	end
	quiet("between two tracks")

	Vars.state:set(GameState.State.paused)
	for _, dialog in { "paused", "research", "planet", "database", "settings" } do
		Vars.ui[dialog]:show()
		pass(shown, 1)
		Vars.ui[dialog]:hide()
		pass(shown, 0.5)
	end
	Vars.state:set(GameState.State.playing)
	quiet("the pause menu and its pages", 0)

	boss()
	pass(shown, 24)
	assert.truthy(table.find({ "boss1", "boss2", "game2", "game5" }, (track(shown))) ~= nil, (track(shown)))
	quiet("a boss's wave")

	-- A round that is lost or won, or the way to another sector: the server's next world.
	local net, active = Vars.net, Vars.net.active
	net.active = function()
		return true
	end
	Vars.logic.gameOver(Vars.state.rules.waveTeam)
	pass(shown, 5)
	Vars.logic:reset()
	pass(shown, 10)
	Vars.control:playSector(Vars.content:sector("groundZero").sector)
	pass(shown, 10)
	net.active = active
	assert.truthy(Vars.state:isGame())
	quiet("from a world to the next")

	-- A phone's call stops all that Roblox plays.
	name, sound = track(shown)
	sound:Pause()
	pass(shown, 5)
	assert.truthy(track(shown) ~= nil)
	quiet("after a call", 1)

	-- All that isn't there yet is refused, as the one that plays ends.
	for id in tracks.names do
		heard.refused[id] = if tracks.made(shown)[tracks.names[id]] == nil then true else nil
	end
	finish(shown)
	pass(shown, 5)
	quiet("where Roblox gives no more tracks")

	Core.settings:put("musicvol", 0)
	pass(shown, 3)
	tracks.listen()
	Core.settings:put("musicvol", 100)
	pass(shown, 3)
	quiet("the player's own silence is over")

	Vars.logic:reset()
	pass(shown, 8)
	assert.equal(track(shown), "menu")
	quiet("back in the menu")
end

-- To the end of the track that plays, the last of it in frames that are all the game's clock counts, and what comes then.
local function ends(shown: clients.Shown): string
	local name, sound = track(shown)
	local length = (tracks.TRACKS :: any)[name :: string]
	pass(shown, math.floor(length - sound.TimePosition - 35), 1)
	assert.equal({ track(shown) }, { name, sound } :: any)
	for _ = 1, 40 * 15 do
		pass(shown, 1 / 15)
		local now, its = track(shown)
		if now ~= name or its.TimePosition < 1 then
			pass(shown, 1)
			return track(shown) :: string
		end
	end
	error(`{name} goes on`)
end

-- In a world in peace, its first track playing.
local function peace(shown: clients.Shown)
	Vars.control.sound.isDark = function(): boolean
		return false
	end
	land(shown)
	pass(shown, 10)
	quiet("a world's first seconds")
end

-- The same track again would not be silent either, but it is only for when there is no other.
local function turns(shown: clients.Shown)
	peace(shown)
	local last = track(shown)
	for i = 1, 3 do
		local own = ends(shown)
		assert.truthy(own ~= last and table.find(tracks.INGAME, own) ~= nil, `the {i}.: {own} after {last}`)
		quiet(`after {last}`)
		last = own
	end
end

-- Whether Roblox says so or its file just never comes, another one is there in time.
local function refused(shown: clients.Shown)
	peace(shown)
	for _, how in { "refused", "loading" } do
		local last = track(shown)
		local music, chosen: string? = nil, nil
		for _, each in Vars.control.sound.ambientMusic do
			for name in tracks.TRACKS do
				if each == (Musics :: any)[name] and name ~= last and tracks.made(shown)[name] == nil then
					music, chosen = each, name
				end
			end
		end
		for id, name in tracks.names do
			if name == chosen then
				shown.heard[how][id] = true
			end
		end
		-- It is the next one's turn.
		Vars.control.sound.first = music
		local own = ends(shown)
		assert.equal(tracks.made(shown)[chosen :: string], 1, how)
		assert.truthy(own ~= last and own ~= chosen, `{how}: {own} after {last}, not {chosen}`)
		quiet(`{chosen} is {how}`)
	end
end

local function visit(test: (shown: clients.Shown) -> ()): () -> ()
	return tracks.visit(test, nil, "always", function(shown)
		tracks.listen()
		tracks.loading(shown, 5, function() end)
	end, first)
end

return keep({ Core, FileSystem, Vars }, {
	["each track that is over is followed by another at once, though that takes three seconds to come"] = visit(turns),

	["one that Roblox refuses, or that never comes, is passed over before the last is over"] = visit(refused),

	["from the loading screen to the way back nothing is silent for more than half a second"] = tracks.visit(
		way,
		nil,
		"always",
		function(shown)
			-- The three seconds that the first track took are Roblox's.
			assert.near(tracks.silent.longest, TAKES, 0.2)
			tracks.listen()
			tracks.loading(shown, 5, function() end)
		end,
		first
	),
})
