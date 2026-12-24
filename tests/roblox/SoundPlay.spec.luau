--!strict
-- Rodustry: original file (GPL-3.0).
-- A visit to a place whose pack has the music, at its real lengths, and a sound that goes round: what a player hears of it,
-- on the Sounds of Roblox that the whole client plays.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local fs = require("@lune/fs")
local GameState = require("../../src/core/core/GameState") :: any
local keep = require("../keep")
local players = require("./players")
local Team = require("../../src/core/game/Team") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any

local MAP = "maps/serpulo/groundZero.msav"

-- The tracks a place may have, in seconds (data/sounds/terms.json).
local TRACKS = {
	boss1 = 192.052,
	boss2 = 183.484,
	editor = 144.118,
	fine = 140.643,
	game1 = 94.407,
	game2 = 94.772,
	game3 = 152.686,
	game4 = 192.052,
	game5 = 152.686,
	game6 = 138.919,
	game7 = 152.451,
	game8 = 166.348,
	game9 = 180.062,
	launch = 82.965,
	menu = 70.06,
}
-- What SoundControl has for a world in peace, and in trouble.
local INGAME = { "fine", "game1", "game2", "game3", "game4", "game5", "game6", "game7", "game8", "game9" }
local DRILL = "rbxassetid://99"

local names: { [string]: string }, lengths: { [string]: number }, pack = {}, { [DRILL] = 60 }, ""
do
	local id = 100
	for name, seconds in TRACKS do
		id += 1
		names[`rbxassetid://{id}`], lengths[`rbxassetid://{id}`] = name, seconds
		pack ..= `music/{name} {id} - {seconds} Anuke, GPL-3.0\n`
	end
	pack ..= "sounds/loops/loopDrill 99 5 4\n"
end

local function visit(test: (shown: clients.Shown) -> (), kept: { [string]: buffer }?): () -> ()
	return clients.playing(false, function(shown)
		shown.load()
		test(shown)
	end, function(player: players.Player)
		player.files = table.clone(player.files)
		player.files[MAP] = fs.readFile("upstream/mindustry/core/assets/" .. MAP)
		player.world.replicated.RodustrySounds = { value = pack }
		player.lengths = lengths
		player.kept = kept or player.kept
	end)
end

-- Time goes by for the game and for the Sounds, in frames of so many seconds.
local function pass(shown: clients.Shown, seconds: number, frame: number?)
	local each = frame or 1 / 15
	for _ = 1, math.round(seconds / each) do
		shown.heard.pass(each)
		shown.frame(1, each)
	end
end

-- The track that plays, and its Sound. There is never more than one.
local function track(shown: clients.Shown): (string?, any)
	local name: string?, found: any = nil, nil
	for _, sound in shown.heard.playing() do
		if names[sound.SoundId] ~= nil then
			assert.equal(found, nil)
			name, found = names[sound.SoundId], sound
		end
	end
	return name, found
end

local function drill(shown: clients.Shown): any
	for _, sound in shown.heard.playing() do
		if sound.SoundId == DRILL then
			return sound
		end
	end
	return nil
end

local function land(shown: clients.Shown)
	Vars.control:playSector(Vars.content:sector("groundZero").sector)
	pass(shown, 1)
	assert.truthy(Vars.state:isGame())
end

