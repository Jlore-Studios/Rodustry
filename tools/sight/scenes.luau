--!strict
-- Rodustry: original file (GPL-3.0).
-- The worlds that tools/sight looks at. Each has a map (src/api/World's), what is changed in the rules and the settings, and what happens in it:
-- run(eye, check), which calls check(what) wherever it is to be looked at.
local Vars = require("../../src/core/Vars") :: any
local Team = require("../../src/core/game/Team") :: any

export type Scene = {
	map: any,
	rules: { [string]: any }?,
	settings: { [string]: any }?,
	width: number?,
	height: number?,
	run: (eye: any, check: (what: string) -> ()) -> (),
}

local scenes: { [string]: Scene } = {}

-- Ground of one kind, with a core in a corner.
local function plain(width: number, height: number, floor: string?): any
	return {
		width = width,
		height = height,
		floor = floor or "stone",
		blocks = { { block = "core-shard", x = 3, y = 3 } } :: { any },
	}
end

local QUIET = { waveTimer = false, infiniteResources = false, canGameOver = false }

local function put(block: any, x: number, y: number, rotation: number?, team: any?): any
	if type(block) == "string" then
		block = Vars.content:block(block)
	end
	local tile = Vars.world:tile(x, y)
	tile:setBlock(block, team or Team.sharded, rotation or 0)
	return tile.build
end

type Placed = { block: any, x: number, y: number, build: any }

-- Lays blocks in rows, so many tiles wide and high to a page, pages to the right of each other from a tile on. Returns them by page.
local function shelves(
	blocks: { any },
	wide: number,
	high: number,
	from: number,
	rotation: (i: number) -> number,
	team: any
): { { Placed } }
	local pages: { { Placed } } = { {} }
	local x, y, row = 0, 0, 0
	for i, block in blocks do
		local size = block.size
		if x + size > wide then
			x, y, row = 0, y + row + 1, 0
		end
		if y + size > high then
			x, y, row = 0, 0, 0
			table.insert(pages, {})
		end
		local offset = (size - 1) // 2
		local atX, atY = from + (#pages - 1) * wide + x + offset, 10 + y + offset
		table.insert(
			pages[#pages],
			{ block = block, x = atX, y = atY, build = put(block, atX, atY, rotation(i), team) }
		)
		x += size + 1
		row = math.max(row, size)
	end
	return pages
end

local WIDE, HIGH = 48, 26

-- Blocks by what they are, in one row of pages.
local function gallery(wants: (block: any) -> boolean, team: any): (eye: any, check: (what: string) -> ()) -> ()
	return function(eye: any, check: (what: string) -> ())
		local blocks = {}
		for _, block in Vars.content:blocks() do
			if wants(block) then
				table.insert(blocks, block)
			end
		end
		table.sort(blocks, function(a, b)
			return if a.size ~= b.size then a.size < b.size else a.id < b.id
		end)
		local pages = shelves(blocks, WIDE, HIGH, 10, function(i: number): number
			return i % 4
		end, team)
		local function each(run: (placed: Placed) -> ())
			for _, page in pages do
				for _, placed in page do
					if placed.build ~= nil and placed.build:isValid() then
						run(placed)
					end
				end
			end
		end
		local function look(what: string)
			for n in pages do
				eye:look((10 + (n - 1) * WIDE + WIDE / 2) * 8, (10 + HIGH / 2) * 8, 4)
				eye:step(3)
				check(`{what} {n}`)
			end
		end
		look("new")
		each(function(placed)
			placed.build.health = placed.build.maxHealth * 0.4
		end)
		look("damaged")
		each(function(placed)
			local build, block = placed.build, placed.block
			if block.hasItems and build.items ~= nil then
				for _, item in Vars.content:items() do
					if build:acceptItem(build, item) or block.itemFilter ~= nil and block.itemFilter[item.id + 1] then
						build.items:set(item, math.max(1, math.min(block.itemCapacity, 10)))
					end
				end
			end
			if block.hasLiquids and build.liquids ~= nil then
				for _, liquid in Vars.content:liquids() do
					if build:acceptLiquid(build, liquid) then
						build.liquids:add(liquid, block.liquidCapacity * 0.7)
						break
					end
				end
			end
			if build.power ~= nil then
				build.power.status = 1
			end
		end)
		look("full")
		each(function(placed)
			placed.build.enabled = false
		end)
		look("switched off")
		each(function(placed)
			placed.build.enabled = true
			placed.build.health = placed.build.maxHealth
		end)
		look("whole again")
	end
end

local function isBuilding(block: any): boolean
	return block.update and block:hasBuilding() and not block:isHidden() and block.size < 10
end

scenes["blocks-serpulo"] = {
	map = plain(700, 60),
	rules = QUIET,
	run = gallery(function(block)
		return isBuilding(block) and block:isOnPlanet(require("../../src/core/content/Planets").serpulo)
	end, nil),
}

return scenes
