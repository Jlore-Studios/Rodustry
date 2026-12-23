--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's two research trees (src/core/content/SerpuloTechTree.luau, ErekirTechTree.luau). ContentParity.spec holds
-- each node to upstream's. Here TechTree's node, nodeRoot and nodeProduce build both trees again, given only what
-- upstream's code gives them, and what they make is what upstream made; a node keeps what has been paid for it in the
-- settings as Java's does (data/upstream/vectors/liquids-techtree.json, tools/extract/VectorsLiquids.java).

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local ContentData = require("../../../src/core/content/ContentData")
local Core = require("../../../src/core/arc/Core")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Items = require("../../../src/core/content/Items")
local ObjectFloatMap = require("../../../src/core/arc/struct/ObjectFloatMap")
local Objectives: any = require("../../../src/core/game/Objectives")
local Planets = require("../../../src/core/content/Planets")
local SectorPreset = require("../../../src/core/type/SectorPreset")
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local TechTree = require("../../../src/core/content/TechTree")
local UnitTypes = require("../../../src/core/content/UnitTypes")
local Vars: any = require("../../../src/core/Vars")

local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-techtree.json"))

-- With before, as the content is before its init, which is when upstream builds the trees: Accelerator's init has it take
-- the items of the core it launches, for one.
local function build(before: boolean?)
	Vars.init()
	Vars.content:createBaseContent()
	if not before then
		Vars.content:init()
	end
end

-- An objective as text: its class and what it asks for.
local function text(o: any): string
	for name, class in Objectives do
		if getmetatable(o) == class then
			local about = o.content or o.preset or o.planet
			return `{name} {about.name}`
		end
	end
	error("not an objective", 0)
end

local function stacks(list: { any }): string
	local out = {}
	for i, stack in list do
		out[i] = `{stack.item.name} {stack.amount}`
	end
	return table.concat(out, ", ")
end

-- A tree, a line a node, in the order made.
local function describe(nodes: { any }): { string }
	local index: { [any]: number } = {}
	for i, node in nodes do
		index[node] = i
	end
	local out = {}
	for i, node in nodes do
		local objectives, children = {}, {}
		for _, o in node.objectives do
			table.insert(objectives, text(o))
		end
		for _, child in node.children do
			table.insert(children, tostring(index[child]))
		end
		out[i] = table.concat({
			node.content.name,
			tostring(node.name),
			`depth {node.depth}`,
			`parent {index[node.parent]}`,
			`root {index[node.rootNode]}`,
			`unlock {node.requiresUnlock}`,
			stacks(node.requirements),
			stacks(node.finishedRequirements),
			table.concat(objectives, ", "),
			table.concat(children, " "),
		}, " | ")
	end
	return out
end

-- The objectives that upstream's code gives a node: those of the node that its constructor and the builders don't add.
local function given(node: any): any
	local added: { [any]: boolean } = {}
	node.content:getDependencies(function(d: any)
		added[d] = true
	end)
	local parent = node.parent and node.parent.content
	local out = Seq.new()
	for i, o in node.objectives do
		local class = getmetatable(o)
		if class == Objectives.Research and added[o.content] then
			added[o.content] = nil
		elseif class == Objectives.Produce then
			assert.truthy(o.content == node.content, "a node produces its own content")
		elseif class == Objectives.SectorComplete and i == 0 and o.preset == parent then
			continue
		else
			out:add(o)
		end
	end
	return out
end

-- Builds the children of a node of the tree, with the builders, inside the one being made.
local function again(node: any)
	for _, child in node.children do
		local objectives = given(child)
		local function children()
			again(child)
		end
		if
			child.objectives:containsBoolf(function(o: any): boolean
				return getmetatable(o) == Objectives.Produce
			end)
		then
			if objectives.size > 0 then
				TechTree.nodeProduce(child.content, objectives, children)
			else
				TechTree.nodeProduce(child.content, children)
			end
		elseif child.content == UnitTypes.crawler then
			-- The one node whose requirements upstream's code gives.
			TechTree.node(child.content, child.requirements, children)
		elseif objectives.size > 0 then
			TechTree.node(child.content, objectives, children)
		elseif child.children.size > 0 then
			TechTree.node(child.content, children)
		else
			TechTree.node(child.content)
		end
	end
end

local function keyOf(node: any, i: number): string
	return `req-{node.content.name}-{node.requirements[i].item.name}`
end

