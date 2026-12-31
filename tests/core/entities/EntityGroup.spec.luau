--!strict
-- Rodustry: original file (GPL-3.0).
-- EntityGroup (src/core/entities/EntityGroup.luau) against Java's (data/upstream/vectors/entity-groups.json): adding,
-- removing by entity and by index, visiting while an entity is removed, and the indices it hands out; then a
-- quadtree's answers in order. What Java's vectors don't reach is checked on its own.

local assert = require("../../assert")
local entities = require("../../entities")
local EffectState = require("../../../src/core/entities/EffectState")
local EntityGroup = require("../../../src/core/entities/EntityGroup")
local EntityProcess = require("../../../src/core/entities/EntityProcess")
local HitboxComp = require("../../../src/core/entities/comp/HitboxComp")
local Intersector: any = require("../../../src/core/arc/math/geom/Intersector")
local LateTree: any = require("../../../src/core/entities/LateTree")
local QuadTree = require("../../../src/core/arc/math/geom/QuadTree")
local Rand = require("../../../src/core/arc/math/Rand")
local Rect = require("../../../src/core/arc/math/geom/Rect")

local vectors = entities.vectors("groups")

local Box = EntityProcess.define({ name = "Box", value = { HitboxComp }, excludeGroups = { "all" } })

local function ids(group: any): { number }
	local out = {}
	for i = 0, group:size() - 1 do
		table.insert(out, group:index(i).id)
	end
	return out
end

local function filled(count: number, mapping: boolean?): (any, { any })
	local group, made = EntityGroup.new(false, mapping == true), {}
	for i = 1, count do
		made[i] = { id = i, updates = 0 }
		made[i].update = function(self: any)
			self.updates += 1
		end
		group:add(made[i])
	end
	return group, made
end

