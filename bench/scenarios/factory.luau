--!strict
-- Rodustry: original file (GPL-3.0).
-- A base of a player's own that works at its best: 3,000 conveyors with items on all of them, 312 drills and 200 crafters. Three
-- cores with four mines each, and twenty halls in which a belt feeds crafters through routers and takes what they make away, through
-- sorters, gates, junctions and bridges. Every fourth hall's belt leads to a container that is full, so it stands still. Two halls have ducts.
local Api = require("../../src/api")
local base = require("../base")
local Canvas = require("../Canvas")
local Vars: any = require("../../src/core/Vars")

-- How large it is: the cores by their x, and the halls, so many in a row. The ducts are in the last rows.
export type Size = { about: string, width: number, height: number, cores: { number }, halls: number, across: number }
-- A hall is this wide, without the gap to the next, and this high with it.
local WIDE, HIGH = 48, 10
-- One that has nothing to do with the others' content: what its belt brings, and what it is made of.
type Hall =
	{ crafter: string, brings: { [string]: number }, belt: string, away: string, power: boolean?, slag: boolean? }
local HALLS: { Hall } = {
	{ crafter = "graphite-press", brings = { coal = 300 }, belt = "conveyor", away = "conveyor" },
	{
		crafter = "silicon-smelter",
		brings = { coal = 300, sand = 300 },
		belt = "titanium-conveyor",
		away = "titanium-conveyor",
		power = true,
	},
	{
		crafter = "kiln",
		brings = { lead = 300, sand = 300 },
		belt = "conveyor",
		away = "titanium-conveyor",
		power = true,
	},
	{ crafter = "pulverizer", brings = { scrap = 300 }, belt = "titanium-conveyor", away = "conveyor", power = true },
	{
		crafter = "silicon-smelter",
		brings = { coal = 300, sand = 300 },
		belt = "conveyor",
		away = "armored-conveyor",
		power = true,
	},
	{
		crafter = "separator",
		brings = { scrap = 300 },
		belt = "conveyor",
		away = "conveyor",
		power = true,
		slag = true,
	},
	{
		crafter = "pyratite-mixer",
		brings = { coal = 300, lead = 300, sand = 300 },
		belt = "titanium-conveyor",
		away = "titanium-conveyor",
		power = true,
	},
	{ crafter = "graphite-press", brings = { coal = 300 }, belt = "titanium-conveyor", away = "plastanium-conveyor" },
}

local canvas: Canvas.Canvas
local stores: { { x: number, y: number, brings: { [string]: number } } } = {}

-- What a belt's `i`th tile is, of those that take away what is made.
local function onTheWay(hall: number, i: number): string?
	local at = i + hall * 7
	return if at % 31 == 0
		then "junction"
		elseif at % 23 == 0 then "sorter"
		elseif at % 37 == 0 then "overflow-gate"
		else nil
end