return {
	["both trees load, each its planet's, and loading again starts over"] = function()
		build()
		build()
		assert.equal(TechTree.all.size, 375)
		assert.equal(TechTree.roots.size, 2)
		local serpulo, erekir = TechTree.roots:get(0), TechTree.roots:get(1)
		assert.equal(serpulo.name, "serpulo")
		assert.equal(erekir.name, "erekir")
		assert.truthy(Planets.serpulo.techTree == serpulo)
		assert.truthy(Planets.erekir.techTree == erekir)
		local count = 0
		for _, root in TechTree.roots do
			root:each(function(node: any)
				assert.truthy(node == TechTree.all:get(count), "a tree's nodes are in the order made")
				assert.truthy(node.content.techNodes:contains(node))
				assert.truthy(getmetatable(node) == TechTree.TechNode)
				count += 1
			end)
		end
		assert.equal(count, 375)
	end,

	["a tree's nodes share its root's cost multipliers"] = function()
		build()
		local serpulo, erekir = TechTree.roots:get(0), TechTree.roots:get(1)
		for _, root in TechTree.roots do
			root:each(function(node: any)
				assert.truthy(node.researchCostMultipliers == root.researchCostMultipliers)
			end)
		end
		assert.truthy(ObjectFloatMap.instanceOf(erekir.researchCostMultipliers))
		assert.equal(serpulo.researchCostMultipliers.size, 0)
		assert.equal(erekir.researchCostMultipliers.size, Vars.content:items().size)
		assert.near(erekir.researchCostMultipliers:get(Items.carbide, 1), 0.3, 1e-6)
		assert.near(erekir.researchCostMultipliers:get(Items.copper, 1), 0.9, 1e-6)
	end,

	["the builders make both trees again as upstream's code does"] = function()
		build(true)
		for at, name in { "serpulo", "erekir" } do
			local root = TechTree.roots:get(at - 1)
			local want: { any } = {}
			root:each(function(node: any)
				table.insert(want, node)
			end)
			local first = TechTree.all.size
			local function children()
				if name == "erekir" then
					(TechTree.context() :: any).researchCostMultipliers = root.researchCostMultipliers
				end
				again(root)
			end
			if name == "erekir" then
				TechTree.nodeRoot(name, root.content, true, children)
			else
				TechTree.nodeRoot(name, root.content, children)
			end
			local got = {}
			for i = first, TechTree.all.size - 1 do
				table.insert(got, TechTree.all:get(i))
			end
			local wantLines, gotLines = describe(want), describe(got)
			assert.equal(#gotLines, #wantLines)
			for i, line in wantLines do
				assert.equal(gotLines[i], line, `{name} {i}`)
			end
		end
	end,

	["what has been paid for a node is kept in the settings as Java keeps it"] = function()
		build()
		local before = Core.settings
		local ok, why = pcall(function()
			for n, case in java.settings do
				Core.settings = Settings.new()
				local node = TechTree.all:get(case.node)
				assert.equal(#node.requirements, #case.before)
				for i, amount in case.before do
					if amount >= 0 then
						Core.settings:put(keyOf(node, i), amount)
					end
				end
				local function kept(): { number }
					local out = {}
					for i in node.requirements do
						out[i] = Core.settings:getInt(keyOf(node, i), -1)
					end
					return out
				end

				node:setupRequirements(node.requirements)
				for i, stack in node.finishedRequirements do
					assert.truthy(stack.item == node.requirements[i].item)
					assert.equal(stack.amount, case.read[i], `case {n}: read`)
					stack.amount = case.paid[i]
				end
				node:save()
				assert.equal(kept(), case.saved, `case {n}: saved`)
				node:reset()
				assert.equal(kept(), case.reset, `case {n}: reset`)
			end
		end)
		Core.settings = before
		if not ok then
			error(why, 0)
		end
	end,

	["a game that has settings when it loads finds what has been paid"] = function()
		local before = Core.settings
		local ok, why = pcall(function()
			Core.settings = Settings.new()
			Core.settings:put("req-conveyor-copper", 3)
			build()
			assert.equal(stacks(TechTree.all:get(1).finishedRequirements), "copper 3")
		end)
		Core.settings = before
		if not ok then
			error(why, 0)
		end
	end,

	["a root's name comes from the bundle, or is its own"] = function()
		build()
		local before = Core.bundle
		Core.bundle = I18NBundle.createEmptyBundle()
		Core.bundle:getProperties():put("techtree.serpulo", "Serpulo!")
		local names = { TechTree.roots:get(0):localizedName(), TechTree.roots:get(1):localizedName() }
		Core.bundle = before
		assert.equal(names, { "Serpulo!", "erekir" })
	end,

	["an objective is one that can be asked whether it is complete"] = function()
		build()
		local sectors = 0
		for _, node in TechTree.all do
			for _, o in node.objectives do
				assert.truthy(type(o.complete) == "function", text(o))
				if o.preset ~= nil then
					assert.truthy(SectorPreset.instanceOf(o.preset))
					assert.equal(o:complete(), false, "no sector is taken in a new game")
					sectors += 1
				end
			end
		end
		assert.equal(sectors, 169)
	end,

	["there is no tree of another name"] = function()
		assert.errors(function()
			ContentData.loadTree("gier")
		end, "no tech tree gier")
	end,
}
