--!strict
-- Rodustry: original file (GPL-3.0).
-- Replays data/upstream/vectors/quadtree.json, tools/extract/Vectors.java's quadTree(): scripts of random steps on a
-- QuadTree or an IntQuadTree of 40 boxes. After each step that can change the tree, its shape must be Java's (each
-- node's leaf flag, totalObjects and objects in order, then its children); each query must find what Java's found, in
-- the order Java's found it; and at the end every node's bounds must be Java's, to the bit. Its calls are
-- getFittingChild's, for boxes on, beside and across a node's midlines. QuadTree's spec and IntQuadTree's share it.

local fs = require("@lune/fs")
local calls = require("./calls")
local json = require("../tools/json")
local IntQuadTree = require("../src/core/arc/math/geom/IntQuadTree")
local IntSeq = require("../src/core/arc/struct/IntSeq")
local QuadTree = require("../src/core/arc/math/geom/QuadTree")
local Rect = require("../src/core/arc/math/geom/Rect")
local Seq = require("../src/core/arc/struct/Seq")

local quadtrees = {}

local scratch = buffer.create(4)

local function bits(f: number): number
	buffer.writef32(scratch, 0, f)
	return buffer.readu32(scratch, 0)
end

local function floats(v: { any }): { number }
	local out = {}
	for i, b in v do
		out[i] = calls.float(b)
	end
	return out
end

-- A QuadTree object, as Vectors.java's Box: its hitbox is the box it holds.
local Box = {}
Box.__index = Box

function Box.hitbox(self: any, out: Rect.Rect)
	out:set(self.x, self.y, self.w, self.h)
end

local function setBox(box: any, v: { number })
	box.x, box.y, box.w, box.h = v[1], v[2], v[3], v[4]
end

-- The shape Vectors.java's shape() writes: L or N, totalObjects, the objects' ids, then the children if made.
local function shape(t: any, ints: boolean): string
	local ids = table.create(t.objects.size)
	for i = 1, t.objects.size do
		local item = t.objects.items[i]
		ids[i] = tostring(if ints then item else item.id)
	end
	local s = `{if t.leaf then "L" else "N"}{t.totalObjects}[{table.concat(ids, ",")}]`
	if t.botLeft ~= nil then
		s ..= `({shape(t.botLeft, ints)}{shape(t.botRight, ints)}{shape(t.topLeft, ints)}{shape(t.topRight, ints)})`
	end
	return s
end

local function nodes(t: any): string
	local b = t.bounds
	local s = `<{bits(b.x)} {bits(b.y)} {bits(b.width)} {bits(b.height)}`
	if t.botLeft ~= nil then
		s ..= nodes(t.botLeft) .. nodes(t.botRight) .. nodes(t.topLeft) .. nodes(t.topRight)
	end
	return s .. ">"
end

local vectors = json.decode(fs.readFile("data/upstream/vectors/quadtree.json"))

