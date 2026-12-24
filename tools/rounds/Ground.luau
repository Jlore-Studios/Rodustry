--!strict
-- Rodustry: original file (GPL-3.0).
-- Where things go: what a player of tools/rounds sees at a glance on their screen. Drills along a conveyor to the core, what
-- stands at the core with an unloader, turrets by a point, and wires.
local Build: any = require("../../src/core/world/Build")
local ItemStack = require("../../src/core/type/ItemStack")
local Player = require("./Player")
local Vars: any = require("../../src/core/Vars")

local Ground = {}
Ground.__index = Ground

type Plan = Player.Plan

export type Ground = typeof(setmetatable(
	{} :: {
		team: any,
		-- Tiles that something is planned on, by position.
		taken: { [number]: boolean },
		-- The same, for what waits until there is something to build it with.
		kept: { [number]: boolean },
		-- Conveyors that lead away from the core: nothing is to be put on them.
		belts: { [number]: boolean },
	},
	Ground
))

local DX, DY = { 1, 0, -1, 0 }, { 0, 1, 0, -1 }

function Ground.new(team: any): Ground
	return setmetatable({ team = team, taken = {}, kept = {}, belts = {} }, Ground)
end

local function key(x: number, y: number): number
	return y * 1000 + x
end

local function block(name: string): any
	return Vars.content:block(name)
end

-- A block's lowest tile when its origin is at a tile.
local function low(size: number): number
	return (size - 1) // 2
end

local function each(of: any, x: number, y: number, fn: (x: number, y: number) -> ())
	local from = low(of.size)
	for ty = y - from, y - from + of.size - 1 do
		for tx = x - from, x - from + of.size - 1 do
			fn(tx, ty)
		end
	end
end

-- Whether a block fits on free ground, in nobody's way.
function Ground.fits(self: Ground, name: string, x: number, y: number, rotation: number?): boolean
	local of = block(name)
	local free = true
	each(of, x, y, function(tx, ty)
		local tile = Vars.world:tile(tx, ty)
		if
			tile == nil
			or self.taken[key(tx, ty)]
			or self.kept[key(tx, ty)]
			or not tile:block().alwaysReplace and tile:block().name ~= "air"
		then
			free = false
		end
	end)
	return free and Build.validPlaceIgnoreUnits(of, self.team, x, y, rotation or 0, true, true)
end

function Ground.take(self: Ground, plan: Plan): Plan
	each(block(plan.block :: string), plan.x, plan.y, function(tx, ty)
		self.taken[key(tx, ty)] = true
	end)
	return plan
end

-- What was planned and isn't there any more may be planned again.
function Ground.forget(self: Ground)
	table.clear(self.taken)
end

-- Keeps the room of what is to be built later, or gives it back.
function Ground.keep(self: Ground, plans: { Plan }, kept: boolean)
	for _, plan in plans do
		each(block(plan.block :: string), plan.x, plan.y, function(tx, ty)
			self.kept[key(tx, ty)] = (if kept then true else nil) :: any
		end)
	end
end

-- Whether the core has what these cost, so many times over.
function Ground.affords(self: Ground, plans: { Plan }, times: number?): boolean
	local core = self.team:core()
	if core == nil then
		return false
	end
	local needs: { [any]: number } = {}
	for _, plan in plans do
		for _, stack in block(plan.block :: string).requirements :: { ItemStack.ItemStack } do
			needs[stack.item] = (needs[stack.item] or 0) + stack.amount * (times or 1)
		end
	end
	for item, amount in needs do
		if core.items:get(item) < amount then
			return false
		end
	end
	return true
end

local function drops(tile: any, item: any, tier: number): boolean
	return tile ~= nil and tile:drop() == item and item.hardness <= tier
end

-- Whether a line of conveyors can cross this tile's conveyor straight on, with a junction in its place.
local function crosses(self: Ground, tile: any, turn: number): boolean
	local build = tile.build
	if build == nil or build.team ~= self.team or build.block.name ~= "conveyor" or build.rotation % 2 == turn % 2 then
		return false
	end
	local dx, dy = DX[build.rotation + 1], DY[build.rotation + 1]
	for _, side in { -1, 1 } do
		local other = Vars.world:build(tile.x + dx * side, tile.y + dy * side)
		if other == nil or other.block.name ~= "conveyor" or other.rotation ~= build.rotation then
			return false
		end
	end
	return true