return {
	["add, remove and each are Java's, step by step"] = function()
		local changes: { { number } } = {}
		local group = EntityGroup.new(false, true, function(e: any, i: number)
			table.insert(changes, { e.id, i })
		end)
		local made = {}
		for i = 0, 29 do
			made[i] = EffectState.create()
			made[i].id = i
		end
		for n, step in vectors.steps do
			table.clear(changes)
			local op, which, arg = step[1], step[2], step[3]
			local e = made[which]
			local isIn = group:contains(function(o: any)
				return o == e
			end)
			local result: any = 0
			if op <= 2 then
				if not isIn then
					result = group:addIndex(e)
				end
			elseif op == 3 then
				group:remove(e)
			elseif op == 4 then
				if isIn then
					group:removeIndex(e, arg)
				end
			elseif op == 5 then
				result = {}
				group:each(function(o: any)
					table.insert(result, o.id)
					if o == e then
						local at = group:rawSeq():indexOf(made[arg])
						if which % 2 == 0 and at ~= -1 then
							group:removeIndex(made[arg], at)
						else
							group:remove(made[arg])
						end
					end
				end)
			elseif op == 6 then
				result = {}
				group:each(function(o: any)
					return o.id % 3 ~= 0
				end, function(o: any)
					table.insert(result, o.id)
				end)
			else
				result = if group:getByID(which) == nil then 0 else 1
			end
			assert.equal(result, step[4], `step {n}: result`)
			assert.equal(ids(group), step[5], `step {n}: entities`)
			assert.equal(changes, step[6], `step {n}: indices`)
		end
	end,

	["intersect finds Java's entities in Java's order"] = function()
		local group = EntityGroup.new(true, false)
		group:resize(0, 0, 400, 400)
		for i, row in vectors.boxes do
			local box = Box.create()
			box.id = i - 1
			box.hitSize, box.x, box.y = entities.floats(row)
			group:add(box)
		end
		group:updatePhysics()
		for i, query in vectors.queries do
			local x, y, w, h = entities.floats({ table.unpack(query, 1, 4) })
			local found = {}
			group:intersect(x, y, w, h):each(function(box: any)
				table.insert(found, box.id)
			end)
			assert.equal(found, query[5], `query {i}`)
			local seen = {}
			group:intersect(x, y, w, h, function(box: any)
				table.insert(seen, box.id)
			end)
			assert.equal(seen, query[5], `query {i}, visited`)
			local first = nil
			local any = group:intersectBoolf(x, y, w, h, function(box: any)
				first = box.id
				return true
			end)
			assert.equal(any, #query[5] > 0, `query {i}, any`)
			assert.equal(first, query[5][1], `query {i}, first`)
		end
	end,

	["a tree that is asked late is the one that updatePhysics would have filled"] = function()
		LateTree.live = false
		local rand = Rand.new(7)
		local group = EntityGroup.new(true, false)
		group:resize(0, 0, 400, 400)
		local made = {}
		local function place(box: any)
			box.x, box.y, box.hitSize = rand:random(400), rand:random(400), rand:random(30)
		end
		for i = 1, 60 do
			made[i] = Box.create()
			made[i].id = i
			place(made[i])
			group:addIndex(made[i])
		end
		for round = 1, 6 do
			local at = QuadTree.new(Rect.new(0, 0, 400, 400))
			at:fill(group:rawSeq())
			group:updatePhysics()
			-- By the time that it is asked, some have moved, one has left and one has come.
			for i = 1, 60, 3 do
				place(made[i])
			end
			group:removeIndex(made[round * 7], group:rawSeq():indexOf(made[round * 7]))
			local late = Box.create()
			late.id = 100 + round
			place(late)
			group:addIndex(late)

			local where = {}
			for i, box in made do
				where[i] = { box.x, box.y, box.hitSize }
			end
			for _ = 1, 20 do
				local x, y, size = rand:random(400), rand:random(400), rand:random(200)
				local expected, found = {}, {}
				at:intersect(x, y, size, size, function(box: any)
					table.insert(expected, box.id)
				end)
				group:intersect(x, y, size, size, function(box: any)
					table.insert(found, box.id)
				end)
				assert.equal(found, expected, `round {round}`)
			end
			assert.equal(group:tree().totalObjects, at.totalObjects, `round {round}: how many`)
			for i, box in made do
				assert.equal({ box.x, box.y, box.hitSize }, where[i], `round {round}: {i} is where it was`)
			end
		end
		-- One that is resized is empty until the next updatePhysics.
		group:updatePhysics()
		group:resize(0, 0, 400, 400)
		assert.equal(group:tree().totalObjects, 0, "resized")
	end,

	["a live tree has what is in the group as it is asked, where that is by then, and nobody is noted before"] = function()
		local rand = Rand.new(9)
		local group = EntityGroup.new(true, false)
		group:resize(0, 0, 400, 400)
		local made = {}
		for i = 1, 60 do
			local box = Box.create()
			box.id, box.x, box.y, box.hitSize = i, rand:random(400), rand:random(400), rand:random(30)
			box.team, (box :: any).type = i % 2, { absorbable = true }
			made[i] = box
			group:addIndex(box)
		end
		LateTree.live = true
		local ok, why = pcall(function()
			for round = 1, 6 do
				group:updatePhysics()
				assert.equal(group.late.entities.size, 0)
				for i = round, 60, 3 do
					made[i].x, made[i].y = rand:random(400), rand:random(400)
				end
				group:removeIndex(made[round * 7], group:rawSeq():indexOf(made[round * 7]))
				-- Those that a force field takes, as many as are in it, though each goes as it is taken.
				local want, taken = {}, {}
				for i = 0, group:size() - 1 do
					local box = group:index(i)
					if box.team ~= 1 and Intersector.isInRegularPolygon(6, 200, 200, 90, 15, box.x, box.y) then
						table.insert(want, box.id)
					end
				end
				LateTree.shield(group.late, group, 1, 6, 200, 200, 90, 15, function(box: any)
					table.insert(taken, box.id)
					if #taken % 2 == 0 then
						group:removeIndex(box, group:rawSeq():indexOf(box))
					end
				end)
				table.sort(want)
				table.sort(taken)
				assert.truthy(#want > 2 or round > 2, `{#want} in the field`)
				assert.equal(taken, want, `round {round}`)
				local now = QuadTree.new(Rect.new(0, 0, 400, 400))
				now:fill(group:rawSeq())
				local expected, found = {}, {}
				now:intersect(50, 50, 200, 200, function(box: any)
					table.insert(expected, box.id)
				end)
				group:intersect(50, 50, 200, 200, function(box: any)
					table.insert(found, box.id)
				end)
				assert.equal(found, expected, `round {round}`)
			end
		end)
		LateTree.live = false
		assert.truthy(ok, tostring(why))
	end,

	["update visits everything once, or what a filter lets through"] = function()
		local group, made = filled(3)
		group:update()
		group:update(function(e: any)
			return e.id == 2
		end)
		assert.equal({ made[1].updates, made[2].updates, made[3].updates }, { 1, 2, 1 })
	end,

	["update goes on right when an entity removes itself"] = function()
		local group, made = filled(4)
		made[2].update = function(self: any)
			self.updates += 1
			group:remove(self)
		end
		group:update()
		-- the last entity took the second's place, and is still updated
		assert.equal({ made[1].updates, made[2].updates, made[3].updates, made[4].updates }, { 1, 1, 1, 1 })
		assert.equal(ids(group), { 1, 4, 3 })
	end,

	["clear removes every entity without the group losing its place"] = function()
		local group, made = filled(3, true)
		local removed = {}
		for _, e in made do
			e.remove = function(self: any)
				table.insert(removed, self.id)
				group:remove(self)
			end
		end
		group:clear()
		assert.equal(removed, { 1, 2, 3 })
		assert.truthy(group:isEmpty())
		assert.equal(group:getByID(1), nil)
	end,

	["ids, copies and searches"] = function()
		local group, made = filled(4, true)
		assert.equal(group:checkIDCollisions().size, 0)
		made[4].id = 2
		assert.truthy(group:checkIDCollisions():first() == made[4])
		assert.equal(group:copy().size, 4)
		assert.equal(
			group:count(function(e: any)
				return e.id == 2
			end),
			2
		)
		assert.truthy(group:find(function(e: any)
			return e.id == 3
		end) == made[3])
		assert.truthy(group:first() == made[1])
		group:sort(function(a: any, b: any): number
			return b.id - a.id
		end)
		assert.equal(group:index(0).id, 3)

		local next = EntityGroup.nextId()
		EntityGroup.checkNextId(next + 10)
		assert.equal(EntityGroup.nextId(), next + 11)
		EntityGroup.checkNextId(0)
		assert.equal(EntityGroup.nextId(), next + 12)
	end,

	["a group says what it wasn't made for"] = function()
		local group = EntityGroup.new(false, false)
		for name, call in
			{
				quadtrees = function()
					group:tree()
				end,
				Mapping = function()
					group:getByID(1)
				end,
				["Cannot add a null"] = function()
					group:add(nil)
				end,
			} :: { [string]: () -> () }
		do
			local ok, err = pcall(call)
			assert.truthy(not ok and string.find(tostring(err), name, 1, true) ~= nil, `{name}: {err}`)
		end
		assert.equal({ group:useTree(), group:mappingEnabled() }, { false, false })
	end,
}
