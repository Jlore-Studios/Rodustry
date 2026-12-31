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

return keep({ Core, FileSystem, Vars }, {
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
