--!strict
-- Rodustry: original file (GPL-3.0).
-- A large Serpulo map late in a game: 400 by 400 tiles, eleven bases of sharded's and five of crux's, each with a core,
-- mines, factories, power, walls and turrets, 316 units that attack, hold and mine, and four players.
local Api = require("../../src/api")
local base = require("../base")
local Canvas = require("../Canvas")
local players = require("../players")
local Rand = require("../../src/core/arc/math/Rand")
local Simplex = require("../../src/core/arc/util/noise/Simplex")
local Vars: any = require("../../src/core/Vars")

local SIZE = 400
-- From a base's middle to its wall, and the middles of the bases, by team.
local FAR = 22
local BASES: { { team: string, x: number, y: number } } = {
	{ team = "sharded", x = 40, y = 40 },
	{ team = "sharded", x = 40, y = 120 },
	{ team = "sharded", x = 40, y = 200 },
	{ team = "sharded", x = 40, y = 280 },
	{ team = "sharded", x = 40, y = 360 },
	{ team = "sharded", x = 110, y = 80 },
	{ team = "sharded", x = 110, y = 160 },
	{ team = "sharded", x = 110, y = 240 },
	{ team = "sharded", x = 110, y = 320 },
	{ team = "sharded", x = 180, y = 120 },
	{ team = "sharded", x = 180, y = 280 },
	{ team = "crux", x = 280, y = 120 },
	{ team = "crux", x = 280, y = 280 },
	{ team = "crux", x = 350, y = 60 },
	{ team = "crux", x = 350, y = 200 },
	{ team = "crux", x = 350, y = 340 },
}
local ORES = { "ore-copper", "ore-lead", "ore-titanium", "ore-coal" }
local TURRETS = { "duo", "duo", "hail", "lancer", "salvo", "ripple", "arc", "wave" }

-- What each base has round it, and where a team's units go.
local ARMIES: { [string]: { { unit: string, count: number, goes: boolean? } } } = {
	sharded = {
		{ unit = "dagger", count = 5, goes = true },
		{ unit = "mace", count = 2, goes = true },
		{ unit = "fortress", count = 1 },
		{ unit = "nova", count = 2 },
		{ unit = "flare", count = 2, goes = true },
		{ unit = "horizon", count = 1, goes = true },
		{ unit = "mono", count = 2 },
		{ unit = "poly", count = 1 },
	},
	crux = {
		{ unit = "dagger", count = 9 },
		{ unit = "mace", count = 5 },
		{ unit = "crawler", count = 5 },
		{ unit = "fortress", count = 2 },
		{ unit = "flare", count = 5 },
		{ unit = "zenith", count = 2 },
	},
}

