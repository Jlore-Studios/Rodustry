--!strict
-- Rodustry: original file (GPL-3.0).
-- A place whose worlds have music all the time (Server.start's music = "always"): when a track comes, and which.
local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local GameState = require("../../src/core/core/GameState") :: any
local keep = require("../keep")
local Team = require("../../src/core/game/Team") :: any
local tracks = require("./tracks")
local Vars = require("../../src/core/Vars") :: any

local await, finish, land, made, names, pass, track, visit =
	tracks.await, tracks.finish, tracks.land, tracks.made, tracks.names, tracks.pass, tracks.track, tracks.visit

local INGAME = tracks.INGAME

local tests = {
	["the loading screen has the menu's music, which fades in and goes on in the menu, from one Sound"] = function()
		local all: { number } = {}
		visit(
			function(shown)
				-- How many frames the loading takes goes by the machine's speed. Opening's own fade is Opening.spec's.
				local last = 0
				for i, volume in all do
					assert.truthy(volume >= last and volume - last <= 0.04, `{i}: {last} and {volume}`)
					last = volume
				end
				assert.truthy(last > 0.3, `{last} after {#all} frames`)
				-- And no step where the game takes it over.
				local name, sound = track(shown)
				assert.equal(name, "menu")
				assert.near(sound.Volume, last + 1 / 30, 0.05)
				local at = sound.TimePosition
				pass(shown, 3)
				local now, same = track(shown)
				assert.equal({ now, same == sound } :: any, { "menu", true } :: any)
				assert.near(sound.TimePosition, at + 3, 0.01)
				assert.near(sound.Volume, 1, 1e-6)
				assert.equal(made(shown), { menu = 1 })
			end,
			nil,
			nil,
			function(shown)
				tracks.loading(shown, 20, function(_name, volume)
					table.insert(all, volume)
				end)
			end
		)()
	end,

	["a loading screen without the menu's track has the one of a launch, and the menu goes over to its own"] = function()
		local heard: { [string]: boolean } = {}
		visit(
			function(shown)
				assert.equal(heard, { launch = true })
				pass(shown, 1)
				assert.equal(track(shown), "launch")
				pass(shown, 3)
				assert.equal(track(shown), nil)
				-- A minute later Roblox is asked for it again.
				shown.heard.refused = {}
				pass(shown, 62, 0.5)
				assert.equal(track(shown), "menu")
			end,
			nil,
			nil,
			function(shown)
				for id, name in names do
					shown.heard.refused[id] = if name == "menu" then true else nil
				end
				-- What is refused plays nothing.
				tracks.loading(shown, 20, function(name, volume)
					if volume > 0 then
						heard[name :: string] = true
					end
				end)
			end
		)()
	end,

	["with music always a world has a track within seconds, the next after a pause, each another, and one Sound at a time"] = visit(
		function(shown)
			pass(shown, 3)
			assert.equal(track(shown), "menu")
			land(shown)
			-- The menu's fades out.
			local name, sound = track(shown)
			assert.equal(name, "menu")
			assert.truthy(sound.Volume < 1 and sound.Volume > 0, sound.Volume)
			pass(shown, 1.2)
			assert.equal(track(shown), nil)
			local waited, last
			waited, last, sound = await(shown, 3)
			assert.truthy(waited < 2, waited)
			for _ = 1, 4 do
				assert.truthy(table.find(INGAME, last) ~= nil, last)
				assert.equal({ sound.Looped, sound.Volume }, { false, 0.5 } :: { any })
				-- A pause and a dialog leave it as it is.
				Vars.state:set(GameState.State.paused)
				pass(shown, 1)
				Vars.state:set(GameState.State.playing)
				Vars.ui.settings:show()
				pass(shown, 1)
				Vars.ui.settings:hide()
				assert.equal({ track(shown) }, { last, sound } :: any)
				assert.equal(sound.Volume, 0.5)
				finish(shown)
				local own
				waited, own, sound = await(shown, 25)
				assert.near(waited, 20, 1)
				assert.truthy(own ~= last, own)
				last = own
			end
			for each, count in made(shown) do
				assert.equal(count, 1, each)
			end

			-- Out of the world it fades out, and the menu's comes in.
			Vars.logic:reset()
			pass(shown, 1)
			assert.equal(track(shown), last)
			assert.truthy(sound.Volume < 0.3, sound.Volume)
			pass(shown, 4)
			name, sound = track(shown)
			assert.equal(name, "menu")
			assert.near(sound.Volume, 1, 1e-3)
			-- And another world begins as the first did.
			land(shown)
			pass(shown, 1.5)
			assert.truthy((await(shown, 3)) < 2)
			assert.equal(made(shown).menu, 1)
		end,
		nil,
		"always"
	),

	["with music always a boss has its own: what plays fades out for it, but not one that a processor asked for"] = visit(
		function(shown)
			land(shown)
			pass(shown, 3)
			local _, name, sound = await(shown, 6)
			while table.find({ "game2", "game5" }, name) ~= nil do
				-- Two are both dark and a boss's.
				finish(shown)
				_, name, sound = await(shown, 25)
			end
			local StatusEffects = require("../../src/core/content/StatusEffects") :: any
			local SpawnGroup = require("../../src/core/game/SpawnGroup") :: any
			local EventType, Events =
				require("../../src/core/game/EventType") :: any, require("../../src/core/arc/Events") :: any
			local group = SpawnGroup.new()
			group.effect, group.begin, group.unitScaling = StatusEffects.boss, 0, SpawnGroup.never
			Vars.state.rules.spawns:clear()
			Vars.state.rules.spawns:add(group)
			Vars.state.wave = 2
			local BOSS = { "boss1", "boss2", "game2", "game5" }
			Events.fire(EventType.WaveEvent.new())
			-- Upstream's 8 to 15 seconds.
			pass(shown, 7.5)
			assert.equal({ track(shown) }, { name, sound } :: any)
			assert.equal(sound.Volume, 0.5)
			local least = 0.5
			for _ = 1, 12 * 15 do
				pass(shown, 1 / 15)
				local now, its = track(shown)
				if now ~= name then
					break
				end
				assert.truthy(its.Volume <= least, its.Volume)
				least = its.Volume
			end
			assert.truthy(least < 0.05, least)
			pass(shown, 0.2)
			local boss
			boss, sound = track(shown)
			assert.truthy(table.find(BOSS, boss) ~= nil, boss)
			assert.equal(sound.Volume, 0.5)

			-- The next boss's wave leaves its music as it is, and one that a processor asked for.
			Events.fire(EventType.WaveEvent.new())
			pass(shown, 18)
			assert.equal({ track(shown) }, { boss, sound } :: any)
			local Musics = require("../../src/core/gen/Musics") :: any
			Vars.control.sound:playMusic(Musics.editor, true)
			Events.fire(EventType.WaveEvent.new())
			pass(shown, 18)
			local asked = track(shown)
			assert.equal(asked, "editor")
		end,
		nil,
		"always"
	),

	["on the way from one of a server's worlds to its next the music fades out, and the menu's doesn't come between"] = visit(
		function(shown)
			land(shown)
			pass(shown, 4)
			local name = track(shown)
			assert.truthy(table.find(INGAME, name) ~= nil, tostring(name))
			local net, active = Vars.net, Vars.net.active
			net.active = function()
				return true
			end
			local ok, thrown = pcall(function()
				Vars.logic:reset()
				for _ = 1, 5 * 15 do
					pass(shown, 1 / 15)
					local now = track(shown)
					assert.truthy(now == nil or now == name, now)
				end
				assert.equal(track(shown), nil)
				Vars.control:playSector(Vars.content:sector("groundZero").sector)
				for _ = 1, 30 do
					if Vars.state:isGame() then
						break
					end
					pass(shown, 1 / 15)
				end
			end)
			net.active = active
			assert.truthy(ok, tostring(thrown))
			-- And one who only watches hears the next world's.
			Vars.player.team = Team.derelict
			local waited, own, sound = await(shown, 5)
			assert.truthy(waited < 4, waited)
			pass(shown, 5)
			assert.equal({ track(shown) }, { own, sound } :: any)
			assert.equal(sound.Volume, 0.5)
		end,
		nil,
		"always"
	),
}

return keep({ Core, FileSystem, Vars }, tests)
