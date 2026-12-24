--!strict
-- Rodustry: original file (GPL-3.0).
-- Astar (src/core/ai/Astar.luau) against upstream's search, translated line by line below with the PQueue and the
-- GridBits it has there: the same path, tile for tile, over random costs of which many are equal. Which of two tiles of
-- one rank comes first is the queue's doing, and a sector's roads and rivers go where it says.
-- (BasicGenerator.spec has paths that Java found.)

local assert = require("../../assert")
local keep = require("../../keep")
local Astar = require("../../../src/core/ai/Astar")
local Geometry = require("../../../src/core/arc/math/geom/Geometry")
local GridBits = require("../../../src/core/arc/struct/GridBits")
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local PQueue = require("../../../src/core/arc/struct/PQueue")
local Rand = require("../../../src/core/arc/math/Rand")
local Threads = require("../../../src/core/arc/util/Threads")
local Tiles = require("../../../src/core/world/Tiles")
local Vars = require("../../../src/core/Vars") :: any

local f32 = Num.f32

local content: any = nil
local function withTiles()
	Vars.init()
	if content == nil then
		Vars.content:createBaseContent()
		content = Vars.content
	end
	Vars.content = content
end

-- Upstream's pathfind (Mindustry's Astar.java at v160.8, GPL-3.0, Anuke and contributors).
local function plain(tiles: any, start: any, finish: any, th: any, dh: any, passable: any): { any }
	local closed = GridBits.new(tiles.width, tiles.height)
	local costs: { [any]: number } = {}
	local rotations: { [any]: number } = {}
	local queue = PQueue.new(16, function(a: any, b: any): number
		return Obj.compareTo(
			f32((costs[a] or 0) + f32(dh(a.x, a.y, finish.x, finish.y))),
			f32((costs[b] or 0) + f32(dh(b.x, b.y, finish.x, finish.y)))
		)
	end)
	queue:add(start)
	local found = false
	while not queue:empty() do
		local next = queue:poll()
		local baseCost = costs[next] or 0
		if next == finish then
			found = true
			break
		end
		closed:set(next.x, next.y)
		for _, point in Geometry.d4Field do
			local child = tiles:get(next.x + point.x, next.y + point.y)
			if child ~= nil and passable(child) and not closed:get(child.x, child.y) then
				local newCost = f32(f32(th(child, next)) + baseCost)
				closed:set(child.x, child.y)
				rotations[child] = child:relativeTo(next.x, next.y)
				costs[child] = newCost
				queue:add(child)
			end
		end
	end
	local out = {}
	if not found then
		return out
	end
	local current = finish
	while current ~= start do
		table.insert(out, 1, current)
		local rotation = rotations[current] + 1
		current = tiles:getn(current.x + Geometry.d4xField[rotation], current.y + Geometry.d4yField[rotation])
	end
	return out
end

return keep({ Vars }, {
	["a path is the one that upstream's queue finds"] = function()
		withTiles()
		local rand = Rand.new(3)
		local found, none = 0, 0
		for round = 1, 60 do
			local width, height = rand:randomInt(1, 34), rand:randomInt(1, 27)
			local tiles = Tiles.new(width, height)
			tiles:fill()
			Vars.world = { tiles = tiles }
			-- A few costs only, so that most of the ranks are shared; in some rounds none at all.
			local kinds = round % 5
			local walls: { [any]: boolean } = {}
			local cost: { [any]: number } = {}
			for _, tile in tiles do
				walls[tile] = rand:chance(if round % 4 == 0 then 0.45 else 0.2)
				cost[tile] = if kinds == 0
					then 0
					elseif kinds == 1 then rand:randomInt(3)
					elseif kinds == 2 then rand:random(8)
					elseif kinds == 3 then (if rand:chance(0.5) then 0 else -0.0)
					else rand:randomInt(1) * 70
			end
			if round % 12 == 0 then
				cost[tiles:getn(width // 2, height // 2)] = 0 / 0
			end
			local function th(tile: any, _from: any): number
				return cost[tile]
			end
			local dh: any = if round % 3 == 0
				then function(): number
					return if kinds == 3 then -0.0 else 0
				end
				else Astar.manhattan
			local function passable(tile: any): boolean
				return not walls[tile]
			end
			local start = tiles:getn(rand:randomInt(width - 1), rand:randomInt(height - 1))
			local finish = tiles:getn(rand:randomInt(width - 1), rand:randomInt(height - 1))
			local want = plain(tiles, start, finish, th, dh, passable)
			local got = Astar.pathfind(start.x, start.y, finish.x, finish.y, th, dh, passable)
			assert.equal(got.size, #want, `round {round}: the length`)
			for i, tile in want do
				assert.truthy(got:get(i - 1) == tile, `round {round}: tile {i}`)
			end
			if #want > 0 then
				found += 1
			else
				none += 1
			end
		end
		assert.truthy(found > 20 and none > 5, `{found} found, {none} not`)
	end,

	["a host may rest during a long search"] = function()
		withTiles()
		local tiles = Tiles.new(60, 60)
		tiles:fill()
		Vars.world = { tiles = tiles }
		local rests = 0
		Threads.setRest(function()
			rests += 1
		end)
		local path = Astar.pathfind(0, 0, 59, 59, function(): number
			return 1
		end, function(): number
			return 0
		end, function(): boolean
			return true
		end)
		Threads.setRest(nil)
		assert.equal(path.size, 118)
		assert.truthy(rests >= 60 * 60 // 200, `{rests} rests`)
	end,
})
