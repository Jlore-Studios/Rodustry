--!strict
-- Rodustry: original file (GPL-3.0).
-- The music from a player's first second in the place (roblox/first), before there is a client, and how that takes it over
-- (roblox/client/audio/First and Speakers). MusicWhole.spec has it in a whole client.
local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local DataOutputStream = require("../../src/core/java/DataOutputStream") :: any
local ByteArrayOutputStream = require("../../src/core/java/ByteArrayOutputStream") :: any
local host = require("./host")
local keep = require("../keep")
local roblox: any = require("@lune/roblox")
local Settings = require("../../src/core/arc/Settings") :: any
local sounds = require("./sounds")

local ID = "rbxassetid://12"
local PACK = "sounds/ui/uiButton 1 0 0.5\nmusic/launch 13 - 80 Anuke\nmusic/menu 12 1 60 Anuke\n"

-- before: what the test changes of the world before the script runs.
local function setup(before: ((world: any, heard: any) -> ())?): (any, any)
	local world = host.new()
	local heard = sounds.use(world, { [ID] = 70 })
	world.workspace = roblox.Instance.new("Folder")
	world.task.delay = function() end
	world.services.ReplicatedFirst = { RemoveDefaultLoadingScreen = function() end }
	world.services.TeleportService.GetArrivingTeleportGui = function(): any
		return nil
	end
	world.services.Players = {
		LocalPlayer = {
			WaitForChild = function(): any
				return nil
			end,
		},
	}
	if before ~= nil then
		before(world, heard)
	end
	world.load("roblox/first/init.client")
	return world, heard
end

local function pass(heard: any, seconds: number)
	for _ = 1, math.round(seconds * 10) do
		heard.pass(0.1)
	end
end

local function packed(world: any)
	world.replicated.RodustrySounds = { value = PACK }
end

