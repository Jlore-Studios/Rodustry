--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/TechTree.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: the tree builders and the node data; no settings, bundle, icons or saves.

-- The research trees: serpulo's, erekir's. ContentData builds the base game's nodes from the dump
-- (src/core/content/data/techtree.luau) as TechNodes; the tree loaders (SerpuloTechTree, ErekirTechTree) build them
-- with nodeRoot and node when they land.
--
-- The translation:
--   - context is a module-local, read by TechTree.context().
--   - node(content, children), node(content, requirements, children), node(content, requirements, objectives,
--     children), node(content, objectives, children) and node(content) are one node(content, a?, b?, c?), told apart
--     by their arguments: a function is the children, a Seq the objectives, a Luau array the requirements.
--     nodeRoot(name, content, children) and nodeRoot(name, content, requireUnlock, children) are one
--     nodeRoot(name, content, requireUnlock?, children), and nodeProduce(content, children) and
--     nodeProduce(content, objectives, children) one nodeProduce(content, objectives?, children).
--   - TechNode(parent, content, requirements) tolerates nils for ContentData, which makes each node detached and
--     finish fills: a nil parent is a root's, a nil content skips the dependency wiring and the techNode assignment
--     (a stand-in's), and nil requirements are none. The builders always pass all three.
--   - A Research objective, a SectorComplete objective and a Produce objective come from the Objectives classes
--     through ContentData, as Block's researchRequirements does: until they are ported, wiring a dependency errors
--     "not yet ported (Objectives)".
--   - The children run under pcall so a throwing child restores the context: upstream leaves it set, which only
--     matters if loading continued after an error, which it never does.
--   - setupRequirements reads no settings (there are none yet): finished requirements start at 0, as they do with
--     fresh settings, which is what the dump holds.
--   - The node's icon() shares its name with the icon field, so it is getIcon (CLAUDE.md, rule 3).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Settings (Core.settings): save and reset, and setupRequirements' finished amounts once settings land.
--   - The bundle: localizedName. Icons: getIcon.
--   - Objectives: node() under a SectorPreset context inserts a SectorComplete, nodeProduce adds a Produce, and the
--     constructor wires a Research per dependency.
--   - The tree loaders (SerpuloTechTree, ErekirTechTree), which call the builders.
local ContentData = require("./ContentData")
local ItemStack = require("../type/ItemStack")
local Num = require("../java/Num")
local ObjectFloatMap = require("../arc/struct/ObjectFloatMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local SectorPreset = require("../type/SectorPreset")
local Seq = require("../arc/struct/Seq")

local TechTree = {}

export type TechNode = any

local function notPorted(what: string): never
	error(`TechTree: not yet ported ({what})`, 3)
end

-- The node the builders are adding children to, or nil.
local context: any? = nil

-- Research, SectorComplete and Produce, the Objectives classes, once they are ported.
local function objectivesClass(name: string): any
	local found = ContentData.module("mindustry.game.Objectives$" .. name)
	if found == nil then
		return notPorted("Objectives")
	end
	return found
end

TechTree.all = Seq.new()
TechTree.roots = Seq.new()

function TechTree.context(): any?
	return context
end

local TechNode = {}
TechNode.__index = TechNode
TechTree.TechNode = TechNode

function TechNode.new(parent: any?, content: any?, requirements: { any }?): any
	local self: any = setmetatable({}, TechNode)
	-- Depth in tech tree.
	self.depth = 0
	-- Icon displayed in tech tree selector.
	self.icon = nil
	-- Name for root node - used in tech tree selector.
	self.name = nil
	-- For roots only. If true, this needs to be unlocked before it is selectable in the research dialog. Does not
	-- apply when you are on the planet itself.
	self.requiresUnlock = false
	-- Requirement node.
	self.parent = nil
	self.rootNode = nil
	-- Multipliers for research costs on a per-item basis. Inherits from parent.
	self.researchCostMultipliers = nil
	-- Content to be researched.
	self.content = nil
	-- Item requirements for this content.
	self.requirements = {}
	-- Requirements that have been fulfilled. Always the same length as the requirement array.
	self.finishedRequirements = {}
	-- Extra objectives needed to research this.
	self.objectives = Seq.new()
	-- Nodes that depend on this node.
	self.children = Seq.new()
	-- Planet associated with this tech node. Null to auto-detect, or use Serpulo if no associated planet is found.
	self.planet = nil

	if parent ~= nil then
		parent.children:add(self)
		self.rootNode = if parent.rootNode == nil then parent else parent.rootNode
		self.planet = parent.planet
		self.researchCostMultipliers = parent.researchCostMultipliers
	elseif self.researchCostMultipliers == nil then
		self.researchCostMultipliers = ObjectFloatMap.new()
	end

	self.parent = parent
	self.content = content
	self.depth = if parent == nil then 0 else parent.depth + 1

	local want: { any } = if requirements == nil then {} else requirements
	if self.researchCostMultipliers.size > 0 then
		want = ItemStack.copyArray(want)
		for _, requirement in want do
			requirement.amount = Num.toInt(requirement.amount * self.researchCostMultipliers:get(requirement.item, 1))
		end
	end

	TechNode.setupRequirements(self, want)

	if content ~= nil and type(content.getDependencies) == "function" then
		local used = ObjectSet.new()
		local Research: any? = nil
		content:getDependencies(function(d: any)
			if used:add(d) then
				if Research == nil then
					Research = objectivesClass("Research")
				end
				self.objectives:add(Research.new(d))
			end
		end)

		content.techNode = self
		content.techNodes:add(self)
	end
	TechTree.all:add(self)
	return self
end

-- Recursively iterates through everything that is a child of this node. Includes itself.
function TechNode.each(self: any, consumer: (any) -> ())
	consumer(self)
	for _, child in self.children do
		TechNode.each(child, consumer)
	end
end

-- Adds the specified database tab to all the content in this tree. Stand-in content is skipped: finish fills its
-- tabs from the dump, and it has no set of its own until its class lands.
function TechNode.addDatabaseTab(self: any, tab: any)
	TechNode.each(self, function(node: any)
		if not ContentData.isStandIn(node.content) then
			node.content.databaseTabs:add(tab)
		end
	end)
end

-- Adds the specified planet to the shownPlanets of all the content in this tree. Stand-ins skipped, as above.
function TechNode.addPlanet(self: any, planet: any)
	TechNode.each(self, function(node: any)
		if not ContentData.isStandIn(node.content) then
			node.content.shownPlanets:add(planet)
		end
	end)
end

function TechNode.getIcon(_self: any): any
	return notPorted("rendering")
end

function TechNode.localizedName(_self: any): string
	return notPorted("the bundle")
end

function TechNode.setupRequirements(self: any, requirements: { any })
	self.requirements = requirements
	self.finishedRequirements = table.create(#requirements)

	-- load up the requirements that have been finished if settings are available
	for i = 0, #requirements - 1 do
		self.finishedRequirements[i + 1] = ItemStack.new(requirements[i + 1].item, 0)
	end
end

-- Resets finished requirements and saves.
function TechNode.reset(self: any)
	for _, stack in self.finishedRequirements do
		stack.amount = 0
	end
	TechNode.save(self)
end

-- Removes this node from the tech tree.
function TechNode.remove(self: any)
	TechTree.all:remove(self)
	if self.parent ~= nil then
		self.parent.children:remove(self)
	end
end

-- Flushes research progress to settings.
function TechNode.save(_self: any)
	notPorted("settings")
end

function TechTree.nodeRoot(name: string, content: any, requireUnlock: any?, children: any?): any
	local run: () -> () = if type(requireUnlock) == "function"
		then requireUnlock
		elseif children == nil then function() end
		else children
	local root: any = TechTree.node(content, content:researchRequirements(), run)
	root.name = name
	if type(requireUnlock) == "boolean" then
		root.requiresUnlock = requireUnlock
	end
	TechTree.roots:add(root)
	return root
end

-- node(content, children), node(content, requirements, children), node(content, requirements, objectives,
-- children), node(content, objectives, children), and node(content).
function TechTree.node(content: any, a: any?, b: any?, c: any?): any
	local requirements: { any }? = nil
	local objectives: any? = nil
	local children: (...any) -> ...any = function() end
	if type(a) == "function" then
		children = a
	elseif type(a) == "table" and getmetatable(a) ~= nil then
		objectives = a
		if b ~= nil then
			children = b
		end
	elseif a ~= nil then
		requirements = a
		if type(b) == "function" or b == nil then
			if b ~= nil then
				children = b
			end
		else
			objectives = b
			if c ~= nil then
				children = c
			end
		end
	end
	if requirements == nil then
		requirements = content:researchRequirements()
	end
	local node = TechNode.new(context, content, requirements)
	if objectives ~= nil then
		node.objectives:addAll(objectives)
	end

	-- insert missing sector parent dependencies
	if context ~= nil and SectorPreset.instanceOf(context.content) then
		local SectorComplete = objectivesClass("SectorComplete")
		local preset = context.content
		if
			not node.objectives:containsBoolf(function(o: any)
				return getmetatable(o) == SectorComplete and o.preset == preset
			end)
		then
			node.objectives:insert(0, SectorComplete.new(preset))
		end
	end

	-- A throwing child restores the context: upstream leaves it set, which only matters if loading continued
	-- after an error, which it never does.
	local prev = context
	context = node
	local ok, err = pcall(children)
	context = prev
	if not ok then
		error(err, 0)
	end

	return node
end

-- nodeProduce(content, children) and nodeProduce(content, objectives, children).
function TechTree.nodeProduce(content: any, objectives: any?, children: any?): any
	local want: any
	local run: (...any) -> ...any = function() end
	if type(objectives) == "function" or objectives == nil then
		want = Seq.new()
		if objectives ~= nil then
			run = objectives
		end
	else
		want = objectives
		if children ~= nil then
			run = children
		end
	end
	want:add(objectivesClass("Produce").new(content))
	return TechTree.node(content, content:researchRequirements(), want, run)
end

return table.freeze(TechTree)
