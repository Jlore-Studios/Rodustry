--!strict
-- Rodustry: original file (GPL-3.0).
-- TechTree (src/core/content/TechTree.luau): the builders over a small tree, the node's data and wiring, and its
-- objectives and icon, and the settings paths erroring without settings. TechTrees.spec has the game's own trees.

local assert = require("../../assert")
local Item = require("../../../src/core/type/Item")
local ItemStack = require("../../../src/core/type/ItemStack")
local ObjectFloatMap = require("../../../src/core/arc/struct/ObjectFloatMap")
local Objectives = require("../../../src/core/game/Objectives")
local Seq = require("../../../src/core/arc/struct/Seq")
local SectorPreset = require("../../../src/core/type/SectorPreset")
local TechTree = require("../../../src/core/content/TechTree")
local TextureRegion = require("../../../src/core/arc/graphics/g2d/TextureRegion") :: any
local Vars = require("../../../src/core/Vars")

local TechNode = TechTree.TechNode

-- Fresh items, so each test owns its content.
local function items(): (any, any, any)
	Vars.init()
	local copper = Item.new("copper")
	local lead = Item.new("lead")
	local thorium = Item.new("thorium")
	return copper, lead, thorium
end

local tests: { [string]: () -> () } = {
	["nodeRoot makes a root, and node nests under the context"] = function()
		local copper, lead, thorium = items()
		local root: any
		local child: any
		local grand: any
		TechTree.nodeRoot("serpulo", copper, function()
			root = TechTree.context()
			child = TechTree.node(lead, function()
				grand = TechTree.node(thorium, function() end)
			end)
		end)
		assert.equal(TechTree.context(), nil)
		assert.truthy(root ~= nil)
		assert.equal(root.name, "serpulo")
		assert.equal(root.requiresUnlock, false)
		assert.equal(root.depth, 0)
		assert.equal(root.parent, nil)
		assert.equal(root.rootNode, nil)
		assert.equal(root.content, copper)
		assert.truthy(copper.techNode == root)
		assert.equal(copper.techNodes.size, 1)
		assert.truthy(copper.techNodes:get(0) == root)

		assert.equal(child.parent, root)
		assert.equal(child.depth, 1)
		assert.truthy(child.rootNode == root)
		assert.truthy(root.children:contains(child))
		assert.equal(grand.parent, child)
		assert.equal(grand.depth, 2)
		assert.truthy(grand.rootNode == root)
		assert.truthy(child.children:contains(grand))

		assert.truthy(TechTree.roots:contains(root))
		assert.truthy(TechTree.all:contains(root))
		assert.truthy(TechTree.all:contains(child))
		assert.truthy(TechTree.all:contains(grand))
	end,

	["nodeRoot with requireUnlock sets it"] = function()
		local copper = items()
		local root: any
		TechTree.nodeRoot("erekir", copper, true, function()
			root = TechTree.context()
		end)
		assert.equal(root.name, "erekir")
		assert.equal(root.requiresUnlock, true)
	end,

	["node takes requirements, objectives, both, or neither"] = function()
		local copper, lead, thorium = items()
		local reqs = { ItemStack.new(lead, 10) }
		local n1 = TechTree.node(copper, reqs, function() end)
		assert.truthy(n1.requirements[1] == reqs[1])
		assert.equal(n1.objectives.size, 0)

		local objs = Seq.new({ "O" })
		local TechNode2: any = TechTree.node(lead, objs, function() end)
		assert.equal(TechNode2.objectives.size, 1)

		local n3 = TechTree.node(thorium, reqs, objs, function() end)
		assert.truthy(n3.requirements[1] == reqs[1])
		assert.equal(n3.objectives.size, 1)

		local n4 = TechTree.node(copper)
		assert.equal(#n4.requirements, 0)
		assert.equal(n4.objectives.size, 0)
	end,

	["requirements scale by the inherited multipliers"] = function()
		local copper, lead = items()
		local mults = ObjectFloatMap.new()
		mults:put(lead, 2)
		local parent = TechNode.new(nil, copper, {})
		parent.researchCostMultipliers = mults
		local child = TechNode.new(parent, lead, { ItemStack.new(lead, 10) })
		assert.equal(child.requirements[1].amount, 20)
		-- An item the map hasn't got costs what it does.
		assert.equal(TechNode.new(parent, lead, { ItemStack.new(copper, 7) }).requirements[1].amount, 7)
		-- The caller's stacks are untouched: the node copies them first.
		assert.truthy(parent.requirements ~= child.requirements)
	end,

	["finished requirements start at 0, and save and reset need settings"] = function()
		local copper, lead = items()
		local node = TechNode.new(nil, copper, { ItemStack.new(lead, 10) })
		assert.equal(#node.finishedRequirements, 1)
		assert.truthy(node.finishedRequirements[1].item == lead)
		assert.equal(node.finishedRequirements[1].amount, 0)
		assert.errors(function()
			TechTree.TechNode.save(node)
		end, "settings")
		assert.errors(function()
			node:reset()
		end, "settings")
	end,

	["each visits the node and every child, and remove unlinks"] = function()
		local copper, lead, thorium = items()
		local root = TechTree.nodeRoot("r", copper, function()
			TechTree.node(lead, function()
				TechTree.node(thorium, function() end)
			end)
		end)
		local seen = {}
		root:each(function(n: any)
			table.insert(seen, n.content.name)
		end)
		assert.equal(seen, { "copper", "lead", "thorium" })

		local child = root.children:get(0)
		assert.truthy(child.content.name == "lead")
		child:remove()
		assert.equal(root.children.size, 0)
		assert.truthy(TechTree.all:contains(child) == false)
	end,

	["addPlanet and addDatabaseTab reach every node"] = function()
		local copper, lead = items()
		local root = TechTree.nodeRoot("r", copper, function()
			TechTree.node(lead, function() end)
		end)
		root:addPlanet("serpulo")
		root:addDatabaseTab("tab")
		assert.truthy(copper.shownPlanets:contains("serpulo"))
		assert.truthy(lead.shownPlanets:contains("serpulo"))
		assert.truthy(copper.databaseTabs:contains("tab"))
		assert.truthy(lead.databaseTabs:contains("tab"))
	end,

	["dependencies wire a Research each"] = function()
		local copper, lead = items()
		local withDeps: any = Item.new("dep")
		function withDeps:getDependencies(cons: (any) -> ())
			cons(lead)
			cons(copper)
		end
		local node = TechNode.new(nil, withDeps, {})
		assert.equal(node.objectives.size, 2)
		for i, content in { lead, copper } do
			local objective = node.objectives:get(i - 1)
			assert.truthy(getmetatable(objective) == Objectives.Research)
			assert.truthy(rawequal(objective.content, content))
		end
	end,

	["a node under a SectorPreset needs the sector complete first, and nodeProduce adds a Produce"] = function()
		local copper, lead = items()
		local preset = SectorPreset.new("groundZero")
		local mine = Objectives.Research.new(copper)
		local child: any
		TechTree.nodeRoot("r", preset, function()
			child = TechTree.node(lead, Seq.with(mine), function() end)
		end)
		assert.equal(child.objectives.size, 2)
		assert.truthy(getmetatable(child.objectives:get(0)) == Objectives.SectorComplete)
		assert.truthy(rawequal(child.objectives:get(0).preset, preset))
		assert.truthy(rawequal(child.objectives:get(1), mine))

		-- One that already names the sector is left alone.
		local named = Objectives.SectorComplete.new(preset)
		TechTree.nodeRoot("r2", preset, function()
			child = TechTree.node(lead, Seq.with(named), function() end)
		end)
		assert.equal(child.objectives.size, 1)
		assert.truthy(rawequal(child.objectives:get(0), named))

		local produced = TechTree.nodeProduce(copper, function() end)
		assert.equal(produced.objectives.size, 1)
		assert.truthy(getmetatable(produced.objectives:get(0)) == Objectives.Produce)
		assert.truthy(rawequal(produced.objectives:get(0).content, copper))

		-- With objectives of its own, those come first, and its children are made too.
		produced = TechTree.nodeProduce(copper, Seq.with(mine), function()
			child = TechTree.node(lead)
		end)
		assert.equal(produced.objectives.size, 2)
		assert.truthy(rawequal(produced.objectives:get(0), mine))
		assert.truthy(getmetatable(produced.objectives:get(1)) == Objectives.Produce)
		assert.truthy(child.parent == produced)
	end,

	["a node's icon is its own, or its content's"] = function()
		local copper = items()
		local node = TechTree.node(copper)
		local region = TextureRegion.new()
		region.width, region.height = 40, 24
		copper.uiIcon = region
		local icon = node:getIcon()
		assert.equal(icon:getRegion(), region)
		assert.equal({ icon:getMinWidth(), icon:getMinHeight() }, { 40, 24 })
		node.icon = "an icon"
		assert.equal(node:getIcon(), "an icon")
	end,

	["a detached node skips the content wiring"] = function()
		local node = TechNode.new(nil, nil, nil)
		assert.equal(node.parent, nil)
		assert.equal(node.content, nil)
		assert.equal(node.depth, 0)
		assert.equal(#node.requirements, 0)
		assert.equal(#node.finishedRequirements, 0)
		assert.truthy(TechTree.all:contains(node))
	end,
}

-- Each test takes its nodes off the tree again: specs after this one run in the same process, and look through all of it.
for name, test in tests do
	tests[name] = function()
		local all, roots = TechTree.all:copy(), TechTree.roots:copy()
		local ok, err = pcall(test)
		TechTree.all:set(all)
		TechTree.roots:set(roots)
		if not ok then
			error(err, 0)
		end
	end
end

return tests
