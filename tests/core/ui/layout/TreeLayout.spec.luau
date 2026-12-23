--!strict
-- Rodustry: original file (GPL-3.0).
-- The tree layouts (src/core/ui/layout): trees Java laid out (data/upstream/vectors/treelayout.json, from
-- tools/extract/VectorsUi.java) with RowTreeLayout, RadialTreeLayout and BranchTreeLayout at each root location and
-- alignment, laid out again by the port. Every position, level size and bound is the same float.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local BranchTreeLayout = require("../../../../src/core/ui/layout/BranchTreeLayout")
local Num = require("../../../../src/core/java/Num")
local RadialTreeLayout = require("../../../../src/core/ui/layout/RadialTreeLayout")
local RowTreeLayout = require("../../../../src/core/ui/layout/RowTreeLayout")
local TreeLayout = require("../../../../src/core/ui/layout/TreeLayout")

local float = Num.intBitsToFloat

local vectors = json.decode(fs.readFile("data/upstream/vectors/treelayout.json"))
local cases = vectors.cases

-- A case's tree, node 0 first, its sizes scaled.
local function nodes(case: any, scale: number): { any }
	local out: { any } = {}
	for i in case.parents do
		local node = TreeLayout.TreeNode.new()
		node.width = float(case.widths[i]) * scale
		node.height = float(case.heights[i]) * scale
		node.children = if case.nulls then nil else {}
		out[i] = node
	end
	for i, parent in case.parents do
		if parent ~= -1 then
			local above = out[parent + 1]
			above.children = above.children or {}
			table.insert(above.children, out[i])
			out[i].parent = above
		end
	end
	return out
end

-- got must be the float want's bits are, already rounded.
local function check(failures: { string }, label: string, got: number, want: number)
	local x = float(want)
	if got ~= x or 1 / got ~= 1 / x then
		table.insert(failures, `{label}: {got}, not {x}`)
	end
end

local function replay(wanted: { [string]: boolean }): ({ string }, number)
	local failures: { string } = {}
	local count = 0
	for c, case in cases do
		local branch: any
		for _, want in case.layouts do
			local layout: any
			local scale = 1
			if want.layout == "row" then
				layout = RowTreeLayout.new()
			elseif want.layout == "radial" then
				layout = RadialTreeLayout.new()
			elseif want.layout == "branch" then
				branch = BranchTreeLayout.new()
				branch.rootLocation = (BranchTreeLayout.TreeLocation :: any)[want.location]
				branch.alignment = (BranchTreeLayout.TreeAlignment :: any)[want.alignment]
				branch.gapBetweenLevels = float(want.levels)
				branch.gapBetweenNodes = float(want.nodes)
				layout = branch
			else
				-- branchAgain: the layout before it, on the tree at half its size.
				layout = branch
				scale = 0.5
			end
			local tree = nodes(case, scale)
			layout:layout(tree[1])
			if not wanted[want.layout] then
				continue
			end
			count += 1
			local label = `case {c} {want.layout} {want.location} {want.alignment}`
			for i, node in tree do
				check(failures, `{label} x of {i - 1}`, node.x, want.x[i])
				check(failures, `{label} y of {i - 1}`, node.y, want.y[i])
				if want.numbers then
					assert.equal(node.number, want.numbers[i], `{label} number of {i - 1}`)
					assert.equal(node.leaves, want.leaves[i], `{label} leaves of {i - 1}`)
				end
			end
			if want.bounds then
				local r = layout:getBounds()
				check(failures, `{label} bounds.x`, r.x, want.bounds[1])
				check(failures, `{label} bounds.y`, r.y, want.bounds[2])
				check(failures, `{label} bounds.width`, r.width, want.bounds[3])
				check(failures, `{label} bounds.height`, r.height, want.bounds[4])
				assert.equal(layout:getLevelCount(), #want.sizes, label)
				for i, size in want.sizes do
					check(failures, `{label} level {i - 1}`, layout:getSizeOfLevel(i - 1), size)
				end
			end
		end
	end
	return failures, count
end

return {
	["new layouts and nodes start as Java's do"] = function()
		local want = vectors.defaults
		local layout = BranchTreeLayout.new()
		assert.equal(layout.rootLocation.name, want.location)
		assert.equal(layout.alignment.name, want.alignment)
		assert.equal(layout.gapBetweenLevels, float(want.levels))
		assert.equal(layout.gapBetweenNodes, float(want.nodes))
		for i, name in want.locations do
			assert.equal((BranchTreeLayout.TreeLocation :: any)[name].ordinal, i - 1)
		end
		for i, name in want.alignments do
			assert.equal((BranchTreeLayout.TreeAlignment :: any)[name].ordinal, i - 1)
		end
		local r = layout:getBounds()
		for i, value in { r.x, r.y, r.width, r.height } do
			assert.equal(value, float(want.bounds[i]), `bounds {i}`)
		end
		local radial = RadialTreeLayout.new()
		assert.equal(radial.startRadius, float(want.radial[1]))
		assert.equal(radial.delta, float(want.radial[2]))
		local node: any = TreeLayout.TreeNode.new()
		for name, value in want.node do
			assert.equal(node[name], value, name)
		end
	end,

	["RowTreeLayout places every node where Java does"] = function()
		local failures, count = replay({ row = true })
		assert.truthy(count >= 24, `{count} trees`)
		assert.none(failures, "positions")
	end,

	["RadialTreeLayout places every node where Java does"] = function()
		local failures, count = replay({ radial = true })
		assert.truthy(count >= 24, `{count} trees`)
		assert.none(failures, "positions")
	end,

	["BranchTreeLayout places every node where Java does, at every location and alignment"] = function()
		local failures, count = replay({ branch = true, branchAgain = true })
		assert.truthy(count >= 480, `{count} trees`)
		assert.none(failures, "positions")
	end,

	["a level BranchTreeLayout doesn't have errors"] = function()
		local layout = BranchTreeLayout.new()
		assert.errors(function()
			layout:getSizeOfLevel(-1)
		end, "level must be >= 0")
		assert.errors(function()
			layout:getSizeOfLevel(0)
		end, "level must be < levelCount")
	end,
}