-- One hall, whose lowest tile on the left is x, y.
local function hall(number: number, x: number, y: number)
	local plan = HALLS[number % #HALLS + 1]
	local team = "sharded"
	local blocked = number % 4 == 3
	-- something of what the belt brings, to fill the belts with
	local names = {}
	for name in plan.brings do
		table.insert(names, name)
	end
	table.sort(names)
	local laid = 0
	local function belt(block: string, bx: number, by: number, rotation: number)
		laid += 1
		canvas:put(team, block, bx, by, rotation, base.carry(names[laid % #names + 1]))
	end

	canvas:put(team, "container", x, y + 2, 0, base.stock(plan.brings))
	table.insert(stores, { x = x, y = y + 2, brings = plan.brings })
	canvas:put(team, "unloader", x + 2, y + 2)
	for i = 3, WIDE - 2 do
		if i % 9 == 5 then
			canvas:put(team, "router", x + i, y + 2)
			canvas:put(team, plan.crafter, x + i, y + 2 - Canvas.size(plan.crafter))
			canvas:put(team, plan.crafter, x + i, y + 3)
			if plan.slag then
				for _, at in { y, y + 3 } do
					canvas:put(team, "liquid-source", x + i + 2, at, 0, function(build: any)
						build:configured(nil, Vars.content:liquid("slag"))
					end)
				end
			end
		else
			belt(plan.belt, x + i, y + 2, 0)
		end
	end
	if plan.power then
		for _, at in { y, y + 3 } do
			canvas:put(team, "power-node-large", x + 19, at, 0, base.link)
			canvas:put(team, "power-source", x + 21, at)
		end
	end
	local last = x + WIDE - 1
	for i = 2, 4 do
		belt(plan.belt, last, y + i, 1)
	end
	-- Another line joins here, so that what takes all away is as full as a belt gets.
	canvas:put(team, "item-source", last + 1, y + 3, 0, base.unload(names[1]))
	-- Back to the left, up, and to the right again.
	local plastanium = plan.away == "plastanium-conveyor"
	-- Neither takes anything from a sorter or a bridge.
	local plain = plastanium or plan.away == "armored-conveyor"
	for row = 0, 1 do
		local left = row == 0
		for i = 0, WIDE - 5 do
			local bx = if left then last - i else x + 4 + i
			local turns = i == WIDE - 5 and left
			local block = if plain or i < 2 or i > WIDE - 9 then nil else onTheWay(number + row, i)
			if row == 1 and not plain and i >= 20 and i <= 22 then
				-- A bridge, over two tiles that others pass through.
				if i ~= 21 then
					canvas:put(
						team,
						"bridge-conveyor",
						bx,
						y + 6,
						0,
						if i == 20
							then function(build: any)
								build:configured(nil, Vars.world:tile(bx + 2, y + 6):pos())
							end
							else nil
					)
				end
			elseif block ~= nil then
				canvas:put(team, block, bx, y + 5 + row)
			elseif plastanium then
				canvas:put(team, plan.away, bx, y + 5 + row, if turns then 1 elseif left then 2 else 0)
			else
				belt(plan.away, bx, y + 5 + row, if turns then 1 elseif left then 2 else 0)
			end
		end
	end
	if blocked then
		-- full of all that comes
		canvas:put(team, "container", last + 1, y + 6, 0, function(build: any)
			for _, item in Vars.content:items() do
				build.items:set(item, build.block.itemCapacity)
			end
		end)
	else
		canvas:put(team, "item-void", last + 1, y + 6)
	end
end

-- A row of ducts, there and back, with routers and gates among them.
local function ducts(x: number, y: number)
	local team = "malis"
	canvas:put(team, "item-source", x, y, 0, base.unload("beryllium"))
	for row = 0, 1 do
		for i = 1, WIDE - 1 do
			local turns = i == WIDE - 1 and row == 0
			canvas:put(
				team,
				if turns or i < 3
					then "duct"
					elseif i % 11 == 5 then "duct-router"
					elseif i % 17 == 7 then "overflow-duct"
					elseif i % 13 == 3 then "armored-duct"
					else "duct",
				if row == 0 then x + i else x + WIDE - i,
				y + row,
				if turns then 1 elseif row == 0 then 0 else 2
			)
		end
	end
	canvas:put(team, "item-void", x, y + 1)
end

-- Draws the base, and says what world it stands in: createWorld's options. Its buildings are filled by canvas:finish() once they stand.
local function draw(size: Size, seed: number): any
	local WIDTH, HEIGHT = size.width, size.height
	canvas = Canvas.new(WIDTH, HEIGHT)
	table.clear(stores)
	local ground: { any } = { { x = 0, y = 0, x2 = WIDTH - 1, y2 = HEIGHT - 1, floor = "stone" } }
	for i, x in size.cores do
		canvas:put("sharded", "core-shard", x - 1, 39, 0)
		for rotation = 0, 3 do
			local ore = if (i + rotation) % 2 == 0 then "ore-copper" else "ore-lead"
			base.mine(canvas, "sharded", x, 40, rotation, 2, 28, function(ax, ay, bx, by)
				table.insert(ground, { x = ax, y = ay, x2 = bx, y2 = by, overlay = ore, floor = "stone" })
			end)
		end
	end
	for i = 0, size.halls - 1 do
		hall(i, 6 + i % size.across * 57, 78 + i // size.across * HIGH)
	end
	canvas:put("malis", "core-bastion", 10, HEIGHT - 15)
	for i = 0, 1 do
		ducts(20 + i * 57, HEIGHT - 20)
	end
	return {
		map = { width = WIDTH, height = HEIGHT, ground = ground, blocks = canvas.blocks },
		mode = "attack",
		rules = { waves = false, canGameOver = false, coreIncinerates = true },
		planets = { "serpulo", "erekir" },
		seed = seed,
	}
end

-- The scenario of this size, which `works` makes a larger one of.
local function of(size: Size): any
	return {
		about = size.about,
		seed = 2412,
		-- Belts are half full at first. After this they are as full as they get.
		warm = 240,
		ticks = 240,

		-- What start does in two steps, for a server that makes its world itself (tools/play/server).
		draw = function(seed: number): any
			return draw(size, seed)
		end,
		fill = function()
			canvas:finish()
		end,

		start = function(seed: number): Api.World
			local world = Api.createWorld(draw(size, seed))
			canvas:finish()
			return world
		end,

		stop = function(world: Api.World)
			world:close()
		end,

		standing = function(): number
			return canvas:standing()
		end,

		-- Before each tick. What the halls are fed from never runs out.
		act = function(_world: Api.World?, tick: number)
			if tick % 120 == 0 then
				for _, store in stores do
					local build = Vars.world:tile(store.x, store.y).build
					-- A base that fell may have lost it.
					if build == nil or build.items == nil then
						continue
					end
					for _, item in Vars.content:items() do
						local amount = store.brings[item.name]
						if amount ~= nil then
							build.items:set(item, amount)
						end
					end
				end
			end
		end,
	}
end

local factory = of({
	about = "240 by 200 tiles, 3,000 conveyors, 312 drills, 200 crafters",
	width = 240,
	height = 200,
	cores = { 40, 120, 200 },
	halls = 20,
	across = 4,
})
factory.of = of
return table.freeze(factory)
