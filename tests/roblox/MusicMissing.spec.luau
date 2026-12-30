--!strict
-- Rodustry: original file (GPL-3.0).
-- A place whose worlds have music all the time, and a player who has it off, or a track that doesn't come.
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

local tests = {
	["with music always the player's volume counts: nothing at 0, and the track is back with the volume"] = visit(
		function(shown)
			land(shown)
			local _, name, sound = await(shown, 6)
			pass(shown, 1)
			_, name, sound = await(shown, 6)
			while name == "menu" do
				pass(shown, 1)
				_, name, sound = await(shown, 6)
			end
			Core.settings:put("musicvol", 40)
			pass(shown, 0.2)
			assert.near(sound.Volume, 0.2, 1e-6)
			Core.settings:put("musicvol", 0)
			pass(shown, 0.2)
			assert.equal(sound.Volume, 0)
			Core.settings:put("musicvol", 100)
			pass(shown, 1)
			assert.truthy(sound.Volume > 0 and sound.Volume < 0.5, sound.Volume)
			pass(shown, 1.2)
			assert.near(sound.Volume, 0.5, 1e-6)

			-- A map or a mode that wants none has none, whatever the place says.
			Vars.state.rules.disableMusic = true
			finish(shown)
			pass(shown, 40, 0.5)
			assert.equal(track(shown), nil)
			Vars.state.rules.disableMusic = false
			-- Nor does one begin while the music is off. It does once it is on.
			Core.settings:put("musicvol", 0)
			-- In frames as long as the game's clock takes one to be.
			pass(shown, 22)
			assert.equal(track(shown), nil)
			Core.settings:put("musicvol", 100)
			assert.truthy((await(shown, 3)) < 1)
			-- The player's own setting for it: no pause at all, as upstream has it.
			Core.settings:put("alwaysmusic", true)
			finish(shown)
			assert.truthy((await(shown, 3)) < 1)
			local at
			at, sound = track(shown)
			pass(shown, 5)
			assert.equal({ track(shown) }, { at, sound } :: any)
			assert.near(sound.Volume, 0.5, 1e-6)
		end,
		nil,
		"always"
	),

	["a player whose music is off hears none and loads none, from the loading screen on"] = function()
		local kept: { [string]: buffer } = {}
		visit(function(shown)
			Core.settings:put("musicvol", 0)
			pass(shown, 12)
			local load = shown.player.world.load
			local reader, KeptFiles = load("roblox/shared/Frames").Reader.new(), load("roblox/shared/KeptFiles")
			for _, chunk in shown.player.changes do
				for _, packet in reader:read(chunk) do
					local change = KeptFiles.change(packet)
					kept[change.name] = change.bytes
				end
			end
		end)()
		visit(function(shown)
			pass(shown, 5)
			land(shown)
			pass(shown, 30, 0.5)
			assert.equal(made(shown), {})
		end, kept, "always")()
	end,

	["with music always a track that Roblox refuses is passed over, and a late one is heard whole"] = visit(
		function(shown)
			-- All but one of those of a world in peace, and all of those of trouble.
			for id, name in names do
				if name ~= "menu" and name ~= "game6" and name ~= "launch" then
					shown.heard.refused[id] = true
				end
				if name == "game6" then
					shown.heard.loading[id] = true
				end
			end
			pass(shown, 3)
			land(shown)
			pass(shown, 5)
			local name, sound = track(shown)
			assert.equal({ name, sound.IsLoaded, sound.TimePosition } :: any, { "game6", false, 0 } :: any)
			table.clear(shown.heard.loading)
			pass(shown, 2)
			assert.near(sound.TimePosition, 2, 0.1)
			finish(shown)
			-- There is no other, so it comes again.
			assert.near((await(shown, 25)), 20, 1)
			assert.equal(track(shown), "game6")
		end,
		nil,
		"always"
	),

	["with music always a track that is on its way for more than 20 seconds isn't waited for"] = visit(function(shown)
		for id, name in names do
			shown.heard.loading[id] = if name == "menu" or name == "game6" then nil else true
		end
		pass(shown, 3)
		land(shown)
		pass(shown, 2.2)
		local seen: { [string]: boolean } = {}
		for _ = 1, 150 do
			pass(shown, 1)
			local now, its = track(shown)
			if now ~= nil then
				seen[now] = true
				if its.TimePosition > 0 then
					break
				end
			end
		end
		assert.equal(track(shown), "game6")
		local count = 0
		for _ in seen do
			count += 1
		end
		assert.truthy(count > 1, count)
	end, nil, "always"),
}

return keep({ Core, FileSystem, Vars }, tests)
