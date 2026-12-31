--!strict
-- Rodustry: original file (GPL-3.0).
-- The worlds that tools/sight looks at. Each has a map (src/api/World's), what is changed in the rules and the settings, and what happens in it:
-- run(eye, check), which calls check(what) wherever it is to be looked at.
local Vars = require("../../src/core/Vars") :: any
local ContentType = require("../../src/core/ctype/ContentType") :: any
local Planets = require("../../src/core/content/Planets") :: any
local Team = require("../../src/core/game/Team") :: any

-- settles: how many frames the client has to show all, as many as it may need if not said. 1 is the next one.
export type Check = (what: string, settles: number?) -> ()
export type Scene = {
	map: any?,
	rules: { [string]: any }?,
	settings: { [string]: any }?,
	width: number?,
	height: number?,
	-- Those that fight in busyworld's own map.
	units: number?,
	-- How long a frame takes, and whether what is drawn into images is left out (Eye). Then only counts are told.
	seconds: number?,
	blank: boolean?,
	run: (eye: any, check: Check) -> (),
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
local function gallery(wants: (block: any) -> boolean, team: any): (eye: any, check: Check) -> ()
	return function(eye: any, check: Check)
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
			unit:apply(Vars.content:getByName(ContentType.status, name), 600)
		end,
		undo = function(unit)
			unit:clearStatuses()
		end,
	})
end

-- Every kind of unit, so many of each in a heap, which stand still, in each state.
local function parade(wants: (kind: any) -> boolean, many: number, states: { State }): (eye: any, check: Check) -> ()
	return function(eye: any, check: Check)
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
		if many > 1 then
			-- Until each type that can has its sheets (WORTH in src/view/Bodies and Strides).
			for n = 1, pages do
				eye:look(80 + (n - 0.5) * wide, 80 + high / 2, 4)
				for _ = 1, 30 do
					eye:frame(1)
				end
			end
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

scenes["blocks-erekir"] = {
	map = plain(700, 60),
	rules = QUIET,
	run = gallery(function(block)
		return isBuilding(block) and block:isOnPlanet(Planets.erekir)
	end, nil),
}
-- Another team's, for whom a client has other sheets.
scenes["blocks-crux"] = {
	map = plain(700, 60),
	rules = QUIET,
	run = gallery(function(block)
		return isBuilding(block)
	end, Team.crux),
}

