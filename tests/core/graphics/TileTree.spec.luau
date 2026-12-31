--!strict
-- Rodustry: original file (GPL-3.0).
-- The tree of what doesn't move (src/core/graphics/TileTree.luau), against a QuadTree. Each thing that a node keeps was left in place
-- once where it is dropped, and this failed.
local assert = require("../../assert")
local QuadTree = require("../../../src/core/arc/math/geom/QuadTree")
local Rand = require("../../../src/core/arc/math/Rand")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local Seq = require("../../../src/core/arc/struct/Seq")
local TileTree = require("../../../src/core/graphics/TileTree")

local function box(x: number, y: number, w: number, h: number): any
	return {
		x = x,
		y = y,
		w = w,
		h = h,
		hitbox = function(self: any, out: Rect.Rect)
			out:set(self.x, self.y, self.w, self.h)
		end,
	}
end

return {
	["it gives what any other does, in its order, and asks little of what lies well inside"] = function()
		local asked = 0
		local Still: any = setmetatable({}, TileTree)
		Still.__index = Still
		function Still.new(bounds: Rect.Rect): any
			return setmetatable(TileTree.new(bounds), Still)
		end
		function Still.newChild(_self: any, rect: Rect.Rect): any
			return Still.new(rect)
		end
		function Still.hitbox(self: any, item: any)
			asked += 1
			item:hitbox(self.tmp)
		end

		local rand = Rand.new(0, 5)
		local still, plain = Still.new(Rect.new(0, 0, 640, 480)), QuadTree.new(Rect.new(0, 0, 640, 480))
		local items = {}
		-- What stands on tiles, some of it of no size, or over the world's edge.
		local function put(n: number)
			local size = rand:randomInt(6) * 8
			local item = box(rand:randomInt(80) * 8 - size / 2, rand:randomInt(60) * 8 - size / 2, size, size)
			item.id = n
			items[n] = item
			still:insert(item)
			plain:insert(item)
		end
		for n = 1, 1500 do
			put(n)
		end
		local told = 0
		local function codeOf(id: number): number
			return id % 3
		end
		local got: { number } = {}
		local asks = {
			code = function(item: any): number
				told += 1
				return codeOf(item.id)
			end,
			make = function(node: any, whole: boolean): { number }
				local ids = {}
				node:each(whole, function(item: any)
					told += 1
					if codeOf(item.id) ~= 0 then
						table.insert(ids, item.id)
					end
				end)
				return ids
			end,
			out = function(item: any, code: number)
				assert.equal(code, codeOf(item.id))
				table.insert(got, item.id)
			end,
			part = function(ids: { number })
				table.move(ids, 1, #ids, #got + 1, got)
			end,
		}
		for round = 1, 300 do
			if round % 100 == 0 then
				-- All are taken out, and all but a few put in again, one by one or at once.
				local list = Seq.new(false)
				for n = 8, #items do
					-- insert leaves out what is outside of the tree, and fill doesn't.
					if still.bounds:overlaps(items[n].x, items[n].y, items[n].w, items[n].h) then
						list:add(items[n])
					end
				end
				if round == 100 then
					still:clear()
					plain:clear()
					still:intersect(-100, -100, 900, 900, function()
						error("a tree that was cleared has something")
					end)
					still:insert(items[1])
					local left = 0
					still:intersect(-100, -100, 900, 900, function(item: any)
						assert.truthy(rawequal(item, items[1]))
						left += 1
					end)
					assert.equal(left, still.totalObjects)
				end
				still:fill(list)
				plain:fill(list)
				for n = 1, 7 do
					put(n)
				end
			end
			local n = rand:randomInt(#items - 1) + 1
			still:remove(items[n])
			plain:remove(items[n])
			put(n)
			local x, y = rand:randomInt(90) * 8 - 40, rand:randomInt(70) * 8 - 40
			local w, h = rand:randomInt(60) * 8, rand:randomInt(60) * 8
			table.clear(got)
			local want = {}
			still:intersect(x, y, w, h, function(item: any)
				table.insert(got, item.id)
			end)
			plain:intersect(x, y, w, h, function(item: any)
				table.insert(want, item.id)
			end)
			assert.equal(table.concat(got, " "), table.concat(want, " "), `round {round}`)
			-- With what is kept of each until it comes or goes, and those left out that are nothing.
			local some = {}
			for _, id in want do
				if codeOf(id) ~= 0 then
					table.insert(some, id)
				end
			end
			table.clear(got)
			still:gather(Rect.new(x, y, w, h), asks)
			assert.equal(table.concat(got, " "), table.concat(some, " "), `round {round}, of what is kept`)
			local list, plainList = Seq.new(false), Seq.new(false)
			still:intersect(Rect.new(x, y, w, h), list)
			plain:intersect(Rect.new(x, y, w, h), plainList)
			assert.equal(list.size, plainList.size)
		end
		still:clear()
		plain:clear()
		for n = 1, 1500 do
			put(n)
		end
		asked = 0
		local count = 0
		still:intersect(-100, -100, 900, 900, function()
			count += 1
		end)
		assert.equal(count, still.totalObjects)
		assert.truthy(asked < count / 4, `{asked} of {count}`)

		-- A view that moves while nothing comes or goes: each is asked what it is once for its node, and once for all that the node has.
		told, asked = 0, 0
		table.clear(got)
		for x = 0, 300, 4 do
			still:gather(Rect.new(x, 40, 320, 300), asks)
		end
		assert.truthy(#got > 20000, `{#got} in sight`)
		assert.truthy(told <= count * 2 and asked <= count, `{told} and {asked} times for {count}`)
	end,
}
