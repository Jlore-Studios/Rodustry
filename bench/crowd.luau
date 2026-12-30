--!strict
-- Rodustry: original file (GPL-3.0).
-- A fight of any size, for tools/crowds: units, turrets and players who shoot, on open ground with rock here and there. It isn't one of
-- the bench's own worlds, which have a baseline, but bench/pair takes it. The environment says how large it is:
--
--   UNITS=300    units, of all teams together
--   TURRETS=75   turrets, without it one for four units
--   PLAYERS=6    players, without it one for fifty units, 16 at most
--   TEAMS=2      2 is a late wave: a third of the units and all turrets are sharded's, the rest comes at them. More than 2 is a round of PvP:
--                each has a camp with its part of all, and its units go for the next camp
--   WARM=120     ticks before any is measured: with more, those who come have all come, and stand close
--   KINDS=       kinds of units, with commas between them, in place of a wave's usual mix
--   CROWD=       from so many units on they decide in every second update (Ranks.crowd), as a server with the option `crowd`
--   ROOM=70      tiles of ground for each unit. The same for all sizes, the crowd is larger and no denser; less makes it denser
--
-- Nobody dies, or the fight would be over before it is measured.
local process = require("@lune/process") :: any

local Api = require("../src/api")
local base = require("./base")
local Canvas = require("./Canvas")
local Groups: any = require("../src/core/gen/Groups")
local players = require("./players")
local Rand = require("../src/core/arc/math/Rand")
local Ranks: any = require("../src/core/entities/Ranks")
local Team = require("../src/core/game/Team") :: any
local Vars: any = require("../src/core/Vars")

-- So much more than usual does what fights here stand.
local TOUGH = 100000
local TURRETS = { "lancer", "scatter", "duo", "arc", "ripple", "hail", "wave", "cyclone", "salvo" }
-- Of thirty units, in the shares of the bench's `fight`.
local KINDS = {
	"dagger",
	"nova",
	"flare",
	"dagger",
	"mace",
	"atrax",
	"dagger",
	"zenith",
	"nova",
	"dagger",
	"horizon",
	"dagger",
	"mace",
	"fortress",
	"dagger",
	"nova",
	"flare",
	"dagger",
	"atrax",
	"dagger",
	"dagger",
	"mace",
	"flare",
	"nova",
	"dagger",
	"zenith",
	"dagger",
	"flare",
	"fortress",
	"dagger",
}
do
	local kinds = process.env.KINDS
	if kinds ~= nil and kinds ~= "" then
		KINDS = string.split(kinds, ",")
	end
end
-- From one turret to the next, in tiles.
local APART = 5

local function number(name: string, otherwise: number): number
	local text = process.env[name]
	if text == nil or text == "" then
		return otherwise
	end
	return (assert(tonumber(text), `{name} is a number`))
end

