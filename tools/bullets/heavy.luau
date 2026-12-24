--!strict
-- Rodustry: original file (GPL-3.0).
-- A fight with what the bench's `fight` has none of: large turrets with lasers, lightning, flak and artillery, force projectors, and
-- units with shields, point defense and beams. Nobody dies. For tools/bullets, and bench/pair by its name.
local Api = require("../../src/api")
local base = require("../../bench/base")
local Canvas = require("../../bench/Canvas")
local Rand = require("../../src/core/arc/math/Rand")
local Vars: any = require("../../src/core/Vars")

local WIDTH, HEIGHT = 150, 80
local TOUGH = 100000
local AMMO = {
	spectre = "graphite",
	ripple = "plastanium",
	cyclone = "plastanium",
	swarmer = "blast-compound",
	fuse = "titanium",
	salvo = "silicon",
	lancer = "",
	arc = "",
	meltdown = "",
	segment = "",
	["force-projector"] = "",
}
local BLOCKS = {
	"force-projector",
	"ripple",
	"cyclone",
	"arc",
	"swarmer",
	"fuse",
	"spectre",
	"lancer",
	"segment",
	"salvo",
	"meltdown",
	"force-projector",
	"ripple",
	"arc",
}
local ARMIES = {
	crux = {
		{ unit = "fortress", count = 16 },
		{ unit = "quasar", count = 16 },
		{ unit = "scepter", count = 5 },
		{ unit = "vela", count = 5 },
		{ unit = "spiroct", count = 8 },
		{ unit = "arkyid", count = 3 },
		{ unit = "zenith", count = 14 },
		{ unit = "horizon", count = 6 },
	},
	sharded = {
		{ unit = "quasar", count = 10 },
		{ unit = "fortress", count = 8 },
		{ unit = "zenith", count = 8 },
	},
}

local canvas: Canvas.Canvas

local function supply()
	for _, placed in canvas.blocks do
		local ammo = (AMMO :: any)[placed.block]
		if ammo ~= nil then
			local build = Vars.world:tile(placed.x, placed.y).build
			if build ~= nil then
				if ammo ~= "" then
					base.load(ammo)(build)
				end
				if build.power ~= nil then
					build.power.status = 1
				end
				if placed.block == "meltdown" then
					local liquid = Vars.content:liquid("cryofluid")
					build.liquids:add(liquid, build.block.liquidCapacity - build.liquids:get(liquid))
				end
			end
		end
	end
end

return table.freeze({
	about = "81 large units against 26, 48 large turrets, and 8 force projectors",
	seed = 2412,
	warm = 150,
	ticks = 150,

	start = function(seed: number): Api.World
		local rand = Rand.new(seed)
		canvas = Canvas.new(WIDTH, HEIGHT)
		canvas:put("sharded", "core-foundation", 6, 38)
		canvas:put("crux", "core-foundation", 140, 38)
		local put = 0
		for row = 0, 10 do
			for column = 0, 4 do
				local block = BLOCKS[put % #BLOCKS + 1]
				if canvas:put("sharded", block, 26 + column * 6, 7 + row * 6) then
					put += 1
				end
			end
		end
		for y = 4, 76, 8 do
			canvas:put("sharded", "power-node-large", 20, y, 0, base.link)
			canvas:put("sharded", "battery-large", 15, y, 0, base.charge)
			canvas:put("sharded", "battery-large", 11, y, 0, base.charge)
		end
		local tough = { unitHealthMultiplier = TOUGH, blockHealthMultiplier = TOUGH }
		local world = Api.createWorld({
			map = {
				width = WIDTH,
				height = HEIGHT,
				ground = { { x = 0, y = 0, x2 = WIDTH - 1, y2 = HEIGHT - 1, floor = "stone" } },
				blocks = canvas.blocks,
			},
			mode = "attack",
			rules = {
				waves = false,
				canGameOver = false,
				unitCap = 200,
				teams = { crux = tough, sharded = tough },
			},
			planets = { "serpulo" },
			seed = seed,
		})
		canvas:finish()
		supply()
		for _, team in { "crux", "sharded" } do
			local crux = team == "crux"
			for _, group in ARMIES[team] do
				local kind = Vars.content:unit(group.unit)
				for _ = 1, group.count do
					local x = if crux then 72 + rand:randomInt(20) else 58 + rand:randomInt(6)
					kind:spawn(
						base.teamOf(team),
						x * Vars.tilesize,
						(8 + rand:randomInt(HEIGHT - 16)) * Vars.tilesize
					)
				end
			end
		end
		return world
	end,

	stop = function(world: Api.World)
		world:close()
	end,

	standing = function(): number
		return canvas:standing()
	end,

	act = function(_world: Api.World, _tick: number)
		supply()
	end,
})