-- A settings file with these, as the game writes it.
local function settings(values: { { any } }): { [string]: buffer }
	local bytes = ByteArrayOutputStream.new()
	local out = DataOutputStream.new(bytes)
	out:writeInt(#values)
	for _, value in values do
		out:writeUTF(value[1])
		out:writeByte(value[2])
		if value[2] == 0 then
			out:writeBoolean(value[3])
		elseif value[2] == 1 then
			out:writeInt(value[3])
		elseif value[2] == 2 then
			out:writeLong(0, value[3])
		elseif value[2] == 3 then
			out:writeFloat(value[3])
		elseif value[2] == 4 then
			out:writeUTF(value[3])
		else
			out:writeInt(buffer.len(value[3]))
			out:write(value[3])
		end
	end
	return { ["settings.bin"] = bytes:toByteArray() }
end

return keep({ Core }, {
	["it asks for the menu's track at once, and fades in over two seconds once that is there"] = function()
		local _, heard = setup(function(world, all)
			packed(world)
			all.takes = 2
		end)
		local sound = heard.playing()[1]
		assert.equal(#heard.made, 1)
		assert.equal({ sound.SoundId, sound.Looped, sound.Volume } :: any, { ID, true, 0 } :: any)
		assert.equal({ sound.LoopRegion.Min, sound.LoopRegion.Max }, { 1, 61 })
		pass(heard, 1.9)
		assert.equal(sound.Volume, 0)
		pass(heard, 1.1)
		assert.near(sound.Volume, 0.5, 0.06)
		pass(heard, 1.1)
		assert.near(sound.Volume, 1, 1e-6)
	end,

	["the place's project can name it, so that the pack isn't waited for"] = function()
		local _, heard = setup(function(world)
			world.script("roblox/first/init.client"):SetAttribute("RodustryMusic", "12 1 61")
			function world.game.IsLoaded(): boolean
				error("it waits")
			end
		end)
		local sound = heard.playing()[1]
		assert.equal({ sound.SoundId, sound.LoopRegion.Max } :: any, { ID, 61 } :: any)
	end,

	["a place without music has none, and who had it off hears none and loads none"] = function()
		local _, heard = setup()
		assert.equal(#heard.made, 0)
		_, heard = setup(function(world)
			packed(world)
			world.kept.RodustryMusic = 0
		end)
		assert.equal(#heard.made, 0)
	end,

	["it is as loud as it was in the place before, then as the player's files say, and gone if they have it off"] = function()
		local world, heard = setup(function(new)
			packed(new)
			new.kept.RodustryMusic = 0.4
		end)
		local first, sound = world.load("roblox/client/audio/First"), heard.playing()[1]
		pass(heard, 2.1)
		assert.near(sound.Volume, 0.4, 1e-6)
		first.told(settings({
			{ "a", 0, true },
			{ "b", 2, 5 },
			{ "c", 3, 0.5 },
			{ "musicvolume", 1, 3 },
			{ "d", 4, "musicvol" },
			{ "e", 5, buffer.create(70) },
			{ "musicvol", 1, 60 },
		}))
		pass(heard, 2.1)
		assert.near(sound.Volume, 0.6, 1e-6)
		assert.equal(world.kept.RodustryMusic, 0.6)
		-- What can't be read changes nothing.
		first.told({ ["settings.bin"] = buffer.fromstring("nothing of the kind") })
		assert.equal(world.kept.RodustryMusic, 0.6)
		first.told(settings({ { "musicvol", 1, 0 } }))
		assert.equal(#heard.playing(), 0)
		assert.equal(world.kept.RodustryMusic, 0)
	end,

	["files that don't arrive say nothing: it stays as it was in the place before, and off if it was off"] = function()
		for _, before in { 0, 0.4 } do
			local world, heard = setup(function(new)
				packed(new)
				new.kept.RodustryMusic = before
			end)
			local first = world.load("roblox/client/audio/First")
			first.told({})
			assert.equal(world.kept.RodustryMusic, before)
			pass(heard, 2.1)
			local sound = heard.playing()[1]
			assert.near(if sound ~= nil then sound.Volume else 0, before, 1e-6)
			-- And the game has it from there, with the settings that it begins with.
			local own = Settings.new()
			first.into(own)
			assert.equal(own:getInt("musicvol", 100), before * 100)
		end
		-- Who comes from elsewhere has Mindustry's own, and nothing is stored.
		local world, heard = setup(packed)
		local first, own = world.load("roblox/client/audio/First"), Settings.new()
		first.told({})
		first.into(own)
		assert.equal(own:has("musicvol"), false)
		assert.equal(world.kept.RodustryMusic, nil)
		pass(heard, 2.1)
		assert.equal(heard.playing()[1].Volume, 1)
	end,

	["a file that did arrive goes before the place before, also if it only has what isn't changed"] = function()
		for _, values in { {}, { { "musicvol", 1, 70 } } } :: { { any } } do
			local world = setup(function(new)
				packed(new)
				new.kept.RodustryMusic = 0
			end)
			local first, own = world.load("roblox/client/audio/First"), Settings.new()
			first.told(settings(values))
			assert.equal(world.kept.RodustryMusic, if #values == 0 then 1 else 0.7)
			first.into(own)
			assert.equal(own:has("musicvol"), false)
		end
	end,

	["the game's own voice of that track goes on with the same Sound, where and as loud as it is"] = function()
		local world, heard = setup(packed)
		local speakers = world.load("roblox/client/audio/Speakers").new()
		local sound = heard.playing()[1]
		pass(heard, 1)
		local name = `{ID} 1 61`
		local first = world.load("roblox/client/audio/First")
		assert.near(first.level(1), 0.5, 0.06)
		assert.equal(first.take("rbxassetid://12"), nil)
		local channel = speakers:start(name, 1, 0.5, 1, 0, true, false)
		assert.equal(channel.sound, sound)
		assert.near(sound.TimePosition, 2, 1e-6)
		-- The script's fade is over.
		pass(heard, 2)
		assert.equal(sound.Volume, 0.5)
		assert.equal(first.level(1), 0)
		-- Another one is another Sound.
		assert.truthy(speakers:start(name, 1, 0.5, 1, 0, true, false).sound ~= sound)
	end,

	["a sound that comes later is on its way before, and it is that Sound which plays"] = function()
		local world, heard = setup()
		local speakers = world.load("roblox/client/audio/Speakers").new()
		heard.takes = 3
		assert.equal(speakers:prepare(ID), false)
		pass(heard, 2.5)
		assert.equal(speakers:prepare(ID), false)
		assert.equal(#heard.playing(), 0)
		pass(heard, 1)
		assert.equal(speakers:prepare(ID), true)
		assert.equal(#heard.made, 1)
		speakers:start(ID, 1, 0.5, 1, 0, false, false)
		assert.equal(heard.playing()[1], heard.made[1])
		heard.refused["rbxassetid://9"] = true
		assert.equal(speakers:prepare("rbxassetid://9"), nil)
	end,
})
