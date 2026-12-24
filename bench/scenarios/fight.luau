--!strict
-- Rodustry: original file (GPL-3.0).
-- A big fight and next to nothing else: 90 of crux's units against 40 of sharded's and 36 turrets, on open ground with rock here
-- and there, and four players who shoot. Nobody dies, or the fight would be over before it is measured.
local Api = require("../../src/api")
local base = require("../base")
local Canvas = require("../Canvas")
local players = require("../players")
local Rand = require("../../src/core/arc/math/Rand")
local Vars: any = require("../../src/core/Vars")

local WIDTH, HEIGHT = 130, 70
-- So much more than usual does what fights here stand.
local TOUGH = 100000
local TURRETS = { "lancer", "scatter", "duo", "arc", "ripple", "hail", "wave", "cyclone", "salvo" }
local ARMIES = {
	crux = {
		{ unit = "dagger", count = 30 },
		{ unit = "mace", count = 10 },
		{ unit = "fortress", count = 6 },
		{ unit = "nova", count = 12 },
		{ unit = "atrax", count = 8 },
		{ unit = "flare", count = 12 },
		{ unit = "horizon", count = 6 },
		{ unit = "zenith", count = 6 },
	},
	sharded = {
		{ unit = "dagger", count = 20 },
		{ unit = "mace", count = 6 },
		{ unit = "nova", count = 8 },
		{ unit = "zenith", count = 6 },
	},
}

local canvas: Canvas.Canvas
local bots: { players.Bot } = {}

return table.freeze({
	about = "90 units against 40 and 36 turrets, 4 players",
	seed = 2412,
	-- They have to meet first.
	warm = 120,
	ticks = 180,

	start = function(seed: number): Api.World
		local rand = Rand.new(seed)
		canvas = Canvas.new(WIDTH, HEIGHT)
		canvas:put("sharded", "core-foundation", 6, 33, 0, base.stock({ copper = 2000, lead = 2000, silicon = 1000 }))
		canvas:put("crux", "core-foundation", 120, 33)
		for i = 0, 35 do
			base.turret(canvas, "sharded", TURRETS[i % #TURRETS + 1], 36 + i % 4 * 5, 9 + i // 4 * 6)
		end
		for y = 6, 62, 14 do
			canvas:put("sharded", "power-node-large", 33, y, 0, base.link)
			canvas:put("sharded", "battery", 32, y, 0, base.charge)
			canvas:put("sharded", "solar-panel-large", 29, y)
		end
		local blocks = {}
		for _ = 1, 120 do
			local x, y = 20 + rand:randomInt(90), rand:randomInt(HEIGHT - 1)
			if canvas:free(x, y, 1) then
				canvas:take(x, y)
				table.insert(blocks, { block = "stone-wall", x = x, y = y, team = "derelict" })
			end
		end
		table.move(canvas.blocks, 1, #canvas.blocks, #blocks + 1, blocks)

		local tough = { unitHealthMultiplier = TOUGH, blockHealthMultiplier = TOUGH }
		local world = Api.createWorld({
			map = {
				width = WIDTH,
				height = HEIGHT,
				ground = { { x = 0, y = 0, x2 = WIDTH - 1, y2 = HEIGHT - 1, floor = "stone" } },
				blocks = blocks,
			},
			mode = "attack",
			rules = { waves = false, canGameOver = false, unitCap = 100, teams = { crux = tough, sharded = tough } },
			planets = { "serpulo" },
			seed = seed,
		})
		canvas:finish()

		for _, team in { "crux", "sharded" } do
			local crux = team == "crux"
			for _, group in ARMIES[team] do
				local kind = Vars.content:unit(group.unit)
				for _ = 1, group.count do
					local x = if crux then 66 + rand:randomInt(16) else 56 + rand:randomInt(6)
					local unit =
						kind:spawn(base.teamOf(team), x * Vars.tilesize, (6 + rand:randomInt(58)) * Vars.tilesize)
					if not crux then
						base.send(unit, 62 * Vars.tilesize, (6 + rand:randomInt(58)) * Vars.tilesize)
					end
				end
			end
		end

		table.clear(bots)
		for i = 1, 4 do
			local id = `player {i}`
			players.join(world, id, "sharded")
			table.insert(bots, { id = id, x = 50 * Vars.tilesize, y = i * 14 * Vars.tilesize, shoots = true })
		end
		return world
	end,

	stop = function(world: Api.World)
		world:close()
	end,

	standing = function(): number
		return canvas:standing()
	end,

	act = function(world: Api.World, tick: number)
		players.act(world, bots, tick)
		if tick % 60 == 0 then
			base.reload(canvas)
		end
	end,
})
