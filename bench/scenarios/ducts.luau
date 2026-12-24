--!strict
-- Rodustry: original file (GPL-3.0).
-- A base of a player's own on Erekir: 3,000 ducts in 24 lines there and back, with duct routers, overflow and armored ducts among them.
-- Of each four lines one is as full as a duct gets, one is fed by a slow conveyor, as by a few drills, so that most of its ducts are empty,
-- one leads to a container that is full, so it stands still, and one hands its items from router to router at its end.
local Api = require("../../src/api")
local base = require("../base")
local Canvas = require("../Canvas")
local Vars: any = require("../../src/core/Vars")

local WIDTH, HEIGHT = 160, 140
local LONG = 62
local TEAM = "malis"

local canvas: Canvas.Canvas

-- One line, from x, y to the right and back above it, with a gap in which its routers and gates find nobody.
local function line(number: number, x: number, y: number)
	local what = number % 4
	canvas:put(TEAM, "item-source", x, y, 0, base.unload("beryllium"))
	canvas:put(TEAM, "duct", x + LONG, y + 1, 1)
	for row = 0, 1 do
		for i = 1, LONG do
			local turns = i == LONG and row == 0
			local at = i + number * 3
			local block = if turns
					or i < 4
					or (row == 1 and i > LONG - 6)
				then "duct"
				elseif at % 19 == 5 then "duct-router"
				elseif at % 29 == 7 then "overflow-duct"
				elseif at % 13 == 3 then "armored-duct"
				else "duct"
			if row == 0 and i == 1 and what == 1 then
				block = "conveyor"
			elseif row == 1 and what == 3 and i > LONG - 4 then
				block = "router"
			end
			canvas:put(
				TEAM,
				block,
				if row == 0 then x + i else x + LONG + 1 - i,
				y + row * 2,
				if turns then 1 elseif row == 0 then 0 else 2
			)
		end
	end
	if what == 2 then
		canvas:put(TEAM, "container", x - 1, y + 2, 0, function(build: any)
			for _, item in Vars.content:items() do
				build.items:set(item, build.block.itemCapacity)
			end
		end)
	else
		canvas:put(TEAM, "item-void", x, y + 2)
	end
end

return table.freeze({
	about = "160 by 140 tiles, 3,000 ducts",
	seed = 2512,
	-- The lines are empty at first. An item needs some 500 ticks for the whole of one.
	warm = 600,
	ticks = 240,

	start = function(seed: number): Api.World
		canvas = Canvas.new(WIDTH, HEIGHT)
		canvas:put(TEAM, "core-bastion", 80, 10)
		for i = 0, 23 do
			line(i, 8 + i % 2 * 74, 24 + i // 2 * 5)
		end
		local world = Api.createWorld({
			map = {
				width = WIDTH,
				height = HEIGHT,
				ground = { { x = 0, y = 0, x2 = WIDTH - 1, y2 = HEIGHT - 1, floor = "stone" } },
				blocks = canvas.blocks,
			},
			mode = "attack",
			rules = { waves = false, canGameOver = false, coreIncinerates = true },
			planets = { "erekir", "serpulo" },
			seed = seed,
		} :: any)
		canvas:finish()
		return world
	end,

	stop = function(world: Api.World)
		world:close()
	end,

	standing = function(): number
		return canvas:standing()
	end,

	act = function() end,
})
