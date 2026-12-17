--!strict
-- Rodustry: original file (GPL-3.0).
-- TechTree (src/core/content/TechTree.luau): the builders over a small tree, the node's data and wiring, and the
-- Objectives, settings, bundle and icon paths erroring.

local assert = require("../../assert")
local Item = require("../../../src/core/type/Item")
local ItemStack = require("../../../src/core/type/ItemStack")
local ObjectFloatMap = require("../../../src/core/arc/struct/ObjectFloatMap")
local Seq = require("../../../src/core/arc/struct/Seq")
local SectorPreset = require("../../../src/core/type/SectorPreset")
local TechTree = require("../../../src/core/content/TechTree")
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

return {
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

	["dependencies wire a Research, which needs Objectives"] = function()
		local copper, lead = items()
		local withDeps: any = Item.new("dep")
		function withDeps:getDependencies(cons: (any) -> ())
			cons(lead)
		end
		assert.errors(function()
			TechNode.new(nil, withDeps, {})
		end, "Objectives")
		assert.equal(copper.techNode, nil)
	end,

	["a SectorPreset context needs Objectives, and Produce does too"] = function()
		local copper, lead = items()
		local preset = SectorPreset.new("groundZero")
		assert.errors(function()
			TechTree.nodeRoot("r", preset, function()
				TechTree.node(lead, function() end)
			end)
		end, "Objectives")
		assert.errors(function()
			TechTree.nodeProduce(copper, function() end)
		end, "Objectives")
	end,

	["localizedName and the icon need the bundle and rendering"] = function()
		local copper = items()
		local node = TechTree.node(copper)
		assert.errors(function()
			node:localizedName()
		end, "bundle")
		assert.errors(function()
			node:getIcon()
		end, "rendering")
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