-- A base round x, y.
local function build(canvas: Canvas.Canvas, ground: { any }, team: string, x: number, y: number, rand: Rand.Rand)
	canvas:put(team, "core-shard", x - 1, y - 1, 0, base.stock({ copper = 2000, lead = 2000, silicon = 1000 }))
	base.ring(canvas, team, x, y, FAR, TURRETS, rand)
	for rotation = 0, 3 do
		local ore = ORES[(rotation + rand:randomInt(3)) % #ORES + 1]
		base.mine(canvas, team, x, y, rotation, 2, 14, function(ax, ay, bx, by)
			table.insert(ground, { x = ax, y = ay, x2 = bx, y2 = by, overlay = ore, floor = "stone" })
		end)
	end
	base.power(canvas, team, x + 4, y + 4, 12)
	base.belts(canvas, team, x - 16, y + 4, 12, 8)
	base.smelters(canvas, team, x - 15, y - 16, 4, false)
	canvas:put(team, "ground-factory", x + 4, y - 7, 1, function(it: any)
		base.stock({ silicon = 40, lead = 40 })(it)
		base.make("dagger")(it)
	end)
	canvas:put(team, "air-factory", x + 8, y - 7, 1, function(it: any)
		base.stock({ silicon = 60 })(it)
		base.make("flare")(it)
	end)
	canvas:put(team, "power-node-large", x + 12, y - 7, 0, base.link)
	canvas:put(team, "force-projector", x + 4, y - 12)
	canvas:put(team, "mend-projector", x + 8, y - 10)
	canvas:put(team, "overdrive-projector", x + 11, y - 10)
	-- Water, pumped along a conduit to where it is drunk.
	table.insert(ground, { x = x + 4, y = y - 15, x2 = x + 9, y2 = y - 15, floor = "deep-water" })
	for i = 4, 9 do
		canvas:put(team, "mechanical-pump", x + i, y - 15)
		canvas:put(team, "conduit", x + i, y - 14, 0)
	end
	canvas:put(team, "conduit", x + 10, y - 14, 0)
	canvas:put(team, "cultivator", x + 11, y - 14)
end

-- The ground, a row at a time: noise picks floors, and rock where no base is.
local function lay(ground: { any }, blocks: { any }, canvas: Canvas.Canvas, seed: number)
	local function near(x: number, y: number): boolean
		for _, at in BASES do
			if math.abs(x - at.x) < FAR + 6 and math.abs(y - at.y) < FAR + 6 then
				return true
			end
		end
		return false
	end
	for y = 0, SIZE - 1 do
		local from, floor = 0, ""
		for x = 0, SIZE - 1 do
			local noise = Simplex.noise2d(seed, 3, 0.5, 1 / 40, x, y)
			local here = if noise < 0.4
				then "darksand"
				elseif noise < 0.5 then "stone"
				elseif noise < 0.6 then "grass"
				else "basalt"
			if here ~= floor then
				if x > 0 then
					table.insert(ground, { x = from, y = y, x2 = x - 1, y2 = y, floor = floor })
				end
				from, floor = x, here
			end
			if Simplex.noise2d(seed + 1, 3, 0.5, 1 / 30, x, y) > 0.66 and not near(x, y) then
				table.insert(blocks, { block = "stone-wall", x = x, y = y, team = "derelict" })
				canvas:take(x, y)
			end
		end
		table.insert(ground, { x = from, y = y, x2 = SIZE - 1, y2 = y, floor = floor })
	end
end

local canvas: Canvas.Canvas
local bots: { players.Bot } = {}

return table.freeze({
	about = "400 by 400 tiles, 16 bases, 316 units, 4 players",
	seed = 1217,
	-- Ticks before the first that counts, for the fields and the first fights to begin, and those that count.
	warm = 60,
	ticks = 240,

	start = function(seed: number): Api.World
		local rand = Rand.new(seed)
		canvas = Canvas.new(SIZE, SIZE)
		local ground, blocks = {}, {}
		lay(ground, blocks, canvas, seed)
		for _, at in BASES do
			build(canvas, ground, at.team, at.x, at.y, rand)
		end
		table.move(canvas.blocks, 1, #canvas.blocks, #blocks + 1, blocks)

		local world = Api.createWorld({
			map = { width = SIZE, height = SIZE, ground = ground, blocks = blocks },
			mode = "attack",
			rules = { waves = false, canGameOver = false, coreIncinerates = true },
			planets = { "serpulo" },
			seed = seed,
		})
		canvas:finish()

		for i, at in BASES do
			local team = base.teamOf(at.team)
			for _, group in ARMIES[at.team] do
				local kind = Vars.content:unit(group.unit)
				for _ = 1, group.count do
					-- Before the wall that faces the other side.
					local side = if at.team == "sharded" then 1 else -1
					local x = at.x + side * (FAR + 4 + rand:randomInt(8))
					local y = at.y + rand:randomInt(30) - 15
					local unit = kind:spawn(team, x * Vars.tilesize, y * Vars.tilesize)
					if group.goes then
						local to = BASES[#BASES - i % 5]
						base.send(unit, to.x * Vars.tilesize, to.y * Vars.tilesize)
					end
				end
			end
		end

		table.clear(bots)
		for i = 1, 4 do
			local at = BASES[i]
			local id = `player {i}`
			players.join(world, id, "sharded")
			local plans = {}
			for k = 0, 9 do
				table.insert(plans, { block = "copper-wall", x = at.x + 26, y = at.y - 10 + k * 2 })
			end
			table.insert(bots, {
				id = id,
				x = at.x * Vars.tilesize,
				y = at.y * Vars.tilesize,
				plans = plans,
				shoots = true,
			})
		end
		return world
	end,

	stop = function(world: Api.World)
		world:close()
	end,

	standing = function(): number
		return canvas:standing()
	end,

	-- Before each tick.
	act = function(world: Api.World, tick: number)
		players.act(world, bots, tick)
		if tick % 120 == 0 then
			base.reload(canvas)
		end
	end,
})