end

-- The way for conveyors from beside a tile to the core, as plans, or nil. They cross others by junctions, and join another
-- that leads there only if the core itself is further than DETOUR tiles more.
local DETOUR = 60
function Ground.way(self: Ground, core: any, fromX: number, fromY: number, closed: { [number]: boolean }): { Plan }?
	-- Each step: its tile, the step before it, the turn that led to it, and how far it is.
	type Step = { x: number, y: number, before: number, turn: number, far: number, crossed: boolean }
	local seen: { [number]: boolean } = { [key(fromX, fromY)] = true }
	local steps: { Step } = { { x = fromX, y = fromY, before = 0, turn = 0, far = 0, crossed = false } }

	local function back(at: number, turn: number): { Plan }
		local plans: { Plan } = {}
		local rotation, i = turn, at
		while i ~= 0 do
			local one = steps[i]
			table.insert(plans, 1, { x = one.x, y = one.y, block = "conveyor", rotation = rotation })
			if one.crossed then
				local x, y = one.x - DX[one.turn + 1], one.y - DY[one.turn + 1]
				table.insert(plans, 1, { x = x, y = y, block = "junction", rotation = 0 })
			end
			rotation = one.turn
			i = one.before
		end
		return plans
	end

	local joins: { Plan }?, joinsAt = nil, math.huge
	local at = 1
	while at <= #steps and #steps < 6000 do
		local one = steps[at]
		if one.far > joinsAt + DETOUR then
			break
		end
		for turn = 0, 3 do
			local dx, dy = DX[turn + 1], DY[turn + 1]
			local nx, ny = one.x + dx, one.y + dy
			local tile = Vars.world:tile(nx, ny)
			if tile == nil then
				continue
			end
			local build = tile.build
			if build ~= nil and build == core then
				return back(at, turn)
			end
			local crossed = false
			if
				joins == nil
				and build ~= nil
				and build.team == self.team
				and build.block.name == "conveyor"
				and (build.rotation + 2) % 4 ~= turn
				and not self.belts[key(nx, ny)]
			then
				joins, joinsAt = back(at, turn), one.far
			end
			if crosses(self, tile, turn) and not closed[key(nx, ny)] and not self.taken[key(nx, ny)] then
				nx, ny, crossed = nx + dx, ny + dy, true
			end
			local k = key(nx, ny)
			-- What comes out of a junction goes straight on.
			if not seen[k] and not closed[k] and self:fits("conveyor", nx, ny, turn) then
				seen[k] = true
				table.insert(steps, { x = nx, y = ny, before = at, turn = turn, far = one.far + 1, crossed = crossed })
			end
		end
		at += 1
	end
	return joins
end