local tests = {
	["the menu's music goes round, a world's comes after three minutes, plays to its end, and isn't the last again"] = visit(
		function(shown)
			pass(shown, 3)
			local name, sound = track(shown)
			assert.equal(name, "menu")
			assert.equal(sound.Looped, true)
			-- Two seconds, by upstream's finTime.
			assert.near(sound.Volume, 1, 1e-6)
			pass(shown, 70, 0.5)
			assert.equal(track(shown), "menu")
			assert.near(sound.TimePosition, 73 - TRACKS.menu, 0.2)

			Vars.ui.planet:show()
			pass(shown, 4.2)
			name, sound = track(shown)
			assert.equal(name, "launch")
			assert.near(sound.Volume, 1, 0.01)
			Vars.ui.planet:hide()

			land(shown)
			pass(shown, 2)
			assert.equal(track(shown), nil)

			local last: string? = nil
			for _ = 1, 2 do
				pass(shown, 20, 0.5)
				assert.equal(track(shown), nil)
				for _ = 1, 3 do
					Time.nextMinute()
				end
				pass(shown, 1)
				local own
				own, sound = track(shown)
				assert.truthy(own ~= nil and table.find(INGAME, own :: string) ~= nil, tostring(own))
				assert.truthy(own ~= last, own)
				last = own
				assert.equal({ sound.Looped, sound.Volume }, { false, 1 } :: { any })
				local whole = (TRACKS :: any)[own :: string]
				pass(shown, whole - 3 - sound.TimePosition, 0.5)
				assert.equal(track(shown), own)
				pass(shown, 4)
				assert.equal(track(shown), nil)
			end
		end
	),

	["the volumes a player sets are heard at once, and are theirs on the next visit"] = function()
		local kept: { [string]: buffer } = {}
		visit(function(shown)
			pass(shown, 3)
			local _, sound = track(shown)
			Core.settings:put("musicvol", 30)
			pass(shown, 0.2)
			assert.near(sound.Volume, 0.3, 1e-6)
			Core.settings:put("musicvol", 0)
			pass(shown, 0.2)
			assert.equal(sound.Volume, 0)
			Core.settings:put("musicvol", 40)
			Core.settings:put("ambientvol", 0)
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
			pass(shown, 3)
			local name, sound = track(shown)
			assert.equal(name, "menu")
			assert.near(sound.Volume, 0.4, 1e-6)
			assert.equal(Core.settings:getInt("ambientvol"), 0)
		end, kept)()
	end,

	["a drill is heard where it stands, not from afar, nor while the game is paused, and no longer than it stands"] = visit(
		function(shown)
			land(shown)
			assert.equal(drill(shown), nil)
			-- Beside the core, on ore.
			local core = Vars.player.team:core()
			local copper, block = Vars.content:item("copper"), Vars.content:block("mechanical-drill")
			local place: any = nil
			for _, tile in Vars.world.tiles do
				if tile:drop() == copper and tile:block().name == "air" and tile:dst(core) < 40 * 8 then
					local free = true
					for x = 0, 1 do
						for y = 0, 1 do
							local other = Vars.world:tile(tile.x + x, tile.y + y)
							free = free and other ~= nil and other:block().name == "air"
						end
					end
					if free then
						place = tile
						break
					end
				end
			end
			place:setBlock(block, Team.sharded, 0)
			-- Looked at from so many world units to its left.
			local function look(left: number, seconds: number)
				for _ = 1, math.round(seconds * 15) do
					Core.camera.position:set(place.x * 8 - left, place.y * 8)

					pass(shown, 1 / 15)
				end
			end
			look(0, 6)
			local sound = drill(shown)
			assert.truthy(sound ~= nil)
			assert.equal(sound.Looped, true)
			assert.equal({ sound.LoopRegion.Min, sound.LoopRegion.Max }, { 5, 9 })
			assert.near(sound.Volume, place.build:getAmbientVolume(), 1e-4)
			-- 16000 over the square of how far it is (Sound.calcFalloff), and as far to a side as a sound may be.
			look(200, 3)
			assert.near(sound.Volume, place.build:getAmbientVolume() * 0.4, 5e-4)
			assert.near(sound.Parent.Position.X, 9, 1e-4)
			look(-200, 3)
			assert.near(sound.Parent.Position.X, -9, 1e-4)
			look(900, 3)
			assert.equal(drill(shown), nil)
			look(0, 3)
			assert.near(drill(shown).Volume, place.build:getAmbientVolume(), 1e-4)

			Vars.state:set(GameState.State.paused)
			pass(shown, 0.5)
			assert.equal(drill(shown), nil)
			Vars.state:set(GameState.State.playing)
			pass(shown, 0.5)
			assert.truthy(drill(shown) ~= nil)

			place:setAir()
			pass(shown, 4)
			assert.equal(drill(shown), nil)
		end
	),
}

return keep({ Core, FileSystem, Vars }, tests)
