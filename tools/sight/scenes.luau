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

-- What a unit can be like, one after another: set makes it so and undo takes it back.
type State = { name: string, set: (unit: any, i: number) -> (), undo: ((unit: any) -> ())? }
local STATES: { State } = {
	{ name = "standing", set = function() end },
	{
		name = "hit",
		set = function(unit, i)
			unit.hitTime = 1 - i % 4 / 5
		end,
		undo = function(unit)
			unit.hitTime = 0
		end,
	},
	{
		name = "healed",
		set = function(unit, i)
			unit.healTime = 1 - i % 4 / 5
		end,
		undo = function(unit)
			unit.healTime = 0
		end,
	},
	{
		name = "nearly dead",
		set = function(unit)
			unit.health = unit.maxHealth * 0.1
		end,
		undo = function(unit)
			unit.health = unit.maxHealth
		end,
	},
	{
		name = "shielded",
		set = function(unit)
			unit.shield, unit.shieldAlpha = 50, 1
		end,
		undo = function(unit)
			unit.shield, unit.shieldAlpha = 0, 0
		end,
	},
	{
		name = "with items",
		set = function(unit, i)
			unit.stack.item, unit.stack.amount = Vars.content:item(if i % 2 == 0 then "copper" else "thorium"), 3 + i
			unit.itemTime = 1
		end,
		undo = function(unit)
			unit.stack.amount, unit.itemTime = 0, 0
		end,
	},
	{
		name = "drowning",
		set = function(unit, i)
			unit.drownTime = 0.2 + i % 5 / 6
		end,
		undo = function(unit)
			unit.drownTime = 0
		end,
	},
	{
		name = "half risen",
		set = function(unit, i)
			unit.elevationWas = unit.elevation
			unit.elevation = 0.1 + i % 5 / 6
		end,
		undo = function(unit)
			unit.elevation = unit.elevationWas
		end,
	},
	{
		name = "turned",
		set = function(unit, i)
			unit.rotation = (i * 37 + 11) % 360
			if unit.baseRotation ~= nil then
				unit.baseRotation = (i * 53) % 360
			end
		end,
	},
	{
		name = "in midstep",
		set = function(unit, i)
			if unit.walkTime ~= nil then
				unit.walkTime = i * 3.7
			end
		end,
	},
	{
		name = "after a shot",
		set = function(unit, i)
			for _, mount in unit.mounts do
				mount.recoil, mount.heat, mount.warmup = 1 - i % 3 / 4, 1 - i % 4 / 5, 1
				mount.reload = mount.weapon.reload * 0.5
				mount.rotation = i * 13 % 60 - 30
			end
		end,
		undo = function(unit)
			for _, mount in unit.mounts do
				mount.recoil, mount.heat, mount.warmup, mount.reload, mount.rotation = 0, 0, 0, 0, 0
			end
		end,
	},
}

local EFFECTS = {
	"burning",
	"freezing",
	"wet",
	"melting",
	"shocked",
	"tarred",
	"overdrive",
	"overclock",
	"boss",
	"invincible",
	"electrified",
	"slow",
}
for _, name in EFFECTS do
	table.insert(STATES, {
		name = name,
		set = function(unit)
			unit:apply(Vars.content:getByName(require("../../src/core/ctype/ContentType").status, name), 600)
		end,
		undo = function(unit)
			unit:clearStatuses()
		end,
	})
end

-- Every kind of unit, so many of each in a heap, which stand still, in each state.
local function parade(
	wants: (kind: any) -> boolean,
	many: number,
	states: { State }
): (eye: any, check: (what: string) -> ()) -> ()
	return function(eye: any, check: (what: string) -> ())
		local units, pages = {}, 1
		local x, y, row = 0, 0, 0
		local wide, high = eye.options.width / 4, eye.options.height / 4
		for _, kind in Vars.content:units() do
			if not wants(kind) then
				continue
			end
			local size = math.max(
				16,
				kind.hitSize * 1.6 + 8,
				if kind.legCount ~= nil and kind.legLength ~= nil and kind.allowLegStep then kind.legLength * 1.6 else 0
			)
			local room = size + (if many > 1 then size * 0.8 else 0)
			if x + room > wide then
				x, y, row = 0, y + row, 0
			end
			if y + room > high then
				x, y, row = 0, 0, 0
				pages += 1
			end
			for i = 1, many do
				local off = if many > 1 then (i - 1) / (many - 1) - 0.5 else 0
				local unit = kind:create(Team.sharded)
				unit:set(
					80 + (pages - 1) * wide + x + room / 2 + off * size * 0.8,
					80 + y + room / 2 + (i * 7 % 5 / 5 - 0.4) * (if many > 1 then size * 0.8 else 0)
				)
				unit.rotation = 90
				unit:add()
				table.insert(units, unit)
			end
			x += room
			row = math.max(row, room)
		end
		eye:look(80 + wide / 2, 80 + high / 2, 4)
		eye:step(2)
		for _, state in states do
			for i, unit in units do
				state.set(unit, i)
			end
			for n = 1, pages do
				eye:look(80 + (n - 0.5) * wide, 80 + high / 2, 4)
				eye:frame(1)
				eye:frame(1)
				check(`{state.name} {n}`)
			end
			for _, unit in units do
				if state.undo ~= nil then
					state.undo(unit)
				end
			end
		end
	end
end

local function shown(kind: any): boolean
	return not kind.internal and not kind:isHidden()
end

-- In parts, which can be looked at side by side.
local PARTS = 4
for part = 1, PARTS do
	local states = {}
	for i, state in STATES do
		if i % PARTS == part % PARTS then
			table.insert(states, state)
		end
	end
	scenes[`units-alone-{part}`] = { map = plain(500, 60), rules = QUIET, run = parade(shown, 1, states) }
	-- Those that walk are drawn otherwise in a crowd (Pictures.join).
	scenes[`units-crowd-{part}`] = {
		map = plain(500, 60),
		rules = QUIET,
		run = parade(function(kind)
			return shown(kind)
				and (kind.allowLegStep or kind.legCount ~= nil and kind.legCount > 0 or kind.mechStride ~= nil)
				and (kind:create(Team.sharded).walkTime ~= nil or kind:create(Team.sharded).legs ~= nil)
		end, 7, states),
	}
end
scenes["units-crowd-all"] = { map = plain(500, 60), rules = QUIET, run = parade(shown, 7, { STATES[1] }) }

return scenes