-- Replays every scenario of the kind given (ints: IntQuadTree's), and returns its failures.
function quadtrees.replay(ints: boolean): { string }
	local failures = {}
	for n, scenario in vectors.scenarios do
		if scenario.ints ~= ints then
			continue
		end
		local objs = {}
		for i, v in scenario.boxes do
			local box = setmetatable({ id = i - 1 }, Box)
			setBox(box, floats(v))
			objs[i] = box
		end
		local b = floats(scenario.bounds)
		local tree: any
		if ints then
			tree = IntQuadTree.new(Rect.new(b[1], b[2], b[3], b[4]), function(id: number, out: Rect.Rect)
				objs[id + 1]:hitbox(out)
			end)
		else
			tree = QuadTree.new(Rect.new(b[1], b[2], b[3], b[4]))
		end
		local function obj(id: number): any
			return if ints then id else objs[id + 1]
		end
		local function idOf(item: any): string
			return tostring(if ints then item else item.id)
		end

		for s, step in scenario.steps do
			local where = `scenario {n} step {s} ({step.op})`
			local op = step.op
			local found = {}
			local function record(item: any)
				table.insert(found, idOf(item))
			end
			local result: any = nil
			if op == "insert" then
				tree:insert(obj(step.id))
			elseif op == "remove" then
				result = tree:remove(obj(step.id))
			elseif op == "move" then
				setBox(objs[step.id + 1], floats(step.box))
			elseif op == "fill" then
				local list = Seq.new()
				for _, id in step.ids do
					list:add(objs[id + 1])
				end
				tree:fill(list)
			elseif op == "clear" then
				tree:clear()
			else
				local q = floats(step.rect)
				local x, y, w, h = q[1], q[2], q[3], q[4]
				if op == "intersect" then
					tree:intersect(x, y, w, h, record)
				elseif op == "intersectRect" then
					tree:intersect(Rect.new(x, y, w, h), record)
				elseif op == "intersectSeq" or op == "intersectRectSeq" or op == "getObjects" then
					local out: any = if ints then IntSeq.new() else Seq.new()
					if op == "intersectSeq" then
						tree:intersect(x, y, w, h, out)
					elseif op == "intersectRectSeq" then
						tree:intersect(Rect.new(x, y, w, h), out)
					else
						tree:getObjects(out)
					end
					for i = 1, out.size do
						record(out.items[i])
					end
				elseif op == "any" then
					result = tree:any(x, y, w, h)
				elseif op == "intersectBoolf" then
					result = tree:intersectBoolf(x, y, w, h, function(item: any): boolean
						record(item)
						return item.id == step.stop
					end)
				elseif op == "find" then
					local first = tree:find(x, y, w, h, function(item: any): boolean
						record(item)
						return item.id == step.stop
					end)
					result = if first == nil then -1 else first.id
				else
					error(`unknown step {op}`)
				end
				local want = {}
				for i, id in step.found do
					want[i] = tostring(id)
				end
				local got, expected = table.concat(found, ","), table.concat(want, ",")
				if got ~= expected then
					table.insert(failures, `{where}: found {got}, Java found {expected}`)
				end
			end
			local wantResult = if step.out ~= nil then step.out else step.result
			if wantResult ~= nil and result ~= wantResult then
				table.insert(failures, `{where}: returned {result}, Java {wantResult}`)
			end
			if step.shape ~= nil then
				local got = shape(tree, ints)
				if got ~= step.shape then
					table.insert(failures, `{where}: shape {got}, Java's {step.shape}`)
					break -- every later step would differ too
				end
			end
		end
		local got = nodes(tree)
		if got ~= scenario.nodes then
			table.insert(failures, `scenario {n}: bounds {got}, Java's {scenario.nodes}`)
		end
	end
	return failures
end

local rectType: calls.Type = {
	decode = function(v: any): any
		return Rect.new(calls.float(v[1]), calls.float(v[2]), calls.float(v[3]), calls.float(v[4]))
	end,
}

-- Replays the getFittingChild calls (Java's QuadTree's, the same code as IntQuadTree's) on a tree made by make from
-- the node's bounds, its children stood in for by 0 to 3 (botLeft, botRight, topLeft, topRight), and returns the
-- failures. -1 is no child.
function quadtrees.fittingChild(make: (Rect.Rect) -> any): { string }
	local module = {
		getFittingChild = function(bounds: Rect.Rect, box: Rect.Rect): number
			local tree = make(bounds)
			tree.botLeft, tree.botRight, tree.topLeft, tree.topRight = 0, 1, 2, 3
			local child = tree:getFittingChild(box)
			return if child == nil then -1 else child
		end,
	}
	local failures = calls.replay(module, vectors.calls, { types = { B = rectType } })
	return failures
end

-- Wraps every function of a class so a call counts, runs body, puts them back and returns the names never called.
function quadtrees.uncalled(class: any, body: () -> ()): { string }
	local saved, called = {}, {}
	for name, value in class do
		if type(value) == "function" then
			saved[name] = value
			class[name] = function(...)
				called[name] = true
				return value(...)
			end
		end
	end
	local ok, err = pcall(body)
	for name, value in saved do
		class[name] = value
	end
	if not ok then
		error(err, 0)
	end
	local missing = {}
	for name in saved do
		if not called[name] then
			table.insert(missing, name)
		end
	end
	table.sort(missing)
	return missing
end

return table.freeze(quadtrees)