-- Drills on both sides of a conveyor over the nearest patch of an item within so many tiles of the core, and the way
-- there. nil if there is none free.
function Ground.mine(self: Ground, core: any, name: string, drill: string, reach: number): { Plan }?
	local item, of = Vars.content:item(name), block(drill)
	local cx, cy = core.tile.x, core.tile.y
	local ores: { any } = {}
	for y = cy - reach, cy + reach do
		for x = cx - reach, cx + reach do
			local tile = Vars.world:tile(x, y)
			if drops(tile, item, of.tier) and self:fits("conveyor", x, y) then
				table.insert(ores, tile)
			end
		end
	end
	table.sort(ores, function(a, b)
		local da, db = (a.x - cx) ^ 2 + (a.y - cy) ^ 2, (b.x - cx) ^ 2 + (b.y - cy) ^ 2
		return if da ~= db then da < db else a:pos() < b:pos()
	end)

	local tried = 0
	local skip: { [number]: boolean } = {}
	for _, first in ores do
		if skip[first:pos()] then
			continue
		end
		-- The patch that this tile is of.
		local sumX, sumY, count = 0, 0, 0
		for _, other in ores do
			if math.abs(other.x - first.x) <= 7 and math.abs(other.y - first.y) <= 7 then
				sumX += other.x
				sumY += other.y
				count += 1
				skip[other:pos()] = true
			end
		end
		local px, py = math.round(sumX / count), math.round(sumY / count)
		local best, bestScore = nil :: { Plan }?, 5
		for turn = 0, 3 do
			local dx, dy = DX[turn + 1], DY[turn + 1]
			for shift = -1, 1 do
				-- The conveyor runs by dx, dy through the patch, shifted to its side.
				local ox, oy = px + math.abs(dy) * shift, py + math.abs(dx) * shift
				local run: { Plan }, closed: { [number]: boolean } = {}, {}
				for t = -4, 4 do
					local x, y = ox + dx * t, oy + dy * t
					if self:fits("conveyor", x, y, turn) then
						table.insert(run, { x = x, y = y, block = "conveyor", rotation = turn })
					elseif t < 0 then
						table.clear(run)
					else
						break
					end
				end
				if #run < 3 then
					continue
				end
				for _, plan in run do
					closed[key(plan.x, plan.y)] = true
				end
				local drills: { Plan }, score, last = {}, 0, 0
				for _, side in { 1, -of.size } do
					local i = 1
					while i + of.size - 1 <= #run do
						-- The lowest tile of a drill beside of.size tiles of the run.
						local a, b = run[i], run[i + of.size - 1]
						local x = math.min(a.x, b.x) + (if dx == 0 then side else 0) + low(of.size)
						local y = math.min(a.y, b.y) + (if dy == 0 then side else 0) + low(of.size)
						local under = 0
						each(of, x, y, function(tx, ty)
							if drops(Vars.world:tile(tx, ty), item, of.tier) then
								under += 1
							end
						end)
						if under * 2 >= of.size * of.size and self:fits(drill, x, y) then
							table.insert(drills, { x = x, y = y, block = drill, rotation = 0 })
							score += under
							last = math.max(last, i + of.size - 1)
							i += of.size
						else
							i += 1
						end
					end
				end
				if score <= bestScore or last == 0 then
					continue
				end
				while #run > last do
					table.remove(run)
				end
				for _, plan in drills do
					each(of, plan.x, plan.y, function(tx, ty)
						closed[key(tx, ty)] = true
					end)
				end
				local tail = run[#run]
				local way = self:way(core, tail.x, tail.y, closed)
				if way == nil then
					continue
				end
				local plans: { Plan } = {}
				for i = 1, #run - 1 do
					table.insert(plans, run[i])
				end
				table.move(way, 1, #way, #plans + 1, plans)
				table.move(drills, 1, #drills, #plans + 1, plans)
				-- A way back past the drills costs what it gains.
				best, bestScore = plans, score
			end
		end
		if best ~= nil then
			for _, plan in best do
				self:take(plan)
			end
			return best
		end
		tried += 1
		if tried >= 6 then
			break
		end
	end
	return nil
end

-- Whether a tile is right at the core, where conveyors and unloaders go.
local function atCore(core: any, x: number, y: number, more: number): boolean
	local from = low(core.block.size)
	local x1, y1 = core.tile.x - from - more, core.tile.y - from - more
	local side = core.block.size - 1 + 2 * more
	return x >= x1 and y >= y1 and x <= x1 + side and y <= y1 + side
end

-- The free place for a block nearest to a point, from `least` to `most` tiles away from it.
function Ground.near(
	self: Ground,
	name: string,
	x: number,
	y: number,
	least: number,
	most: number,
	rotation: number?,
	good: ((x: number, y: number) -> boolean)?
): Plan?
	local core = self.team:core()
	local best, bestDst = nil :: Plan?, math.huge
	for ty = math.floor(y - most), math.ceil(y + most) do
		for tx = math.floor(x - most), math.ceil(x + most) do
			local dst = math.sqrt((tx - x) ^ 2 + (ty - y) ^ 2)
			if dst < least or dst > most or dst >= bestDst or (core ~= nil and atCore(core, tx, ty, 2)) then
				continue
			end
			if (good == nil or good(tx, ty)) and self:fits(name, tx, ty, rotation) then
				best, bestDst = { x = tx, y = ty, block = name, rotation = rotation or 0 }, dst
			end
		end
	end
	return if best == nil then nil else self:take(best)
end

-- A block that an unloader at the core feeds. One that `returns` stands at the core too, so that what it makes goes in. The
-- way in front of it stays free, by its rotation, if it has a front.
function Ground.fed(self: Ground, core: any, name: string, returns: boolean, front: number, config: any?): { Plan }?
	local of = block(name)
	local half = low(core.block.size)
	local x1, y1 = core.tile.x - half - 1, core.tile.y - half - 1
	local side = core.block.size + 1
	for i = 1, core.block.size do
		for turn = 0, 3 do
			local ux = if turn == 0 then x1 + side elseif turn == 2 then x1 else x1 + i
			local uy = if turn == 1 then y1 + side elseif turn == 3 then y1 else y1 + i
			if not self:fits("unloader", ux, uy) then
				continue
			end
			for y = uy - of.size - 1, uy + of.size + 1 do
				for x = ux - of.size - 1, ux + of.size + 1 do
					local left, bottom = x - low(of.size), y - low(of.size)
					local right, top = left + of.size - 1, bottom + of.size - 1
					local function touches(ax: number, ay: number, bx: number, by: number): boolean
						local overX = math.min(right, bx) - math.max(left, ax)
						local overY = math.min(top, by) - math.max(bottom, ay)
						return (overX >= 0 and overY == -1) or (overY >= 0 and overX == -1)
					end
					if not touches(ux, uy, ux, uy) then
						continue
					elseif touches(x1 + 1, y1 + 1, x1 + side - 1, y1 + side - 1) ~= returns then
						continue
					end
					local rotation = turn
					local clear = self:fits(name, x, y, rotation)
					for ahead = 1, front do
						local fx = x + DX[rotation + 1] * (low(of.size) + ahead + (of.size - 1) % 2)
						local fy = y + DY[rotation + 1] * (low(of.size) + ahead + (of.size - 1) % 2)
						clear = clear and self:fits("conveyor", fx, fy)
					end
					if clear then
						for ahead = 1, front do
							self.taken[key(
								x + DX[rotation + 1] * (low(of.size) + ahead),
								y + DY[rotation + 1] * (low(of.size) + ahead)
							)] =
								true
						end
						return {
							self:take({ x = x, y = y, block = name, rotation = rotation, config = config }),
							self:take({ x = ux, y = uy, block = "unloader" }),
						}
					end
				end
			end
		end
	end
	return nil
end

-- An unloader at the core and a belt out of it, once round a corner at most, with a turret of one tile wherever there is
-- room on both sides: the belt whose turrets have the most worth together. The turrets come apart from the rest, the
-- best first.
function Ground.battery(
	self: Ground,
	core: any,
	turret: string,
	item: string,
	most: number,
	worth: (x: number, y: number) -> number
): ({ Plan }?, { Plan }?)
	local half = low(core.block.size)
	local x1, y1 = core.tile.x - half - 1, core.tile.y - half - 1
	local side = core.block.size + 1
	local best, belt, guns = 0, nil :: { Plan }?, nil :: { Plan }?

	local function try(ux: number, uy: number, turn: number, first: number, second: number, length: number)
		local plans: { Plan } = { { x = ux, y = uy, block = "unloader", config = { item = item } } }
		local on: { [number]: boolean } = { [key(ux, uy)] = true }
		local x, y = ux, uy
		for i = 1, length do
			local rotation = if i <= first then turn else second
			x += DX[rotation + 1]
			y += DY[rotation + 1]
			if not self:fits("conveyor", x, y) then
				break
			end
			on[key(x, y)] = true
			-- The last one before the corner already turns.
			table.insert(plans, {
				x = x,
				y = y,
				block = "conveyor",
				rotation = if i == first and length > first then second else rotation,
			})
		end
		local spots: { { plan: Plan, worth: number } } = {}
		local sum = 0
		for i = 3, #plans do
			for around = 0, 3 do
				local gx, gy = plans[i].x + DX[around + 1], plans[i].y + DY[around + 1]
				if not on[key(gx, gy)] and self:fits(turret, gx, gy) then
					on[key(gx, gy)] = true
					local value = worth(gx, gy)
					sum += value
					table.insert(spots, { plan = { x = gx, y = gy, block = turret }, worth = value })
				end
			end
		end
		-- A belt costs little, but its length is time.
		if sum > best then
			best = sum
			table.sort(spots, function(a, b)
				if a.worth ~= b.worth then
					return a.worth > b.worth
				end
				return if a.plan.x ~= b.plan.x then a.plan.x < b.plan.x else a.plan.y < b.plan.y
			end)
			belt, guns = plans, {}
			for _, spot in spots do
				table.insert(guns, spot.plan)
			end
		end
	end

	for i = 1, core.block.size do
		for turn = 0, 3 do
			local ux = if turn == 0 then x1 + side elseif turn == 2 then x1 else x1 + i
			local uy = if turn == 1 then y1 + side elseif turn == 3 then y1 else y1 + i
			if self:fits("unloader", ux, uy) then
				try(ux, uy, turn, most, turn, most)
				for first = 2, most - 4, 2 do
					try(ux, uy, turn, first, (turn + 1) % 4, most)
					try(ux, uy, turn, first, (turn + 3) % 4, most)
				end
			end
		end
	end
	for _, plans in { belt or {}, guns or {} } :: { { Plan } } do
		for _, plan in plans do
			self:take(plan)
		end
	end
	return belt, guns
end

-- A factory near a point, with the way in front of its door free.
function Ground.factory(self: Ground, name: string, x: number, y: number, front: number, config: any): Plan?
	for rotation = 0, 3 do
		local plan = self:near(name, x, y, 0, 16, rotation, function(tx, ty)
			for ahead = 2, front + 1 do
				for side = -1, 1 do
					local fx = tx + DX[rotation + 1] * ahead + DY[rotation + 1] * side
					local fy = ty + DY[rotation + 1] * ahead + DX[rotation + 1] * side
					if not self:fits("conveyor", fx, fy) then
						return false
					end
				end
			end
			return true
		end)
		if plan ~= nil then
			plan.config = config
			return plan
		end
	end
	return nil
end

-- Power nodes from one tile to another, one each five tiles, each at the nearest free place.
function Ground.wire(self: Ground, x: number, y: number, toX: number, toY: number): { Plan }
	local plans: { Plan } = {}
	local dst = math.sqrt((toX - x) ^ 2 + (toY - y) ^ 2)
	local steps = math.max(math.ceil(dst / 5), 1)
	for i = 0, steps do
		local plan = self:near("power-node", x + (toX - x) * i / steps, y + (toY - y) * i / steps, 0, 3)
		if plan ~= nil then
			table.insert(plans, plan)
		end
	end
	return plans
end

-- Nodes to a building that takes power and is linked to nothing that gives any, from the nearest one that does. A node has
-- ten links, and rows of solar panels take them all, so what is built later finds none that is free. Empty if all have power.
function Ground.unwired(self: Ground): { Plan }
	local given, without = {}, {}
	for _, build in self.team:data().buildings do
		if build.power ~= nil and build.block.name ~= "power-node" then
			if build.power.graph:getLastPowerProduced() > 0 then
				table.insert(given, build)
			elseif build.block.consumesPower then
				table.insert(without, build)
			end
		end
	end
	for _, build in without do
		local best, bestDst = nil :: any, 60 ^ 2
		for _, from in given do
			local dst = (from.tile.x - build.tile.x) ^ 2 + (from.tile.y - build.tile.y) ^ 2
			if dst < bestDst then
				best, bestDst = from, dst
			end
		end
		if best ~= nil then
			return self:wire(best.tile.x, best.tile.y, build.tile.x, build.tile.y)
		end
	end
	return {}
end

-- Free tiles beside a building, for something its size of one.
function Ground.beside(self: Ground, build: any, name: string, most: number): { Plan }
	local plans: { Plan } = {}
	local half, size = low(build.block.size), build.block.size
	local left, bottom = build.tile.x - half - 1, build.tile.y - half - 1
	for i = 1, size do
		for _, at in
			{
				{ left, bottom + i },
				{ left + size + 1, bottom + i },
				{ left + i, bottom },
				{ left + i, bottom + size + 1 },
			}
		do
			if #plans < most and self:fits(name, at[1], at[2]) then
				table.insert(plans, self:take({ x = at[1], y = at[2], block = name, rotation = 0 }))
			end
		end
	end
	return plans
end

return Ground