-- What the renderer keeps lists of (BlockRenderer.cacheChunk), side by side as in a base, by turns of two teams. Once it has stood it is images
-- (Plates). Then some of it goes, comes and is another, each time looked at in the very next frame.
scenes["stands"] = {
	map = plain(120, 60),
	rules = QUIET,
	run = function(eye: any, check: Check)
		local placed: { any } = {}
		local x, y, high, count = 10, 10, 0, 0
		for _, block in Vars.content:blocks() do
			if not block.drawCached or not block:hasBuilding() or block:isHidden() or block.size > 4 then
				continue
			end
			local size, offset = block.size, (block.size - 1) // 2
			local across, up = math.max(6 // size, 1), math.max(3 // size, 1)
			if x + across * size > 100 then
				x, y, high = 10, y + high, 0
			end
			if y + up * size > 50 then
				break
			end
			local team = if count % 2 == 0 then Team.sharded else Team.crux
			for i = 0, across - 1 do
				for j = 0, up - 1 do
					local atX, atY = x + i * size + offset, y + j * size + offset
					table.insert(
						placed,
						{ block = block, x = atX, y = atY, build = put(block, atX, atY, (i + j) % 4, team) }
					)
				end
			end
			x += across * size
			high = math.max(high, up * size)
			count += 1
		end
		local function each(from: number, run: (one: any) -> ())
			for n = from, #placed, 17 do
				if placed[n].build ~= nil and placed[n].build:isValid() then
					run(placed[n])
				end
			end
		end
		local function changes(what: string)
			eye:step(60)
			check(`{what}, all`)
			each(3, function(one)
				one.build.health = one.build.maxHealth * 0.3
			end)
			eye:step(1)
			check(`{what}, damaged`, 1)
			each(5, function(one)
				Vars.world:tile(one.x, one.y):setBlock(Vars.content:block("air"))
				one.build = nil
			end)
			eye:step(1)
			check(`{what}, gone`, 1)
			each(8, function(one)
				one.build =
					put(one.block, one.x, one.y, 1, if one.build.team == Team.crux then Team.sharded else Team.crux)
			end)
			eye:step(1)
			check(`{what}, another team's`, 1)
			for n = 5, #placed, 17 do
				local one = placed[n]
				one.build = put(one.block, one.x, one.y, 2, Team.sharded)
			end
			eye:step(1)
			check(`{what}, back`, 1)
		end
		eye:look(35 * 8, 24 * 8, 4)
		changes("near")
		-- With 2 or 1 pixels to a unit each would lie on the border between two of an image's, and which of them it shows is chance.
		eye:look(55 * 8, 28 * 8, 3)
		changes("farther")
		eye:look(55 * 8, 28 * 8, 1.5)
		changes("far")
		eye:step(60)
		check("in the end")
	end,
}

-- What stands still, and what is only ground: walls, boulders, floors, ores.
scenes["ground"] = {
	map = plain(500, 60),
	rules = QUIET,
	run = function(eye: any, check: Check)
		local floors, walls, tall, boulders, overlays = {}, {}, {}, {}, {}
		for _, block in Vars.content:blocks() do
			if block:isAir() or block.name == "spawn" or block.name == "empty" then
				continue
			elseif block:isOverlay() then
				table.insert(overlays, block)
			elseif block:isFloor() then
				table.insert(floors, block)
			elseif block:isStatic() then
				table.insert(walls, block)
			elseif block.breakable and block.alwaysReplace then
				table.insert(boulders, block)
			elseif not block:hasBuilding() and block.name ~= "" and not block.update then
				table.insert(tall, block)
			end
		end
		-- Each floor in a square of its own, beside the last one's.
		local function square(i: number): (number, number)
			return 10 + (i - 1) // 4 * 6, 10 + (i - 1) % 4 * 6
		end
		for i, floor in floors do
			local x, y = square(i)
			for dx = 0, 5 do
				for dy = 0, 5 do
					local tile = Vars.world:tile(x + dx, y + dy)
					-- A vent is three by three tiles, and maps have none that lie over each other.
					local own = floor.checkAdjacent == nil or dx < 3 and dy < 3
					tile:setFloor(if own then floor else floor.parent:asFloor())
					if dx >= 3 and dx < 5 and dy >= 1 and dy < 4 and #overlays > 0 then
						tile:setOverlay(overlays[i % #overlays + 1])
					end
				end
			end
			if #boulders > 0 then
				Vars.world:tile(x + 1, y + 1):setBlock(boulders[i % #boulders + 1])
			end
		end
		for i, wall in walls do
			local x, y = square(i)
			for dx = 0, 2 do
				for dy = 0, 2 do
					Vars.world:tile(x + dx, y + dy + 26):setBlock(wall)
				end
			end
		end
		for i, block in tall do
			put(block, 12 + i * 5, 40, 0, Team.derelict)
		end
		Vars.world:addDarkness(Vars.world.tiles)
		require("../../src/core/arc/Events").fire(require("../../src/core/game/EventType").WorldLoadEvent.new() :: any)
		local count = math.ceil(math.max(#floors, #walls) / 4 * 6 / 48)
		for _, y in { 20, 38 } do
			for n = 1, count do
				eye:look((10 + (n - 0.5) * 48) * 8, y * 8, 4)
				eye:step(2)
				check(`{y} {n}`)
			end
		end
	end,
}

-- Every block half built and half taken away.
local function building(from: number, to: number): Scene
	return {
		map = plain(700, 60),
		rules = QUIET,
		run = function(eye: any, check: Check)
			local ConstructBlock = require("../../src/core/world/blocks/ConstructBlock") :: any
			local pages, x, y, row, n = 1, 0, 0, 0, 0
			local builds = {}
			for _, block in Vars.content:blocks() do
				if not block:isVisible() or not block:canBeBuilt() or block.size > 9 then
					continue
				end
				n += 1
				if n < from or n >= to then
					continue
				end
				if x + block.size > WIDE then
					x, y, row = 0, y + row + 1, 0
				end
				if y + block.size > HIGH then
					x, y, row = 0, 0, 0
					pages += 1
				end
				local offset = (block.size - 1) // 2
				local build = put(
					ConstructBlock.get(block.size),
					10 + (pages - 1) * WIDE + x + offset,
					10 + y + offset,
					n % 4,
					if n % 3 == 0 then Team.crux else Team.sharded
				)
				if n % 2 == 0 then
					build:setConstruct(Vars.content:block("air"), block)
				else
					build:setDeconstruct(block)
				end
				table.insert(builds, build)
				x += block.size + 1
				row = math.max(row, block.size)
			end
			for _, progress in { 0.05, 0.4, 0.85 } do
				for i, build in builds do
					build.progressField = math.min(1, progress + i % 7 / 60)
					build.lastBuilder = nil
				end
				for page = 1, pages do
					eye:look((10 + (page - 0.5) * WIDE) * 8, (10 + HIGH / 2) * 8, 4)
					eye:step(2)
					check(`{progress} {page}`)
				end
			end
		end,
	}
end
scenes["built-1"], scenes["built-2"] = building(1, 160), building(160, 1000)

-- What carries things, with things on it, in loops and turns, through all rotations.
scenes["belts"] = {
	map = plain(120, 60),
	rules = QUIET,
	run = function(eye: any, check: Check)
		local kinds = {
			"conveyor",
			"titanium-conveyor",
			"armored-conveyor",
			"plastanium-conveyor",
			"duct",
			"armored-duct",
			"surge-conveyor",
			"conduit",
			"pulse-conduit",
			"plated-conduit",
			"reinforced-conduit",
		}
		local all = {}
		for i, name in kinds do
			local x, y = 8 + (i - 1) % 6 * 8, 8 + (i - 1) // 6 * 12
			-- A ring of six by six, with a way in and one that ends.
			for n = 0, 4 do
				table.insert(all, put(name, x + n, y, 0))
				table.insert(all, put(name, x + 5, y + n, 1))
				table.insert(all, put(name, x + 5 - n, y + 5, 2))
				table.insert(all, put(name, x, y + 5 - n, 3))
			end
			table.insert(all, put(name, x + 2, y + 2, 3))
			table.insert(all, put(name, x + 2, y + 1, 3))
			table.insert(all, put(name, x + 3, y + 6, 1))
			table.insert(all, put(name, x + 3, y + 7, 1))
		end
		for i, name in
			{ "junction", "router", "sorter", "inverted-sorter", "overflow-gate", "underflow-gate", "distributor" }
		do
			put("conveyor", 58, 6 + i * 4, 0)
			put(name, 59, 6 + i * 4)
			put("conveyor", 61, 6 + i * 4, 0)
			put("conveyor", 59, 8 + i * 4, 1)
			put("conveyor", 59, 5 + i * 4, 1)
		end
		eye:look(34 * 8, 21 * 8, 4)
		eye:step(2)
		check("empty")
		local items, liquids = Vars.content:items(), Vars.content:liquids()
		local fed = 0
		local function feed()
			for i, build in all do
				if build:isValid() then
					local item = items:get(i % 16)
					if build.items ~= nil and build:acceptItem(build, item) then
						build:handleItem(build, item)
						fed += 1
					end
					if build.liquids ~= nil and i % 25 < 12 then
						local liquid = liquids:get((i // 24) % 4)
						if not liquid.gas then
							build.liquids:clear()
							build.liquids:add(liquid, build.block.liquidCapacity * 0.6)
						end
					end
				end
			end
		end
		for n = 1, 4 do
			feed()
			eye:step(n * 7)
			check(`with things {n}`)
		end
		eye:step(60)
		check("a second later")
		eye:look(62 * 8, 21 * 8, 4)
		eye:step(3)
		check("junctions")
		-- Some of it is gone, and what was beside it joins otherwise.
		eye:look(34 * 8, 21 * 8, 4)
		for i, build in all do
			if i % 9 == 0 and build:isValid() then
				build.tile:setBlock(Vars.content:block("air"))
			end
		end
		eye:step(2)
		check("with gaps")
		-- And turned.
		for i, build in all do
			if i % 7 == 0 and build:isValid() then
				build.rotation = (build.rotation + 1) % 4
				build:updateProximity()
			end
		end
		eye:step(2)
		check("turned")
	end,
}

-- Full belts from as far above as a player gets, where two or three items are one sprite (src/view/Rows).
scenes["belts-far"] = {
	map = plain(120, 60),
	rules = QUIET,
	run = function(eye: any, check: Check)
		local items = Vars.content:items()
		-- Lines of 12 that lead nowhere, in each rotation, of one item each or of up to three in turns.
		local all = {}
		for i = 0, 47 do
			local rotation = i % 4
			local x, y = 14 + i // 4 % 6 * 15, 12 + i // 24 * 20
			local name = if i % 3 == 0 then "conveyor" else "titanium-conveyor"
			for n = 0, 11 do
				local on = if rotation < 2 then n else 11 - n
				local side = i % 4 // 2 * 2
				table.insert(all, {
					build = if rotation % 2 == 0
						then put(name, x + on, y + side, rotation)
						else put(name, x + 1 + side, y + 5 + on, rotation),
					line = i,
					ends = n == 11,
				})
			end
		end
		local fed = 0
		local function feed(ticks: number)
			for _ = 1, ticks do
				for _, belt in all do
					local item = items:get((belt.line + fed % (1 + belt.line % 3)) % 16)
					if belt.build:acceptItem(belt.build, item) then
						belt.build:handleItem(belt.build, item)
						fed += 1
					end
				end
				eye:step(1)
			end
		end
		eye:look(55 * 8, 28 * 8, 1.5)
		feed(60)
		check("items, and a while later rows")
		feed(240)
		check("rows")
		-- Something takes from the end of every other line, so it runs, and three items go on as one.
		local ends = {}
		for _, belt in all do
			if belt.line % 2 == 0 and belt.ends then
				table.insert(ends, belt.build)
			end
		end
		local function drain()
			for _, build in ends do
				if build.len > 0 then
					build:removeStack(build.ids[build.len], 1)
				end
			end
		end
		for _ = 1, 3 do
			drain()
			feed(3)
		end
		check("they run")
		eye:look(70 * 8, 24 * 8, 1.7)
		feed(2)
		check("from elsewhere")
		eye:look(55 * 8, 28 * 8, 3)
		feed(8)
		check("some are items again")
		feed(40)
		check("from near")
	end,
}

scenes["power"] = {
	map = plain(120, 60),
	rules = QUIET,
	run = function(eye: any, check: Check)
		local nodes = {}
		for i, name in { "power-node", "power-node-large", "surge-tower", "beam-node", "beam-tower", "beam-link" } do
			for n = 0, 3 do
				table.insert(nodes, put(name, 10 + i * 6 - 5, 10 + n * 6))
			end
		end
		put("battery", 12, 32)
		put("diode", 14, 32)
		put("battery-large", 17, 32)
		put("combustion-generator", 21, 32)
		put("illuminator", 25, 32)
		put("mender", 28, 32)
		put("bridge-conveyor", 32, 32)
		put("bridge-conveyor", 35, 32)
		put("phase-conveyor", 38, 32)
		put("phase-conveyor", 38, 26)
		put("bridge-conduit", 41, 32)
		put("bridge-conduit", 41, 29)
		put("mass-driver", 46, 31)
		put("mass-driver", 46, 15)
		put("duct-bridge", 50, 32, 3)
		put("duct-bridge", 50, 29, 3)
		for _, pair in { { 32, 32, 35, 32 }, { 38, 32, 38, 26 }, { 41, 32, 41, 29 }, { 46, 31, 46, 15 } } do
			local from, to = Vars.world:build(pair[1], pair[2]), Vars.world:build(pair[3], pair[4])
			from:configureAny(to:pos())
		end
		for i, node in nodes do
			local other = nodes[i + 1]
			if other ~= nil and i % 4 ~= 0 and node.block.laserRange ~= nil and node.block.maxNodes ~= nil then
				node:configureAny(other:pos())
			end
		end
		eye:look(32 * 8, 21 * 8, 4)
		eye:step(3)
		check("without power")
		local function status(to: number)
			for _, tile in Vars.world.tiles do
				local build = tile.build
				if build ~= nil and build.power ~= nil then
					build.power.status = to
					if build.power.graph ~= nil then
						build.power.graph.satisfaction = to
					end
				end
			end
		end
		for _, to in { 0.3, 1, 0 } do
			status(to)
			eye:frame(1)
			check(`at {to}`)
		end
		eye:step(40)
		check("later")
		nodes[2].tile:setBlock(Vars.content:block("air"))
		nodes[14].tile:setBlock(Vars.content:block("air"))
		eye:step(2)
		check("two gone")
	end,
}

-- Vents, each one sprite of three by three tiles, across the borders of the squares that the floor is kept in.
scenes["vents"] = {
	map = plain(96, 60),
	rules = QUIET,
	run = function(eye: any, check: Check)
		local names = { "rhyolite-vent", "carbon-vent", "arkyic-vent", "yellow-stone-vent", "red-stone-vent" }
		for i, name in names do
			local vent = Vars.content:block(name)
			for _, at in { { 12 + i * 5, 28 + i % 3 }, { 28 + i % 3, 6 + i * 5 }, { 40 + i * 4, 16 } } do
				local x, y = at[1], at[2]
				for dx = -2, 2 do
					for dy = -2, 2 do
						local inside = math.abs(dx) < 2 and math.abs(dy) < 2
						Vars.world:tile(x + dx, y + dy):setFloor(if inside then vent else vent.parent)
					end
				end
			end
		end
		-- Trees, which are wider than their tile, on the borders and beside each other.
		for i = 0, 7 do
			local tree = Vars.content:block(if i % 2 == 0 then "pine" else "spore-pine")
			for _, at in { { 29 + i % 2, 40 + i }, { 40 + i, 29 + i % 2 }, { 50 + i * 3, 30 }, { 59, 34 + i * 2 } } do
				Vars.world:tile(at[1], at[2]):setBlock(tree)
			end
		end
		require("../../src/core/arc/Events").fire(require("../../src/core/game/EventType").WorldLoadEvent.new() :: any)
		eye:look(36 * 8, 24 * 8, 4)
		eye:step(2)
		check("across the borders")
	end,
}

-- Every bullet that a turret or a unit shoots, as it flies and as it ends.
scenes["bullets"] = {
	map = plain(300, 60),
	rules = QUIET,
	run = function(eye: any, check: Check)
		local types, seen = {}, {}
		local function add(bullet: any)
			while bullet ~= nil and not seen[bullet] do
				seen[bullet] = true
				table.insert(types, bullet)
				bullet = bullet.fragBullet
			end
		end
		for _, block in Vars.content:blocks() do
			if block.shootType ~= nil then
				add(block.shootType)
			end
			if type(block.ammoTypes) == "table" then
				for _, content in Vars.content:items() do
					if block.ammoTypes.get ~= nil then
						add(block.ammoTypes:get(content))
					end
				end
				for _, content in Vars.content:liquids() do
					if block.ammoTypes.get ~= nil then
						add(block.ammoTypes:get(content))
					end
				end
			end
		end
		for _, kind in Vars.content:units() do
			for _, weapon in kind.weapons do
				add(weapon.bullet)
			end
		end
		local owner = Vars.content:unit("dagger"):create(Team.sharded)
		owner:set(40, 40)
		local PAGE = 60
		for page = 0, (#types - 1) // PAGE do
			for i = 1, PAGE do
				local bullet = types[page * PAGE + i]
				if bullet ~= nil then
					local x = 100 + page * 400 + (i - 1) % 10 * 40 + 20
					bullet:create(owner, Team.sharded, x, 90 + (i - 1) // 10 * 35 + 20, i * 47 % 360, -1, 0.3, 1, nil)
				end
			end
			eye:look(300 + page * 400, 190, 4)
			for n, ticks in { 1, 6, 20 } do
				eye:step(ticks)
				check(`page {page + 1}, {n}`)
			end
		end
	end,
}

-- Every effect that needs nothing to go with it, at some moments of its life.
local function effects(part: number, parts: number): Scene
	return {
		map = plain(120, 60),
		rules = QUIET,
		run = function(eye: any, check: Check)
			local Effect = require("../../src/core/entities/Effect") :: any
			local Color = require("../../src/core/arc/graphics/Color") :: any
			local Core = require("../../src/core/arc/Core") :: any
			local Groups = require("../../src/core/gen/Groups") :: any
			local DrawList = require("../../src/view/DrawList") :: any
			local able = {}
			local was, try = Core.batch, DrawList.new()
			Core.batch = try
			for i, effect in Effect.all do
				if i % parts == part - 1 then
					try:begin()
					local ok = pcall(function()
						effect:render(1, Color.white, effect.lifetime * 0.4, effect.lifetime, 0, 0, 0, nil)
					end)
					if ok and try.count > 0 then
						table.insert(able, effect)
					end
				end
			end
			Core.batch = was
			local PAGE = 60
			eye:look(300, 190, 4)
			for page = 0, (#able - 1) // PAGE do
				for _, moment in { 0.1, 0.45, 0.8 } do
					Groups.effect:clear()
					for i = 1, PAGE do
						local effect = able[page * PAGE + i]
						if effect ~= nil then
							effect:add(
								100 + (i - 1) % 10 * 40 + 20,
								90 + (i - 1) // 10 * 35 + 20,
								i * 31,
								Color.valueOf("ffa166"),
								nil
							)
						end
					end
					for _, entity in Groups.effect do
						entity.time = entity.lifetime * moment
					end
					eye:frame(1)
					check(`page {page + 1} at {moment}`)
				end
			end
			Groups.effect:clear()
		end,
	}
end
for part = 1, 3 do
	scenes[`effects-{part}`] = effects(part, 3)
end

-- A small base with units of two teams, for what lies over all of it.
local function base(): any
	local map = plain(120, 60)
	map.ground = {
		{ x = 0, y = 0, x2 = 119, y2 = 9, floor = "deep-water" },
		{ x = 0, y = 10, x2 = 119, y2 = 13, floor = "shallow-water" },
		{ x = 50, y = 20, x2 = 60, y2 = 30, floor = "tar" },
		{ x = 62, y = 20, x2 = 70, y2 = 30, floor = "molten-slag" },
		{ x = 72, y = 20, x2 = 80, y2 = 30, floor = "pooled-cryofluid" },
	}
	for x = 20, 44 do
		table.insert(map.blocks, { block = "conveyor", x = x, y = 24, rotation = 0 })
	end
	for i, name in { "duo", "hail", "lancer", "illuminator", "silicon-smelter", "solar-panel", "power-node", "mender" } do
		table.insert(map.blocks, { block = name, x = 20 + i * 3, y = 28 })
		table.insert(map.blocks, { block = name, x = 60 + i * 3, y = 40, team = "crux" })
	end
	return map
end

local function troops(): { any }
	local units = {}
	for i, name in { "dagger", "flare", "nova", "mono", "atrax", "risso", "zenith", "poly", "mega", "bryde" } do
		local naval = name == "risso" or name == "bryde"
		for side, team in { Team.sharded, Team.crux } do
			local unit = Vars.content:unit(name):create(team)
			unit:set((22 + i * 4 + side * 2) * 8, if naval then 40 else (30 + side * 5) * 8)
			unit.rotation = i * 40
			unit:add()
			table.insert(units, unit)
		end
	end
	return units
end

scenes["weather"] = {
	map = base(),
	rules = QUIET,
	run = function(eye: any, check: Check)
		troops()
		eye:look(45 * 8, 26 * 8, 4)
		eye:step(5)
		check("none")
		for _, weather in Vars.content:getBy(ContentType.weather) do
			local entity = weather:create(1, 6000)
			for _, opacity in { 0.3, 1 } do
				entity.opacity = opacity
				eye:frame(1)
				check(`{weather.name} {opacity}`)
			end
			eye:look(47 * 8, 27 * 8, 2)
			eye:step(2)
			check(`{weather.name} from afar`)
			eye:look(45 * 8, 26 * 8, 4)
			entity:remove()
		end
		eye:step(2)
		check("none again")
	end,
}

for name, ambient in { dusk = { 0.1, 0.1, 0.2, 0.5 }, night = { 0.01, 0.01, 0.04, 0.99 } } do
	scenes[`light-{name}`] = {
		map = base(),
		rules = { waveTimer = false, canGameOver = false, lighting = true },
		run = function(eye: any, check: Check)
			Vars.state.rules.ambientLight:set(ambient[1], ambient[2], ambient[3], ambient[4])
			local units = troops()
			eye:look(45 * 8, 26 * 8, 4)
			eye:step(5)
			check("still")
			for i, unit in units do
				unit.rotation += 60
				unit:set(unit.x + i, unit.y)
			end
			eye:step(3)
			check("units went on")
			eye:look(60 * 8, 34 * 8, 2.3)
			eye:step(1)
			check("elsewhere, smaller")
			Vars.state.rules.lighting = false
			eye:step(1)
			check("without light")
			Vars.state.rules.lighting = true
			eye:step(1)
			check("with it again")
		end,
	}
end

for _, static in { true, false } do
	scenes[if static then "fog-static" else "fog"] = {
		map = base(),
		rules = { waveTimer = false, canGameOver = false, fog = true, staticFog = static },
		run = function(eye: any, check: Check)
			local units = troops()
			eye:look(45 * 8, 26 * 8, 4)
			eye:step(40)
			check("begun")
			for _, unit in units do
				if unit.team == Team.sharded then
					unit:set(unit.x + 100, unit.y + 30)
				end
			end
			eye:step(60)
			check("units went on")
			eye:look(75 * 8, 34 * 8, 2.3)
			eye:step(8)
			check("elsewhere, smaller")
		end,
	}
end

scenes["fires"] = {
	map = base(),
	rules = QUIET,
	run = function(eye: any, check: Check)
		local Fires = require("../../src/core/entities/Fires") :: any
		local Puddles = require("../../src/core/entities/Puddles") :: any
		for i = 0, 9 do
			Fires.create(Vars.world:tile(22 + i * 2, 24 + i % 5))
			for n, liquid in { "water", "oil", "slag", "cryofluid", "neoplasm" } do
				Puddles.deposit(
					Vars.world:tile(20 + i * 3 + n % 2, 30 + n * 2),
					Vars.content:liquid(liquid),
					10 + i * 7
				)
			end
		end
		eye:look(45 * 8, 30 * 8, 4)
		for _, ticks in { 2, 20, 60 } do
			eye:step(ticks)
			check(`after {ticks}`)
		end
	end,
}

-- A fight in front of a base, each moment as the next frame has it.
for part, at in { { 62, 38, 4 }, { 48, 40, 2.2 } } do
	scenes[`fight-{part}`] = {
		units = 40,
		rules = { waveTimer = false, canGameOver = false },
		run = function(eye: any, check: Check)
			for n = 1, 12 do
				-- The camera goes along a little.
				eye:look((at[1] + n * 0.7) * 8, (at[2] + n * 0.3) * 8, at[3])
				eye:step(if n % 3 == 0 then 1 else 23)
				check(`moment {n}`, 1)
			end
		end,
	}
end

-- Whatever can happen to a base and its units, by chance, each moment as the next frame has it.
local function play(seed: number): Scene
	return {
		map = base(),
		rules = QUIET,
		width = 1000,
		height = 600,
		run = function(eye: any, check: Check)
			local Rand = require("../../src/core/arc/math/Rand") :: any
			local rand = Rand.new(seed)
			local function int(from: number, to: number): number
				return rand:randomInt(from, to)
			end
			local blocks = {}
			for _, block in Vars.content:blocks() do
				if isBuilding(block) and block.size <= 4 and block:canBeBuilt() then
					table.insert(blocks, block)
				end
			end
			local air = Vars.content:block("air")
			local builds, units = {}, troops()
			local x, y, scale = 40, 28, 4
			local did = {}
			local acts: { { name: string, run: () -> () } } = {
				{
					name = "build",
					run = function()
						for _ = 1, int(1, 8) do
							local block = blocks[int(1, #blocks)]
							local atX, atY = int(20, 70), int(18, 45)
							table.insert(
								builds,
								put(block, atX, atY, int(0, 3), if int(0, 3) == 0 then Team.crux else Team.sharded)
							)
						end
					end,
				},
				{
					name = "belts",
					run = function()
						local name = ({ "conveyor", "titanium-conveyor", "conduit", "duct", "plastanium-conveyor" })[int(
							1,
							5
						)]
						local atX, atY, rotation = int(20, 60), int(18, 45), int(0, 3)
						for i = 0, int(2, 9) do
							table.insert(
								builds,
								put(
									name,
									atX + (if rotation % 2 == 0 then i else 0),
									atY + (if rotation % 2 == 1 then i else 0),
									rotation
								)
							)
						end
					end,
				},
				{
					name = "break",
					run = function()
						for _ = 1, int(1, 5) do
							local build = builds[int(1, math.max(1, #builds))]
							if build ~= nil and build:isValid() then
								if int(0, 1) == 0 then
									build:kill()
								else
									build.tile:setBlock(air)
								end
							end
						end
					end,
				},
				{
					name = "change",
					run = function()
						for _, build in builds do
							if not build:isValid() then
								continue
							end
							local what = int(0, 9)
							if what == 0 then
								build.health = build.maxHealth * rand:random(0.1, 1)
							elseif what == 1 then
								build.enabled = not build.enabled
							elseif what == 2 and build.power ~= nil then
								build.power.status = rand:random(0, 1)
							elseif what == 3 and build.items ~= nil then
								build.items:add(Vars.content:item("copper"), 1)
							elseif what == 4 and build.liquids ~= nil then
								build.liquids:add(Vars.content:liquid("water"), 2)
							elseif what == 5 and build.block.rotate then
								build.rotation = int(0, 3)
								build:updateProximity()
							elseif what == 6 then
								build:changeTeam(if int(0, 1) == 0 then Team.crux else Team.sharded)
								-- Upstream fills its list of those that show a status anew only once the camera is a tile further.
								Vars.renderer.blocks:invalidateTile(build.tile)
							end
						end
					end,
				},
				{
					name = "units come",
					run = function()
						local kind = Vars.content:unit(
							({ "dagger", "atrax", "nova", "flare", "zenith", "mace", "mono" })[int(1, 7)]
						)
						local team = if int(0, 1) == 0 then Team.crux else Team.sharded
						for _ = 1, int(1, 9) do
							local unit = kind:create(team)
							unit:set(rand:random(22, 60) * 8, rand:random(18, 44) * 8)
							unit.rotation = rand:random(0, 360)
							unit:add()
							table.insert(units, unit)
						end
					end,
				},
				{
					name = "units change",
					run = function()
						for _, unit in units do
							if not unit.added then
								continue
							end
							local what = int(0, 11)
							if what == 0 then
								unit:kill()
							elseif what == 1 then
								unit:remove()
							elseif what == 2 then
								unit.hitTime = 1
							elseif what == 3 then
								unit.health = unit.maxHealth * rand:random(0.1, 1)
							elseif what == 4 then
								unit.shield, unit.shieldAlpha = 20, 1
							elseif what == 5 then
								unit:apply(Vars.content:getByName(ContentType.status, EFFECTS[int(1, #EFFECTS)]), 60)
							elseif what == 6 then
								unit.stack.item, unit.stack.amount = Vars.content:item("lead"), int(0, 9)
							elseif what == 7 then
								unit.elevation = rand:random(0, 1)
							elseif what == 8 then
								unit.team = if int(0, 1) == 0 then Team.crux else Team.sharded
							elseif what == 9 then
								unit:set(unit.x + rand:random(-60, 60), unit.y + rand:random(-60, 60))
							end
						end
					end,
				},
				{
					name = "ground",
					run = function()
						local floor =
							Vars.content:block(({ "sand-floor", "deep-water", "grass", "ice", "rhyolite" })[int(1, 5)])
						local wall = Vars.content:block("stone-wall")
						local atX, atY = int(20, 60), int(18, 45)
						for dx = 0, int(0, 5) do
							for dy = 0, int(0, 5) do
								local tile = Vars.world:tile(atX + dx, atY + dy)
								tile:setFloor(floor)
								if tile.build == nil and int(0, 5) == 0 then
									tile:setBlock(wall)
								end
							end
						end
					end,
				},
				{
					name = "the camera walks",
					run = function()
						x, y = x + rand:random(-6, 6), y + rand:random(-4, 4)
					end,
				},
				{
					name = "it jumps",
					run = function()
						x, y = rand:random(22, 75), rand:random(18, 42)
					end,
				},
				{
					name = "it zooms",
					run = function()
						scale = ({ 1.5, 2, 3, 4, 5 })[int(1, 5)]
					end,
				},
			}
			eye:look(x * 8, y * 8, scale)
			eye:step(12)
			for n = 1, 24 do
				table.clear(did)
				for _ = 1, int(1, 3) do
					local act = acts[int(1, #acts)]
					act.run()
					table.insert(did, act.name)
				end
				eye:look(x * 8, y * 8, scale)
				eye:step(int(0, 3))
				check(`{n} ({table.concat(did, ", ")})`, 1)
			end
		end,
	}
end
for seed = 1, 12 do
	scenes[`play-{seed}`] = play(seed)
end

-- Units at their work: those that build, mine, carry, come up from the ground and fall, with the tools and lines that go with it. The world
-- stands from the moment that is looked at.
scenes["doing"] = {
	map = base(),
	rules = QUIET,
	width = 1200,
	height = 700,
	run = function(eye: any, check: Check)
		local BuildPayload = require("../../src/core/world/blocks/payloads/BuildPayload") :: any
		local BuildPlan = require("../../src/core/entities/units/BuildPlan") :: any
		local UnitPayload = require("../../src/core/world/blocks/payloads/UnitPayload") :: any
		local world = Vars.world
		local function come(name: string, x: number, y: number, team: any?): any
			local unit = Vars.content:unit(name):create(team or Team.sharded)
			unit:set(x * 8, y * 8)
			unit.rotation = 70
			unit:add()
			return unit
		end
		-- They do as they are told here.
		local function idle(unit: any)
			unit.controller.updateUnit = function() end
			unit.controller.updateMovement = function() end
		end
		eye:look(45 * 8, 38 * 8, 4)
		eye:step(5)

		local builders = {}
		for i, name in { "poly", "mega", "nova", "pulsar", "alpha", "evoke", "incite" } do
			local unit = come(name, 26 + i * 5, 32)
			idle(unit)
			local plan = BuildPlan.new(26 + i * 5, 36, 0, Vars.content:block("silicon-smelter"))
			unit:addBuild(plan)
			table.insert(builders, unit)
		end
		for n = 1, 4 do
			eye:step(9)
			check(`builders {n}`, 1)
		end
		for _, unit in builders do
			unit:clearBuilding()
			unit:addBuild(BuildPlan.new(20 + 3 * (unit.id % 8 + 1), 28))
		end
		eye:step(9)
		check("they take down", 1)
		for _, unit in builders do
			unit:remove()
		end

		local miners = {}
		for i, name in { "mono", "poly", "mega", "alpha", "beta", "gamma" } do
			local tile = world:tile(28 + i * 5, 40)
			tile:setOverlay(Vars.content:block(if i % 2 == 0 then "ore-copper" else "ore-lead"))
			local unit = come(name, 28 + i * 5, 38)
			idle(unit)
			unit.mineTile = tile
			table.insert(miners, unit)
		end
		for n = 1, 3 do
			eye:step(7)
			for i, unit in miners do
				unit.mineTile = unit.mineTile or world:tile(28 + i * 5, 40)
			end
			check(`miners {n}`, 1)
		end
		for _, unit in miners do
			unit:remove()
		end

		local carriers = {}
		for i, name in { "mega", "quad", "oct" } do
			local unit = come(name, 20 + i * 12, 38)
			idle(unit)
			for n, block in { "duo", "conveyor", "lancer" } do
				if n <= i then
					unit:addPayload(BuildPayload.new(Vars.content:block(block), Team.sharded))
				end
			end
			unit:addPayload(
				UnitPayload.new(Vars.content:unit(if i == 2 then "fortress" else "dagger"):create(Team.sharded))
			)
			table.insert(carriers, unit)
		end
		for n = 1, 4 do
			eye:step(5)
			check(`carriers {n}`, 1)
			for _, unit in carriers do
				if unit.payloads.size > 0 then
					unit.payloads:pop()
				end
			end
		end
		for _, unit in carriers do
			unit:remove()
		end

		-- Those that can hover rise and come down, five of a type, of which two do.
		local hovers = {}
		for i = 1, 15 do
			local unit =
				come(({ "nova", "pulsar", "quasar" })[(i - 1) // 5 + 1], 28 + (i - 1) % 5 * 5, 33 + (i - 1) // 5 * 4)
			idle(unit)
			table.insert(hovers, unit)
		end
		eye:step(20)
		for n = 1, 6 do
			for i, unit in hovers do
				if i % 5 < 2 then
					unit.elevation = ({ 0.1, 0.5, 1, 0.6, 0.05, 0 })[n]
				end
			end
			eye:frame(1)
			check(`they rise {n}`, 1)
		end
		for _, unit in hovers do
			unit:kill()
		end
		eye:step(1)
		check("they are gone", 1)

		-- What flies falls as it dies, and what walks is parts at once.
		local all = {}
		for i, name in
			{ "flare", "horizon", "zenith", "antumbra", "poly", "mega", "dagger", "fortress", "atrax", "crawler" }
		do
			table.insert(all, come(name, 24 + i * 4, 38))
		end
		eye:step(4)
		for _, unit in all do
			unit:kill()
		end
		for n = 1, 6 do
			eye:step(if n < 3 then 2 else 20)
			check(`they fall {n}`, 1)
		end
	end,
}

-- Crowds that begin and end: from seven of a type to one and back, one more or less from picture to picture, while the camera walks.
scenes["crowds"] = {
	map = plain(120, 60),
	rules = QUIET,
	width = 1000,
	height = 600,
	run = function(eye: any, check: Check)
		local units: { any } = {}
		local kinds = { "dagger", "mace", "nova", "atrax", "flare", "zenith" }
		local function one(row: number, i: number): any
			local unit = Vars.content:unit(kinds[row]):create(if i == 3 then Team.crux else Team.sharded)
			unit:set(200 + i * 26, 170 + row * 24)
			unit.rotation = i * 50
			unit.health = unit.maxHealth * (1 - i % 4 * 0.2)
			unit.controller.updateUnit = function() end
			unit.controller.updateMovement = function() end
			unit:add()
			return unit
		end
		for row = 1, #kinds do
			for i = 1, 7 do
				units[row * 10 + i] = one(row, i)
			end
		end
		-- At a whole zoom no pixel of the plain picture lies between two tiles.
		eye:look(300, 250, 4)
		-- Until each type that can has its sheets.
		for _ = 1, 40 do
			eye:frame(1)
		end
		for n, count in { 7, 4, 3, 4, 5, 6, 7, 6, 5, 4, 3, 2, 5, 7, 4, 1 } do
			for row = 1, #kinds do
				for i = 1, 7 do
					local key = row * 10 + i
					if i <= count and units[key] == nil then
						units[key] = one(row, i)
					elseif i > count and units[key] ~= nil then
						units[key]:remove()
						units[key] = nil
					elseif units[key] ~= nil and (i + n) % 3 == 0 then
						units[key].hitTime = 1
					end
				end
			end
			eye:look(300 + n * 3, 250 + n, 4)
			eye:frame(1)
			check(`{n}: {count} of each`, 1)
		end
	end,
}

-- The world stands and the camera doesn't: what a frame shows in which the world isn't drawn (Stage.RESTS), just as it is.
for part, scale in { 4, 2 } do
	scenes[`glide-{part}`] = {
		map = base(),
		rules = QUIET,
		width = 1000,
		height = 600,
		run = function(eye: any, check: Check)
			local x, y, zoom = 45 * 8, 30 * 8, scale
			eye:look(x, y, zoom)
			eye:step(20)
			for n, way in
				{
					{ 1, 0, 1 },
					{ 3, 1, 1 },
					{ 8, -3, 1 },
					{ -20, 6, 1 },
					{ 30, 0, 1 },
					{ -45, -10, 1 },
					{ 0, 0, 0.97 },
					{ 0, 0, 0.9 },
					{ 4, 4, 0.8 },
					{ -6, 0, 1.25 },
					{ 0, 5, 1.1 },
				}
			do
				for step = 1, 5 do
					x, y, zoom = x + way[1], y + way[2], math.clamp(zoom * way[3], 1.2, 6)
					eye:look(x, y, zoom)
					eye:frame(1)
					if step >= 4 then
						check(`way {n}, step {step}`, 0)
					end
				end
			end
		end,
	}
end

-- What a planet has around its ground: water over all of it, spores, heat, and a picture behind the map where there is no floor.
for name, env in { underwater = "underwater", spores = "spores", scorching = "scorching", behind = "" } do
	scenes[`around-{name}`] = {
		map = base(),
		rules = QUIET,
		width = 1000,
		height = 600,
		run = function(eye: any, check: Check)
			local Env = require("../../src/core/world/meta/Env") :: any
			local EnvRenderers = require("../../src/core/graphics/EnvRenderers") :: any
			local rules = Vars.state.rules
			if name == "behind" then
				rules.backgroundTexture = "sprites/space.png"
				rules.backgroundScl, rules.backgroundSpeed = 1, 100000
				for x = 40, 60 do
					for y = 24, 40 do
						if Vars.world:tile(x, y).build == nil then
							Vars.world:tile(x, y):setFloor(Vars.content:block("empty"))
						end
					end
				end
			else
				EnvRenderers.init()
				rules.env = bit32.bor(rules.env, Env[env])
			end
			eye:look(45 * 8, 30 * 8, 4)
			eye:step(8)
			check("begun")
			for n = 1, 5 do
				eye:look((45 + n * 2.3) * 8, (30 + n) * 8, 4 - n * 0.4)
				eye:step(7)
				check(`further {n}`, 1)
			end
		end,
	}
end

-- A core that lands and one that starts, as the camera follows it.
scenes["core"] = {
	map = base(),
	rules = QUIET,
	width = 1000,
	height = 600,
	run = function(eye: any, check: Check)
		local core = Vars.world:tile(3, 3).build
		-- As a sector's planet has it (Control.playSector): without it there are no clouds.
		Vars.state.rules.cloudColor = Vars.content:planet("serpulo").landCloudColor
		eye:look(10 * 8, 10 * 8, 3)
		eye:step(3)
		for _, way in { "lands", "starts" } do
			local renderer = Vars.renderer
			renderer.launchAnimator, renderer.launching = core, way == "starts"
			renderer.landTime = core:launchDuration()
			core:beginLaunch(way == "starts")
			for n = 1, 6 do
				eye:step(24)
				check(`it {way} {n}`, 1)
			end
			renderer.landTime = 0
			core:endLaunch()
			eye:step(2)
		end
		check("it stands")
	end,
}

-- The same over a large map with a base of thousands of buildings, some of them the enemy's, water, walls, ores and trees, which is seen whole
-- at first: the client has a picture of it there (src/view/Overview).
local function wide(): any
	local map = plain(300, 300)
	map.ground = {
		{ x = 0, y = 0, x2 = 299, y2 = 39, floor = "deep-water" },
		{ x = 0, y = 40, x2 = 299, y2 = 49, floor = "shallow-water" },
		{ x = 0, y = 200, x2 = 140, y2 = 299, floor = "grass" },
		{ x = 200, y = 200, x2 = 299, y2 = 299, floor = "darksand" },
		{ x = 60, y = 60, x2 = 90, y2 = 80, overlay = "ore-copper" },
		{ x = 200, y = 120, x2 = 260, y2 = 150, overlay = "ore-titanium" },
	}
	map.blocks[1] = { block = "core-shard", x = 150, y = 150 }
	for y = 220, 259 do
		for x = 20, 69 do
			table.insert(map.blocks, { block = "stone-wall", x = x, y = y })
		end
	end
	for x = 80, 130, 7 do
		for y = 210, 290, 7 do
			table.insert(map.blocks, { block = "boulder", x = x, y = y })
		end
	end
	local kinds = { "copper-wall", "duo", "conveyor", "graphite-press", "titanium-wall-large", "lancer" }
	for row = 0, 24 do
		for column = 0, 40 do
			local x, y = 94 + column * 3, 100 + row * 4
			if math.abs(x - 150) > 5 or math.abs(y - 150) > 5 then
				table.insert(map.blocks, {
					block = kinds[(row + column // 8) % #kinds + 1],
					x = x,
					y = y,
					team = if column > 28 then "crux" else nil,
				})
			end
		end
	end
	return map
end
for name, launching in { ["land-wide"] = false, ["start-wide"] = true } do
	scenes[name] = {
		map = wide(),
		rules = QUIET,
		width = 1000,
		height = 600,
		run = function(eye: any, check: Check)
			local core = Vars.world:tile(150, 150).build
			Vars.state.rules.cloudColor = Vars.content:planet("serpulo").landCloudColor
			eye:look(core.x, core.y, 3)
			eye:step(3)
			local renderer = Vars.renderer
			-- As far as a player can go (Eye.look has another).
			renderer.minZoom = 1.5
			renderer.launchAnimator, renderer.launching = core, launching
			renderer.landTime = core:launchDuration()
			core:beginLaunch(launching)
			for n = 1, 7 do
				eye:step(if n == 1 then 12 else 20)
				check(`at {string.format("%.2f", renderer.camerascale)}, {renderer.landTime} left`, 1)
			end
			renderer.landTime = 0
			core:endLaunch()
			eye:step(12)
			check("it stands")
		end,
	}
end

-- Pods that leave launch pads and come down on landing pads, in view and from pads that are out of it.
local function pods(): any
	local map = plain(120, 60)
	for i, name in { "launch-pad", "landing-pad", "launch-pad", "landing-pad" } do
		table.insert(map.blocks, { block = name, x = 20 + i * 8, y = 24 + i % 3 * 3 })
	end
	return map
end
scenes["pods"] = {
	map = pods(),
	rules = QUIET,
	width = 1000,
	height = 600,
	run = function(eye: any, check: Check)
		local LaunchPad = require("../../src/core/world/blocks/campaign/LaunchPad") :: any
		local Fx = require("../../src/core/content/Fx") :: any
		local copper = Vars.content:item("copper")
		local pads: { any } = {}
		for i = 1, 4 do
			pads[i] = Vars.world:tile(20 + i * 8, 24 + i % 3 * 3).build
		end
		local function go()
			for _, pad in pads do
				if pad.handleLanding ~= nil then
					pad.configField = copper
					pad:handleLanding()
				else
					pad.items:set(copper, pad.block.itemCapacity)
					local entity = LaunchPad.LaunchPayload.create()
					entity:set(pad)
					entity.lifetime, entity.team = 120, pad.team
					entity:add()
					Fx.launchPod:at(pad)
					pad.items:clear()
				end
			end
		end
		for n, spot in { { 40, 27 }, { 40, 11 }, { 72, 32 } } do
			eye:look(spot[1] * 8, spot[2] * 8, 4)
			eye:step(4)
			go()
			for part = 1, 5 do
				eye:step(27)
				check(`they go {n}, {part}`, 1)
			end
			eye:step(60)
			check(`they are gone {n}`)
		end
	end,
}

-- From as far as a player can zoom out, where upstream draws fewer details (Lod), and back.
scenes["far"] = {
	map = base(),
	units = 40,
	rules = { waveTimer = false, canGameOver = false },
	width = 1000,
	height = 600,
	run = function(eye: any, check: Check)
		eye:look(55 * 8, 32 * 8, 2)
		eye:step(40)
		for _, scale in { 1.5, 1.3, 1, 0.9, 0.75, 0.5, 1, 2 } do
			eye:look(55 * 8, 32 * 8, scale)
			eye:step(3)
			check(`at {scale}`, 2)
		end
	end,
}

-- All of a map in view, eight squares of the floor wide and five high.
scenes["whole"] = {
	map = (function(): any
		local map = plain(236, 146, "stone")
		local ground = {}
		for i = 0, 23 do
			local x, y = i % 8 * 30, i // 8 * 50
			local floor = ({ "sand-floor", "grass", "ice", "darksand", "basalt" })[i % 5 + 1]
			table.insert(
				ground,
				{ x = x, y = y, x2 = math.min(x + 13, 235), y2 = math.min(y + 24, 145), floor = floor }
			)
			table.insert(map.blocks, { block = "stone-wall", x = x + 20, y = y + 20, team = "derelict" })
			table.insert(map.blocks, { block = "duo", x = x + 18, y = y + 9 })
			table.insert(map.blocks, { block = "core-shard", x = x + 16, y = y + 30 })
		end
		map.ground = ground
		return map
	end)(),
	rules = QUIET,
	width = 960,
	height = 600,
	run = function(eye: any, check: Check)
		eye:look(118 * 8, 73 * 8, 0.5)
		eye:step(60)
		local floors = eye.stage.view.floors
		local held = 0
		for _, floor in floors.ground.floors do
			held += 1
			assert(floor.image == nil or floor.image.Size.X < 960, "a square of the floor is as sharp as near")
		end
		assert(held == 40, `{held} of 40 squares of the floor have an image`)
		check("all of it", 2)
	end,
}

-- The same of a map as large as Hex PvP's, on a computer with three frames a second, where the camera goes up in some seconds: each square of the
-- floor keeps an image, with the 80 MB that Roblox has for those that can be edited.
scenes["whole-slow"] = {
	map = (function(): any
		local map = plain(325, 325, "stone")
		for i = 0, 120 do
			local x, y = i % 11 * 30 + 12, i // 11 * 30 + 12
			-- A wall of the map's own, which takes an image of its own.
			table.insert(map.blocks, { block = "stone-wall", x = x, y = y, team = "derelict" })
			if i % 4 == 0 then
				table.insert(map.blocks, { block = "core-shard", x = x + 5, y = y + 5 })
			end
		end
		return map
	end)(),
	rules = QUIET,
	width = 1920,
	height = 1080,
	seconds = 1 / 3,
	blank = true,
	run = function(eye: any)
		-- As far as a player can go, where some 25 squares are new at once, and then as the camera of a film.
		eye:look(162 * 8, 162 * 8, 1.5)
		eye:step(1)
		local floors, service = eye.stage.view.floors, eye.images.service
		local canvases, most = floors.ground.canvases, 0
		local function tell(frame: number, scale: number, whole: boolean)
			local held, failed, all = 0, 0, 0
			for chunk, record in floors.records do
				all += 1
				held += if floors.ground.floors[chunk] ~= nil then 1 else 0
				failed += if record.failed then 1 else 0
			end
			most = math.max(most, service.used())
			local text = string.format(
				"frame %d at %.2f: %d of %d squares have an image, and %d are sprites; %d canvases, %d of them free; %.0f MB, %.0f at most",
				frame,
				scale,
				held,
				all,
				failed,
				canvases.count,
				#canvases.free,
				service.used(),
				most
			)
			-- With all as sprites this takes minutes: it ends at the first.
			assert(failed == 0 and canvases.count <= canvases.most, text)
			assert(not whole or held == all, text)
			return text, all
		end
		tell(1, 1.5, false)
		local frame = 1
		local function go(scale: number, frames: number)
			eye:look(162 * 8, 162 * 8, scale)
			for _ = 1, frames do
				eye:step(1)
				frame += 1
				tell(frame, scale, false)
			end
		end
		go(1.5, 30)
		print((tell(frame, 1.5, true)))
		for step = 1, 12 do
			go(1.5 * (0.415 / 1.5) ^ (step / 12), 1)
		end
		go(0.415, 120)
		local text, all = tell(frame, 0.415, true)
		print(text)
		assert(all == 121, `{all} of 121 squares were seen`)
	end,
}

return scenes
