--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of what a player hears in a place whose pack has the music, at its real lengths: the whole client, and what plays on the Sounds
-- of Roblox (sounds.luau).
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local fs = require("@lune/fs")
local players = require("./players")
local Vars = require("../../src/core/Vars") :: any

local tracks = {}

local MAP = "maps/serpulo/groundZero.msav"

-- The tracks a place may have, in seconds (data/sounds/terms.json).
tracks.TRACKS = {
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
tracks.INGAME = { "fine", "game1", "game2", "game3", "game4", "game5", "game6", "game7", "game8", "game9" }
tracks.DRILL = "rbxassetid://99"

-- The tracks' names by their Sounds' ids.
local names: { [string]: string }, lengths: { [string]: number }, pack = {}, { [tracks.DRILL] = 60 }, ""
tracks.names = names
do
	local id = 100
	for name, seconds in tracks.TRACKS do
		id += 1
		names[`rbxassetid://{id}`], lengths[`rbxassetid://{id}`] = name, seconds
		pack ..= `music/{name} {id} - {seconds} Anuke, GPL-3.0\n`
	end
	pack ..= "sounds/loops/loopDrill 99 5 4\n"
end

-- How far the client's clock is ahead of the machine's, in seconds.
local ahead = 0

-- How long nothing has been heard for, in seconds, the longest that was, and in all: since tracks.listen().
tracks.silent = { now = 0, longest = 0, all = 0 }
-- As loud as this is still heard: a sixteenth of what a world's track has.
local FAINT = 1 / 32

function tracks.listen()
	tracks.silent = { now = 0, longest = 0, all = 0 }
end

-- So many seconds went by with what plays now.
function tracks.hear(heard: any, seconds: number)
	local silent, audible = tracks.silent, false
	for _, sound in heard.playing() do
		audible = audible or (names[sound.SoundId] ~= nil and sound.IsLoaded and sound.Volume > FAINT)
	end
	silent.now = if audible then 0 else silent.now + seconds
	silent.longest = math.max(silent.longest, silent.now)
	silent.all += if audible then 0 else seconds
end

-- music: what the place says of it. loads: what happens in place of the loading screen's frames. first: what is there before the client.
function tracks.visit(
	test: (shown: clients.Shown) -> (),
	kept: { [string]: buffer }?,
	music: string?,
	loads: ((shown: clients.Shown) -> ())?,
	first: ((world: any, heard: any) -> ())?
): () -> ()
	return clients.playing(false, function(shown)
		if loads ~= nil then
			loads(shown)
		else
			shown.load()
		end
		test(shown)
	end, function(player: players.Player)
		player.files = table.clone(player.files)
		player.files[MAP] = fs.readFile("upstream/mindustry/core/assets/" .. MAP)
		player.world.replicated.RodustrySounds = { value = pack }
		player.lengths = lengths
		player.said.music = music
		ahead = 0
		player.world.os = table.clone(os)
		player.world.os.clock = function(): number
			return os.clock() + ahead
		end
		player.kept = kept or player.kept
		if first ~= nil then
			(player :: any).first = function(heard: any)
				first(player.world, heard)
			end
		end
	end)
end

-- Time goes by for the game and for the Sounds, in frames of so many seconds.
function tracks.pass(shown: clients.Shown, seconds: number, frame: number?)
	local each = frame or 1 / 15
	for _ = 1, math.round(seconds / each) do
		shown.heard.pass(each)
		shown.frame(1, each)
		tracks.hear(shown.heard, each)
	end
end

-- The track that plays, and its Sound. There is never more than one.
function tracks.track(shown: clients.Shown): (string?, any)
	local name: string?, found: any = nil, nil
	for _, sound in shown.heard.playing() do
		if names[sound.SoundId] ~= nil then
			assert.equal(found, nil)
			name, found = names[sound.SoundId], sound
		end
	end
	return name, found
end

function tracks.drill(shown: clients.Shown): any
	for _, sound in shown.heard.playing() do
		if sound.SoundId == tracks.DRILL then
			return sound
		end
	end
	return nil
end

function tracks.land(shown: clients.Shown)
	Vars.control:playSector(Vars.content:sector("groundZero").sector)
	tracks.pass(shown, 1)
	assert.truthy(Vars.state:isGame())
end

-- How often a track's file was asked for, in all: once for each Sound that has it.
function tracks.made(shown: clients.Shown): { [string]: number }
	local out: { [string]: number } = {}
	for _, sound in shown.heard.made do
		local name = names[sound.SoundId]
		if name ~= nil then
			out[name] = (out[name] or 0) + 1
		end
	end
	return out
end

-- Seconds until a track plays that wasn't there before, and it.
function tracks.await(shown: clients.Shown, most: number): (number, string, any)
	for i = 0, most * 15 do
		local name, sound = tracks.track(shown)
		if name ~= nil then
			return i / 15, name, sound
		end
		tracks.pass(shown, 1 / 15)
	end
	error(`no music in {most} seconds`)
end

-- To the end of the track that plays. Frames this long are all the same to the game.
function tracks.finish(shown: clients.Shown)
	local name, sound = tracks.track(shown)
	tracks.pass(shown, math.floor((tracks.TRACKS :: any)[name :: string] - sound.TimePosition - 1), 1)
	assert.equal(tracks.track(shown), name)
	for _ = 1, 45 do
		tracks.pass(shown, 1 / 15)
		if tracks.track(shown) ~= name then
			return
		end
	end
	error(`{name} goes on`)
end

-- The loading screen's frames, and what is heard in each: the track and how loud it is. For `held` frames, once the music is there, nothing more
-- arrives of what the game loads: how long it takes on its own goes by the machine's speed.
function tracks.loading(shown: clients.Shown, held: number, each: (name: string?, volume: number) -> ())
	local waits = held
	for _ = 1, 1000 do
		shown.heard.pass(1 / 15)
		shown.frame(1, 1 / 15)
		if Vars.clientLoaded then
			return
		end
		local name, sound = tracks.track(shown)
		tracks.hear(shown.heard, 1 / 15)
		each(name, if sound ~= nil then sound.Volume else 0)
		if waits > 0 and Core.assets:isLoaded("music/launch.ogg") and Core.assets:isLoaded("music/menu.ogg") then
			waits -= 1
			Core.assets.update = if waits > 0
				then function(): boolean
					-- The launcher goes on for a tenth of a second by this clock.
					ahead += 1
					return false
				end
				else nil
		end
	end
	error("the game doesn't load")
end

return tracks