local UNITS = number("UNITS", 300)
local TURRET_COUNT = number("TURRETS", UNITS // 4)
local PLAYERS = number("PLAYERS", math.clamp(UNITS // 50, 1, 16))
local TEAMS = number("TEAMS", 2)
local ROOM = number("ROOM", 70)
local WARM = number("WARM", 120)
Ranks.crowd = number("CROWD", math.huge)
-- Of tools/crowds/client.txt: how far its camera is scrolled out, and how many frames it measures.
local ZOOM, FRAMES = number("CROWD_ZOOM", 1), number("CROWD_FRAMES", 120)

type Place = { x: number, y: number }
-- Where a team stands: its turrets, its units (a corner and a size), and where those go.
type Camp = { team: string, core: Place, units: number, from: Place, wide: number, high: number, to: Place? }

local canvas: Canvas.Canvas
local bots: { players.Bot } = {}
local camps: { Camp } = {}

-- Turrets on a grid around a place, the nearest first, with what gives them power.
local function arm(rand: Rand.Rand, team: string, count: number, at: Place, wide: number, high: number)
	local places: { { x: number, y: number, far: number } } = {}
	for x = 2, canvas.width - 5, APART do
		for y = 2, canvas.height - 5, APART do
			-- a rectangle's distance: as far as the block would have to grow to hold it
			local far = math.max(math.abs(x - at.x) / wide, math.abs(y - at.y) / high)
			table.insert(places, { x = x, y = y, far = far })
		end
	end
	table.sort(places, function(a, b)
		if a.far ~= b.far then
			return a.far < b.far
		end
		return if a.x == b.x then a.y < b.y else a.x < b.x
	end)
	local put = 0
	for i, place in places do
		if put == count then
			break
		end
		if i % 12 == 0 then
			-- in reach of the twelve around it, and of the next one
			canvas:put(team, "power-node-large", place.x, place.y, 0, base.link)
			canvas:put(team, "battery", place.x + 2, place.y, 0, base.charge)
			canvas:put(team, "battery", place.x + 2, place.y + 1, 0, base.charge)
		elseif base.turret(canvas, team, TURRETS[(put + rand:randomInt(1)) % #TURRETS + 1], place.x, place.y) then
			put += 1
		end
	end
	assert(put == count, `there is room for {put} turrets of {count}: a larger ROOM has more`)
end

local function twoTeams(rand: Rand.Rand): (number, number)
	local area = ROOM * UNITS
	local width = math.max(60, math.ceil(math.sqrt(area * 13 / 7)))
	local height = math.max(32, math.ceil(area / width))
	canvas = Canvas.new(width, height)
	local middle = height // 2
	local ours = UNITS // 3
	camps = {
		{
			team = "sharded",
			core = { x = 4, y = middle - 2 },
			units = ours,
			from = { x = width * 0.44, y = height * 0.08 },
			wide = width * 0.05,
			high = height * 0.84,
			to = { x = width * 0.48, y = middle },
		},
		{
			team = "crux",
			core = { x = width - 8, y = middle - 2 },
			units = UNITS - ours,
			from = { x = width * 0.51, y = height * 0.08 },
			wide = width * 0.13,
			high = height * 0.84,
		},
	}
	for _, camp in camps do
		canvas:put(camp.team, "core-foundation", camp.core.x, camp.core.y)
	end
	arm(rand, "sharded", TURRET_COUNT, { x = width * 0.35, y = middle }, 13, 60)
	return width, height
end

local function manyTeams(rand: Rand.Rand): (number, number)
	local side = math.ceil(math.sqrt(TEAMS))
	-- A camp has at least the ground that its core and its turrets need.
	local pitch = math.max(24, math.ceil(math.sqrt(ROOM * UNITS / TEAMS)))
	local width = side * pitch
	local height = math.ceil(TEAMS / side) * pitch
	canvas = Canvas.new(width, height)
	camps = {}
	for i = 0, TEAMS - 1 do
		local x, y = i % side * pitch + pitch // 2, i // side * pitch + pitch // 2
		-- The first is the player's own of a place with one team.
		local team = Team.all[i + 2].name
		canvas:put(team, "core-shard", x - 1, y - 1)
		table.insert(camps, {
			team = team,
			core = { x = x, y = y },
			units = UNITS // TEAMS + (if i < UNITS % TEAMS then 1 else 0),
			from = { x = x - pitch / 4, y = y - pitch / 4 },
			wide = pitch / 2,
			high = pitch / 2,
		})
	end
	for i, camp in camps do
		camp.to = camps[i % #camps + 1].core
		arm(
			rand,
			camp.team,
			TURRET_COUNT // TEAMS + (if i <= TURRET_COUNT % TEAMS then 1 else 0),
			{ x = camp.core.x - 2, y = camp.core.y - 2 },
			1,
			1
		)
	end
	return width, height
end

-- Lays it out, and says what world it stands in: createWorld's options.
local function draw(seed: number): any
	local rand = Rand.new(seed)
	local width, height
	if TEAMS == 2 then
		width, height = twoTeams(rand)
	else
		width, height = manyTeams(rand)
	end
	local blocks = {}
	for _ = 1, width * height // 75 do
		local x, y = rand:randomInt(width - 1), rand:randomInt(height - 1)
		if canvas:free(x, y, 1) then
			canvas:take(x, y)
			table.insert(blocks, { block = "stone-wall", x = x, y = y, team = "derelict" })
		end
	end
	table.move(canvas.blocks, 1, #canvas.blocks, #blocks + 1, blocks)
	local teams = {}
	for _, camp in camps do
		teams[camp.team] = { unitHealthMultiplier = TOUGH, blockHealthMultiplier = TOUGH }
	end
	return {
		map = {
			width = width,
			height = height,
			ground = { { x = 0, y = 0, x2 = width - 1, y2 = height - 1, floor = "stone" } },
			blocks = blocks,
		},
		mode = if TEAMS == 2 then "attack" else "pvp",
		rules = { waves = false, canGameOver = false, pvpAutoPause = false, unitCap = 1000, teams = teams },
		planets = { "serpulo" },
		seed = seed,
	}
end

-- Loads the turrets, and has the units come. Once the world stands.
local function fill(seed: number)
	canvas:finish()
	local rand = Rand.new(seed + 1)
	local size = Vars.tilesize
	for _, camp in camps do
		for i = 1, camp.units do
			local kind = Vars.content:unit(KINDS[(i - 1) % #KINDS + 1])
			local x = (camp.from.x + rand:randomInt(math.floor(camp.wide * 8)) / 8) * size
			local y = (camp.from.y + rand:randomInt(math.floor(camp.high * 8)) / 8) * size
			local unit = kind:spawn(base.teamOf(camp.team), x, y)
			local to = camp.to
			if to ~= nil then
				-- A front has as many places as there are units, and a camp one.
				local across = if TEAMS == 2 then camp.from.y + rand:randomInt(math.floor(camp.high)) else to.y
				base.send(unit, to.x * size, across * size)
			end
		end
	end
end

return table.freeze({
	about = `{UNITS} units, {TURRET_COUNT} turrets and {PLAYERS} players in {TEAMS} teams, {ROOM} tiles a unit`,
	seed = 2412,
	-- They have to meet first.
	warm = WARM,
	ticks = 120,

	-- What start does in two steps, for a server that makes its world itself (tools/play/server).
	draw = draw,
	fill = fill,

	start = function(seed: number): Api.World
		local world = Api.createWorld(draw(seed))
		fill(seed)
		table.clear(bots)
		for i = 1, PLAYERS do
			local id = `player {i}`
			local camp = if TEAMS == 2 then camps[1] else camps[(i - 1) % #camps + 1]
			players.join(world, id, camp.team)
			local x, y = camp.core.x, camp.core.y
			if TEAMS == 2 then
				-- along the turrets
				x, y = canvas.width * 0.38, canvas.height * (i - 0.5) / PLAYERS
			end
			table.insert(bots, { id = id, x = x * Vars.tilesize, y = y * Vars.tilesize, shoots = true })
		end
		return world
	end,

	stop = function(world: Api.World)
		world:close()
	end,

	standing = function(): number
		return canvas:standing()
	end,

	-- For a client that looks on: the unit's tile with the most others around it, as far as a view reaches, how often to scroll, and for how
	-- many frames.
	view = function(): (number, number, number, number)
		local wide, high = 24 * Vars.tilesize, 11 * Vars.tilesize
		local best, x, y = 0, 0, 0
		for _, unit in Groups.unit do
			local count = 0
			for _, other in Groups.unit do
				if math.abs(other.x - unit.x) < wide and math.abs(other.y - unit.y) < high then
					count += 1
				end
			end
			if count > best then
				best, x, y = count, unit.x, unit.y
			end
		end
		return x // Vars.tilesize, y // Vars.tilesize, ZOOM, FRAMES
	end,

	-- A place's own server has players of its own, and passes no world.
	act = function(world: Api.World?, tick: number)
		if world ~= nil then
			players.act(world, bots, tick)
		end
		if tick % 60 == 0 then
			base.reload(canvas)
		end
	end,
})
