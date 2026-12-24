--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/MapObjectives.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the overloads and renamed methods below, and drawText.

-- Handles and executes in-map objectives, and the markers drawn on the map with them.
--
-- The translation:
--   - The nested classes are fields: MapObjectives.TimerObjective, MapObjectives.ShapeMarker. Each constructor takes
--     Java's arguments, and all of Java's overloads are its prefixes, except ShapeMarker's, PointMarker's and
--     LightMarker's (below). Without arguments it is the no-arg constructor.
--   - Json reads and writes an objective by its fields, so the fields keep Java's names, and a method that shares one
--     is renamed: getText for text(), getDetails for details(), and setDetails, setFlagsAdded, setFlagsRemoved and
--     setMarkers for the ones that set a field and return the objective.
--   - PointMarker.new(x, y, color) and PointMarker.new(x, y, radius, stroke, color) are told apart by the type of the
--     third argument, and LightMarker.new(x, y, color) and LightMarker.new(x, y, radius, color) the same way.
--   - registerObjective, registerMarker and registerLegacyMarker take classes in place of Java's constructor
--     references, and allObjectiveTypes, allMarkerTypes and markerNameToType hold classes: Type.new() makes one. A class
--     has its Java name in simpleName. JsonIO's class tags are kept in classTags, a Seq of { tag, class }, for JsonIO to
--     add to its Json.
--   - A LMarkerControl is told by its name, so this module doesn't require logic/.
--   - Vars, the content holders, Core and the drawing modules are required on first use: Rules holds a MapObjectives,
--     and Vars makes a Rules as it loads.
--   - The annotations are for upstream's editor dialog, and have no counterpart.
--   - drawText is the host's: what draws a marker's text in place of WorldLabel.drawAt (src/view/Signs).
local Align = require("../arc/util/Align")
local Color = require("../arc/graphics/Color")
local Interp = require("../arc/math/Interp")
local Layer = require("../graphics/Layer")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local ObjectMap = require("../arc/struct/ObjectMap")
local Pack = require("../arc/util/Pack")
local Point2 = require("../arc/math/geom/Point2")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local Strings = require("../arc/util/Strings")
local Team = require("./Team")
local Time = require("../arc/util/Time")
local Vec2 = require("../arc/math/geom/Vec2")
local WorldLabelComp = require("../entities/comp/WorldLabelComp")

local f32 = Num.f32
local toInt = Num.toInt

-- WorldLabel's flags (mindustry.gen, from WorldLabelComp).
local flagBackground, flagOutline = 1, 2

-- Json.JsonSerializable, the key of a class that reads and writes itself, set as each such class is made.
local JsonSerializable = require("../arc/util/serialization/Json").JsonSerializable

local MapObjectives = {}
MapObjectives.__index = MapObjectives

export type MapObjectives = typeof(setmetatable(
	{} :: {
		-- All objectives the executor contains. Do not modify directly, ever! See eachRunning.
		all: Seq.Seq,
	},
	MapObjectives
))
-- Any class of either kind, and an instance of one.
type Class = any
export type MapObjective = any
export type ObjectiveMarker = any

MapObjectives.allObjectiveTypes = Seq.new()
MapObjectives.allMarkerTypes = Seq.new()
MapObjectives.markerNameToType = ObjectMap.new()
MapObjectives.allMarkerTypeNames = Seq.new()
MapObjectives.classTags = Seq.new()

local function vars(): any
	return (require :: any)("../Vars")
end

local function core(): any
	return (require :: any)("../arc/Core")
end

local function items(): any
	return (require :: any)("../content/Items")
end

local function blocks(): any
	return (require :: any)("../content/Blocks")
end

local function mapLocales(): any
	return vars().state.mapLocales
end

local function startsWith(text: string, prefix: string): boolean
	return string.sub(text, 1, #prefix) == prefix
end

-- A subclass of parent, with its Java name.
local function extend(name: string, parent: Class): Class
	local class: Class = { simpleName = name }
	class.__index = class
	-- Luau looks a metamethod up in the metatable itself, never in what that inherits from.
	setmetatable(class, parent)
	MapObjectives[name :: any] = class
	return class
end

-- Core.bundle.format.
local function format(key: string, ...: any): string
	return core().bundle:format(key, { ... })
end

-- MapObjectives ---------------------------------------------------------------------------------------------------

local function classTag(tag: string, class: Class)
	MapObjectives.classTags:add({ tag, class })
end

function MapObjectives.registerObjective(...: Class)
	for _, class in { ... } do
		MapObjectives.allObjectiveTypes:add(class)

		local name = string.gsub(class.simpleName, "Objective", "")
		classTag(Strings.camelize(name), class)
		classTag(name, class)
	end
end

function MapObjectives.registerMarker(...: Class)
	for _, class in { ... } do
		MapObjectives.allMarkerTypes:add(class)

		local name = string.gsub(class.simpleName, "Marker", "")
		MapObjectives.allMarkerTypeNames:add(Strings.camelize(name))
		MapObjectives.markerNameToType:put(name, class)
		MapObjectives.markerNameToType:put(Strings.camelize(name), class)
		classTag(Strings.camelize(name), class)
		classTag(name, class)
	end
end

function MapObjectives.registerLegacyMarker(name: string, class: Class)
	MapObjectives.markerNameToType:put(name, class)
	MapObjectives.markerNameToType:put(Strings.camelize(name), class)
	classTag(Strings.camelize(name), class)
	classTag(name, class)
end

function MapObjectives.new(all: Seq.Seq?): MapObjectives
	local self = setmetatable({ all = Seq.new(4) }, MapObjectives)
	if all ~= nil then
		self.all:addAll(all)
	end
	return self
end

-- Recursively adds the objective and its children.
local function flatten(self: MapObjectives, objective: MapObjective)
	for _, child in objective.children do
		flatten(self, child)
	end

	objective.children:clear()
	self.all:add(objective)
end

-- Adds all given objectives (an array of them) to the executor as root objectives.
function MapObjectives.add(self: MapObjectives, objectives: { MapObjective })
	for _, objective in objectives do
		flatten(self, objective)
	end
end

-- Updates all objectives this executor contains.
function MapObjectives.update(self: MapObjectives)
	self:eachRunning(function(obj: MapObjective)
		-- objectives cannot get completed on the client, but they do try to update for timers and such
		if obj:update() and not vars().net:client() then
			(require :: any)("../gen/Call").completeObjective(self.all:indexOf(obj))
		end
	end)
end

function MapObjectives.get(self: MapObjectives, index: number): MapObjective?
	return if index < 0 or index >= self.all.size then nil else self.all:get(index)
end

local function qualified(objective: MapObjective): boolean
	return objective:qualified()
end

-- Whether there are any qualified objectives at all.
function MapObjectives.any(self: MapObjectives): boolean
	return self.all:count(qualified) > 0
end

function MapObjectives.clear(self: MapObjectives)
	self.all:clear()
end

-- Iterates over all qualified in-map objectives: eachRunning(cons), or eachRunning(pred, cons) with a filter.
function MapObjectives.eachRunning(self: MapObjectives, a: (MapObjective) -> ...any, cons: ((MapObjective) -> ())?)
	if cons == nil then
		self.all:each(qualified, a :: any)
	else
		self.all:each(function(obj: MapObjective): boolean
			return obj:qualified() and a(obj)
		end, cons)
	end
end

function MapObjectives.__iter(self: MapObjectives): any
	return (getmetatable(self.all :: any) :: any).__iter(self.all)
end

function MapObjectives.each(self: MapObjectives, cons: (MapObjective) -> ())
	self.all:each(cons)
end

-- Objectives --------------------------------------------------------------------------------------------------------

-- Base abstract class for any in-map objective. A subclass defines update(), whether the objective is done and should be
-- removed from the executor.
local MapObjective: Class = { simpleName = "MapObjective" }
MapObjective.__index = MapObjective
MapObjectives.MapObjective = MapObjective

-- The fields every objective has, on an instance of class.
local function newObjective(class: Class): MapObjective
	return setmetatable({
		hidden = false,
		details = nil,
		completionLogicCode = nil,
		flagsAdded = {} :: { string },
		flagsRemoved = {} :: { string },
		markers = {} :: { ObjectiveMarker },

		-- The parents of this objective. All parents must be done in order for this to be updated.
		parents = Seq.new(2),
		-- Temporary container to store references since this class is static. Will immediately be flattened.
		children = Seq.new(2),

		-- For the objectives UI dialog. Do not modify directly!
		editorX = -999,
		editorY = -999,

		-- Whether this objective has been done yet. This is internally set.
		completed = false,
		-- Internal value. Do not modify!
		depFinished = false,
	}, class)
end

-- Reset internal state, if any.
function MapObjective.reset(_self: MapObjective) end

-- Called once after update() returns true, before this objective is removed.
function MapObjective.done(self: MapObjective)
	local flags = vars().state.rules.objectiveFlags
	flags:removeAll(self.flagsRemoved, 0, #self.flagsRemoved)
	flags:addAll(self.flagsAdded, 0, #self.flagsAdded)
	self.completed = true

	if self.completionLogicCode ~= nil and self.completionLogicCode ~= "" then
		(require :: any)("../logic/LExecutor").runLogicScript(self.completionLogicCode)
	end
end

-- True if all parents are completed, rendering this objective able to execute.
function MapObjective.dependencyFinished(self: MapObjective): boolean
	if self.depFinished then
		return true
	end

	for _, parent in self.parents do
		if not parent:isCompleted() then
			return false
		end
	end

	self.depFinished = true
	return true
end

-- True if this objective is done (practically, has been removed from the executor).
function MapObjective.isCompleted(self: MapObjective): boolean
	return self.completed
end

-- Whether this objective should run at all.
function MapObjective.qualified(self: MapObjective): boolean
	return not self.completed and self:dependencyFinished()
end

-- This objective, with the given child's parents added with this, for chaining operations.
function MapObjective.child(self: MapObjective, child: MapObjective): MapObjective
	child.parents:add(self)
	self.children:add(child)
	return self
end

-- This objective, with the given parent added to this objective's parents, for chaining operations.
function MapObjective.parent(self: MapObjective, parent: MapObjective): MapObjective
	self.parents:add(parent)
	return self
end

-- This objective, with the details message assigned to, for chaining operations.
function MapObjective.setDetails(self: MapObjective, details: string?): MapObjective
	self.details = details
	return self
end

-- This objective, with the added-flags assigned to, for chaining operations.
function MapObjective.setFlagsAdded(self: MapObjective, flagsAdded: { string }): MapObjective
	self.flagsAdded = flagsAdded
	return self
end

-- This objective, with the removed-flags assigned to, for chaining operations.
function MapObjective.setFlagsRemoved(self: MapObjective, flagsRemoved: { string }): MapObjective
	self.flagsRemoved = flagsRemoved
	return self
end

-- This objective, with the markers assigned to, for chaining operations.
function MapObjective.setMarkers(self: MapObjective, markers: { ObjectiveMarker }): MapObjective
	self.markers = markers
	return self
end

-- Basic mission display text. If null, falls back to standard text.
function MapObjective.getText(_self: MapObjective): string?
	return nil
end

-- Details that appear upon click.
function MapObjective.getDetails(self: MapObjective): string?
	return self.details
end

-- The localized type-name, defaulting to the class simple name without the suffix.
local function typeName(self: any, prefix: string, suffix: string): string
	local className = string.gsub(self.simpleName, suffix, "")
	local bundle = core().bundle
	return if bundle == nil then className else bundle:get(`{prefix}.{string.lower(className)}.name`, className)
end

function MapObjective.typeName(self: MapObjective): string
	return typeName(self, "objective", "Objective")
end

-- Validate fields after reading to make sure none of them are null.
function MapObjective.validate(_self: MapObjective) end

-- Research a specific piece of content in the tech tree.
local ResearchObjective = extend("ResearchObjective", MapObjective)

function ResearchObjective.new(content: any?): MapObjective
	local self = newObjective(ResearchObjective)
	self.content = if content == nil then items().copper else content
	return self
end

function ResearchObjective.update(self: MapObjective): boolean
	return self.content:isUnlocked()
end

function ResearchObjective.getText(self: MapObjective): string?
	return format("objective.research", self.content:emoji() .. " ", self.content.localizedName)
end

function ResearchObjective.validate(self: MapObjective)
	if self.content == nil then
		self.content = items().copper
	end
end

function ResearchObjective.toString(self: MapObjective): string
	return "research: " .. Obj.toString(self.content)
end

-- Produce a specific piece of content in the tech tree (essentially research with different text).
local ProduceObjective = extend("ProduceObjective", MapObjective)

function ProduceObjective.new(content: any?): MapObjective
	local self = newObjective(ProduceObjective)
	self.content = if content == nil then items().copper else content
	return self
end

function ProduceObjective.update(self: MapObjective): boolean
	return self.content:isUnlocked()
end

function ProduceObjective.getText(self: MapObjective): string?
	return format("objective.produce", self.content:emoji() .. " ", self.content.localizedName)
end

function ProduceObjective.validate(self: MapObjective)
	if self.content == nil then
		self.content = items().copper
	end
end

function ProduceObjective.toString(self: MapObjective): string
	return "produce: " .. Obj.toString(self.content)
end

-- Have a certain amount of item in your core.
local ItemObjective = extend("ItemObjective", MapObjective)

function ItemObjective.new(item: any?, amount: number?): MapObjective
	local self = newObjective(ItemObjective)
	self.item = if item == nil then items().copper else item
	self.amount = if amount == nil then 1 else amount
	return self
end

function ItemObjective.update(self: MapObjective): boolean
	return vars().state.rules.defaultTeam:items():has(self.item, self.amount)
end

function ItemObjective.getText(self: MapObjective): string?
	local held = vars().state.rules.defaultTeam:items():get(self.item)
	return format("objective.item", held, self.amount, self.item:emoji() .. " ", self.item.localizedName)
end

function ItemObjective.validate(self: MapObjective)
	if self.item == nil then
		self.item = items().copper
	end
end

function ItemObjective.toString(self: MapObjective): string
	return "item: " .. Obj.toString(self.item) .. " x" .. Obj.toString(self.amount)
end

-- Get a certain item in your core (through a block, not manually.)
local CoreItemObjective = extend("CoreItemObjective", MapObjective)

function CoreItemObjective.new(item: any?, amount: number?): MapObjective
	local self = newObjective(CoreItemObjective)
	self.item = if item == nil then items().copper else item
	self.amount = if amount == nil then 2 else amount
	return self
end

function CoreItemObjective.update(self: MapObjective): boolean
	return vars().state.stats.coreItemCount:get(self.item) >= self.amount
end

function CoreItemObjective.getText(self: MapObjective): string?
	local held = vars().state.stats.coreItemCount:get(self.item)
	return format("objective.coreitem", held, self.amount, self.item:emoji() .. " ", self.item.localizedName)
end

function CoreItemObjective.validate(self: MapObjective)
	if self.item == nil then
		self.item = items().copper
	end
end

function CoreItemObjective.toString(self: MapObjective): string
	return "coreItem: " .. Obj.toString(self.item) .. " x" .. Obj.toString(self.amount)
end

-- Build a certain amount of a block.
local BuildCountObjective = extend("BuildCountObjective", MapObjective)

function BuildCountObjective.new(block: any?, count: number?): MapObjective
	local self = newObjective(BuildCountObjective)
	self.block = if block == nil then blocks().conveyor else block
	self.count = if count == nil then 1 else count
	return self
end

function BuildCountObjective.update(self: MapObjective): boolean
	return vars().state.stats.placedBlockCount:get(self.block, 0) >= self.count
end

function BuildCountObjective.getText(self: MapObjective): string?
	local left = self.count - vars().state.stats.placedBlockCount:get(self.block, 0)
	return format("objective.build", left, self.block:emoji() .. " ", self.block.localizedName)
end

function BuildCountObjective.validate(self: MapObjective)
	if self.block == nil then
		self.block = blocks().conveyor
	end
end

function BuildCountObjective.toString(self: MapObjective): string
	return "buildCount: " .. Obj.toString(self.block) .. " x" .. Obj.toString(self.count)
end

-- Produce a certain amount of a unit.
local UnitCountObjective = extend("UnitCountObjective", MapObjective)

local function dagger(): any
	return (require :: any)("../content/UnitTypes").dagger
end

function UnitCountObjective.new(unit: any?, count: number?): MapObjective
	local self = newObjective(UnitCountObjective)
	self.unit = if unit == nil then dagger() else unit
	self.count = if count == nil then 1 else count
	return self
end

function UnitCountObjective.update(self: MapObjective): boolean
	return vars().state.rules.defaultTeam:data():countType(self.unit) >= self.count
end

function UnitCountObjective.getText(self: MapObjective): string?
	local left = self.count - vars().state.rules.defaultTeam:data():countType(self.unit)
	return format("objective.buildunit", left, self.unit:emoji() .. " ", self.unit.localizedName)
end

function UnitCountObjective.validate(self: MapObjective)
	if self.unit == nil then
		self.unit = dagger()
	end
end

function UnitCountObjective.toString(self: MapObjective): string
	return "unitCount: " .. Obj.toString(self.unit) .. " x" .. Obj.toString(self.count)
end

-- Produce a certain amount of units.
local DestroyUnitsObjective = extend("DestroyUnitsObjective", MapObjective)

function DestroyUnitsObjective.new(count: number?): MapObjective
	local self = newObjective(DestroyUnitsObjective)
	self.count = if count == nil then 1 else count
	return self
end

function DestroyUnitsObjective.update(self: MapObjective): boolean
	return vars().state.stats.enemyUnitsDestroyed >= self.count
end

function DestroyUnitsObjective.getText(self: MapObjective): string?
	return format("objective.destroyunits", self.count - vars().state.stats.enemyUnitsDestroyed)
end

function DestroyUnitsObjective.toString(self: MapObjective): string
	return "destroyUnits: " .. Obj.toString(self.count)
end

local TimerObjective = extend("TimerObjective", MapObjective)

function TimerObjective.new(text: string?, duration: number?): MapObjective
	local self = newObjective(TimerObjective)
	self.text = text
	self.duration = if duration == nil then 60 * 30 else f32(duration)
	self.countup = 0
	return self
end

function TimerObjective.update(self: MapObjective): boolean
	self.countup = f32(self.countup + Time.delta)
	return self.countup >= f32(self.duration * vars().state.rules.objectiveTimerMultiplier)
end

function TimerObjective.reset(self: MapObjective)
	self.countup = 0
end

-- What fn returns, or nil if it threw an IllegalArgumentException.
local function unlessIllegal(fn: () -> string): string?
	local ok, result = pcall(fn)
	if ok then
		return result
	end
	local Throwable = require("../java/Throwable")
	if string.find(Throwable.of(result):toString(), "IllegalArgumentException", 1, true) then
		return nil
	end
	error(result, 0)
end

function TimerObjective.getText(self: MapObjective): string?
	if self.text ~= nil then
		local left = f32(f32(self.duration * vars().state.rules.objectiveTimerMultiplier) - self.countup)
		local i = toInt(f32(left / 60))
		local timeString = ""

		local m = Num.idiv(i, 60)
		local s = Num.imod(i, 60)
		if m > 0 then
			timeString ..= `{m}:`
			if s < 10 then
				timeString ..= "0"
			end
		end
		timeString ..= tostring(s)

		if startsWith(self.text, "@") then
			local locales = mapLocales()
			if locales:containsProperty(string.sub(self.text, 2)) then
				local formatted = unlessIllegal(function()
					return locales:getFormatted(string.sub(self.text, 2), { timeString })
				end)
				if formatted ~= nil then
					return formatted
				end
				-- illegal text.
				self.text = ""
			end
			-- the 'escelating' typo was fixed in the bundle+maps, but existing saves don't have that fix, so it has to be
			-- changed here
			local actualText = if self.text == "@objective.enemyescelating"
				then "@objective.enemyescalating"
				else self.text
			return format(string.sub(actualText, 2), timeString)
		else
			local bundle = core().bundle
			local formatted = unlessIllegal(function()
				return bundle:formatString(self.text, { timeString })
			end)
			if formatted ~= nil then
				return formatted
			end
			-- illegal text.
			self.text = ""
		end
	end

	return nil
end

function TimerObjective.toString(self: MapObjective): string
	return "timer: " .. Num.floatToString(self.duration)
end

local DestroyBlockObjective = extend("DestroyBlockObjective", MapObjective)

function DestroyBlockObjective.new(block: any?, x: number?, y: number?, team: any?): MapObjective
	local self = newObjective(DestroyBlockObjective)
	self.pos = Point2.new(if x == nil then 0 else x, if y == nil then 0 else y)
	self.team = if team == nil then Team.crux else team
	self.block = if block == nil then blocks().router else block
	return self
end

function DestroyBlockObjective.update(self: MapObjective): boolean
	local build = vars().world:build(self.pos.x, self.pos.y)
	return build == nil or build.team ~= self.team or build.block ~= self.block
end

function DestroyBlockObjective.getText(self: MapObjective): string?
	return format("objective.destroyblock", self.block:emoji() .. " ", self.block.localizedName)
end

function DestroyBlockObjective.validate(self: MapObjective)
	if self.block == nil then
		self.block = blocks().router
	end
end

function DestroyBlockObjective.toString(self: MapObjective): string
	return "destroyBlock: "
		.. Obj.toString(self.block)
		.. ":"
		.. Obj.toString(self.team)
		.. " "
		.. Obj.toString(self.pos)
end

local DestroyBlocksObjective = extend("DestroyBlocksObjective", MapObjective)

function DestroyBlocksObjective.new(block: any?, team: any?, positions: { any }?): MapObjective
	local self = newObjective(DestroyBlocksObjective)
	self.positions = if positions == nil then {} else positions
	self.team = if team == nil then Team.crux else team
	self.block = if block == nil then blocks().router else block
	return self
end

function DestroyBlocksObjective.progress(self: MapObjective): number
	local count = 0
	for _, pos in self.positions do
		local build = vars().world:build(pos.x, pos.y)
		if build == nil or build.team ~= self.team or build.block ~= self.block then
			count += 1
		end
	end
	return count
end

function DestroyBlocksObjective.update(self: MapObjective): boolean
	return self:progress() >= #self.positions
end

function DestroyBlocksObjective.getText(self: MapObjective): string?
	return format(
		"objective.destroyblocks",
		self:progress(),
		#self.positions,
		self.block:emoji() .. " ",
		self.block.localizedName
	)
end

function DestroyBlocksObjective.validate(self: MapObjective)
	if self.block == nil then
		self.block = blocks().router
	end
end

function DestroyBlocksObjective.toString(self: MapObjective): string
	local positions = {}
	for i, pos in self.positions do
		positions[i] = Obj.toString(pos)
	end
	return "destroyBlocks: "
		.. Obj.toString(self.block)
		.. ":"
		.. Obj.toString(self.team)
		.. ` [{table.concat(positions, ", ")}]`
end

-- Command any unit to do anything. Always compete in headless mode.
local CommandModeObjective = extend("CommandModeObjective", MapObjective)

function CommandModeObjective.new(): MapObjective
	return newObjective(CommandModeObjective)
end

function CommandModeObjective.update(_self: MapObjective): boolean
	local Vars = vars()
	return Vars.headless
		or Vars.control.input.selectedUnits:containsBoolf(function(u: any): boolean
			return u:isCommandable() and u:command():hasCommand()
		end)
end

function CommandModeObjective.getText(_self: MapObjective): string?
	return core().bundle:get("objective.command")
end

function CommandModeObjective.toString(_self: MapObjective): string
	return "commandMode"
end

-- Wait until a logic flag is set.
local FlagObjective = extend("FlagObjective", MapObjective)

function FlagObjective.new(flag: string?, text: string?): MapObjective
	local self = newObjective(FlagObjective)
	self.flag = if flag == nil then "flag" else flag
	self.text = text
	return self
end

function FlagObjective.update(self: MapObjective): boolean
	return vars().state.rules.objectiveFlags:contains(self.flag)
end

function FlagObjective.getText(self: MapObjective): string?
	if self.text == nil then
		return nil
	end

	if startsWith(self.text, "@") then
		local key = string.sub(self.text, 2)
		local locales = mapLocales()
		if locales:containsProperty(key) then
			return locales:getProperty(key)
		end
		return core().bundle:get(key)
	else
		return self.text
	end
end

function FlagObjective.toString(self: MapObjective): string
	return "flag: " .. Obj.toString(self.flag)
end

-- Destroy all enemy core(s).
local DestroyCoreObjective = extend("DestroyCoreObjective", MapObjective)

function DestroyCoreObjective.new(): MapObjective
	return newObjective(DestroyCoreObjective)
end

function DestroyCoreObjective.update(_self: MapObjective): boolean
	return vars().state.rules.waveTeam:cores().size == 0
end

function DestroyCoreObjective.getText(_self: MapObjective): string?
	return core().bundle:get("objective.destroycore")
end

function DestroyCoreObjective.toString(_self: MapObjective): string
	return "destroyCore"
end

-- Markers -----------------------------------------------------------------------------------------------------------

-- Marker used for drawing various content to indicate something along with an objective. Mostly used as UI overlay.
local ObjectiveMarker: Class = { simpleName = "ObjectiveMarker" }
ObjectiveMarker.__index = ObjectiveMarker
ObjectiveMarker[JsonSerializable] = true
MapObjectives.ObjectiveMarker = ObjectiveMarker

-- The fields every marker has, on an instance of class.
local function newMarker(class: Class): ObjectiveMarker
	return setmetatable({
		-- Whether to display marker in the world. Do not modify directly if added, use control() instead.
		world = 1,
		-- Whether to display marker on the minimap. Do not modify directly if added, use control() instead.
		minimap = -1,
		-- Whether to use the marker as light. Do not modify directly if added, use control() instead.
		light = -1,
		-- Whether to scale marker corresponding to player's zoom level.
		autoscale = false,
		-- On which z-sorting layer is marker drawn.
		drawLayer = Layer.overlayUI,
	}, class)
end

-- Java's !Mathf.equal((float)p, 0f).
local function isTrue(p: number): boolean
	return not Mathf.equal(f32(p), 0)
end

local function isNaN(p: number): boolean
	return p ~= p
end

-- (float)p * tilesize.
local function toWorld(p: number): number
	return f32(f32(p) * vars().tilesize)
end

function ObjectiveMarker.draw(_self: ObjectiveMarker, _scaleFactor: number) end

function ObjectiveMarker.drawLight(self: ObjectiveMarker, scaleFactor: number)
	self:draw(scaleFactor)
end

-- Control marker with world processor code. Ignores NaN (null) values.
function ObjectiveMarker.control(self: ObjectiveMarker, type: any, p1: number, _p2: number, _p3: number)
	if isNaN(p1) then
		return
	end

	local name = type.name
	if name == "world" then
		local markers = vars().state.markers
		markers:updateMarker(markers.worldMarkers, self, isTrue(p1), function(m: any): number
			return m.world
		end, function(m: any, i: number)
			m.world = i
		end)
	elseif name == "minimap" then
		local markers = vars().state.markers
		markers:updateMarker(markers.mapMarkers, self, isTrue(p1), function(m: any): number
			return m.minimap
		end, function(m: any, i: number)
			m.minimap = i
		end)
	elseif name == "light" then
		local markers = vars().state.markers
		markers:updateMarker(markers.lightMarkers, self, isTrue(p1), function(m: any): number
			return m.light
		end, function(m: any, i: number)
			m.light = i
		end)
	elseif name == "autoscale" then
		self.autoscale = isTrue(p1)
	elseif name == "drawLayer" then
		self.drawLayer = f32(p1)
	end
end

function ObjectiveMarker.setText(_self: ObjectiveMarker, _text: string, _fetch: boolean) end

function ObjectiveMarker.setTexture(_self: ObjectiveMarker, _texture: any) end

function ObjectiveMarker.typeName(self: ObjectiveMarker): string
	return typeName(self, "marker", "Marker")
end

function ObjectiveMarker.write(self: ObjectiveMarker, json: any)
	json:writeFields(self)
end

-- The lists' indices were booleans once.
local function updateField(value: any)
	local JsonValue = require("../arc/util/serialization/JsonValue")
	if value ~= nil and value.valueType ~= JsonValue.ValueType.longValue then
		-- The longs 1 and -1.
		if value:asBoolean() then
			value:setLong(0, 1)
		else
			value:setLong(0xffffffff, 0xffffffff)
		end
	end
end

function ObjectiveMarker.read(self: ObjectiveMarker, json: any, jsonData: any)
	updateField(jsonData:get("world"))
	updateField(jsonData:get("minimap"))
	updateField(jsonData:get("light"))
	json:readFields(self, jsonData)
	if jsonData:has("textureName") then
		self:setTexture(jsonData:getString("textureName"))
	end
end

-- UI requires Vars, which holds the rules and these objectives, so it is required on first use.
local function formatIcons(text: string): string
	return (require :: any)("../core/UI").formatIcons(text)
end

function ObjectiveMarker.fetchText(text: string?): string
	if text == nil then
		return ""
	end

	if startsWith(text, "@") then
		local key = string.sub(text, 2)

		local locales, bundle = mapLocales(), core().bundle
		local out
		if vars().mobile then
			local mobileKey = key .. ".mobile"
			out = if locales:containsProperty(mobileKey)
				then locales:getProperty(mobileKey)
				elseif locales:containsProperty(key) then locales:getProperty(key)
				else bundle:get(mobileKey, bundle:get(key))
		else
			out = if locales:containsProperty(key) then locales:getProperty(key) else bundle:get(key)
		end
		return formatIcons(out)
	else
		return formatIcons(text)
	end
end

-- A marker that has a position in the world in world coordinates.
local PosMarker = extend("PosMarker", ObjectiveMarker)

local function newPosMarker(class: Class, x: number?, y: number?): ObjectiveMarker
	local self = newMarker(class)
	-- Position of marker, in world coordinates
	self.pos = Vec2.new(if x == nil then 0 else f32(x), if y == nil then 0 else f32(y))
	return self
end

function PosMarker.control(self: ObjectiveMarker, type: any, p1: number, p2: number, p3: number)
	ObjectiveMarker.control(self, type, p1, p2, p3)

	if not isNaN(p1) then
		if type.name == "pos" then
			self.pos.x = toWorld(p1)
		end
	end

	if not isNaN(p2) then
		if type.name == "pos" then
			self.pos.y = toWorld(p2)
		end
	end
end

-- What draws a marker's text, given the marker and what drawAt takes. Without it drawAt does.
MapObjectives.drawText = nil :: ((marker: ObjectiveMarker, ...any) -> ())?

local function drawLabel(marker: ObjectiveMarker, ...: any)
	local draw = MapObjectives.drawText
	if draw ~= nil then
		draw(marker, ...)
	else
		WorldLabelComp.drawAt(...)
	end
end

-- (byte)Pack.bitmask(flags, flag, value).
local function withFlag(flags: number, flag: number, value: boolean): number
	return Num.int8(Pack.bitmask(flags, flag, value))
end

local function lights(): any
	return vars().renderer.lights
end

-- Displays text above a shape.
local ShapeTextMarker = extend("ShapeTextMarker", PosMarker)

function ShapeTextMarker.new(
	text: string?,
	x: number?,
	y: number?,
	radius: number?,
	rotation: number?,
	textHeight: number?,
	textAlign: number?
): ObjectiveMarker
	local self = newPosMarker(ShapeTextMarker, x, y)
	self.text = if x == nil then "frog" else text
	self.fontSize = 1
	self.textHeight = if textHeight == nil then 7 else f32(textHeight)
	self.flags = flagBackground + flagOutline
	self.textAlign = if textAlign == nil then Align.center else textAlign
	self.lineAlign = Align.center

	self.radius = if radius == nil then 6 else f32(radius)
	self.rotation = if rotation == nil then 0 else f32(rotation)
	self.sides = 4
	self.color = Color.valueOf("ffd37f")

	-- Cached localized text.
	self.fetchedText = nil
	return self
end

function ShapeTextMarker.draw(self: ObjectiveMarker, scaleFactor: number)
	local Draw = (require :: any)("../arc/graphics/g2d/Draw")
	local Lines = (require :: any)("../arc/graphics/g2d/Lines")
	local Pal = (require :: any)("../graphics/Pal")
	-- in case some idiot decides to make 9999999 sides and freeze the game
	local sides = math.min(self.sides, 300)

	Draw.z(self.drawLayer)
	Lines.stroke(3 * scaleFactor, Pal.gray)
	Lines.poly(self.pos.x, self.pos.y, sides, (self.radius + 1) * scaleFactor, self.rotation)
	Lines.stroke(scaleFactor, self.color)
	Lines.poly(self.pos.x, self.pos.y, sides, (self.radius + 1) * scaleFactor, self.rotation)
	Draw.reset()

	if self.fetchedText == nil then
		self.fetchedText = ObjectiveMarker.fetchText(self.text)
	end

	-- font size cannot be 0
	if Mathf.equal(self.fontSize, 0) then
		return
	end

	drawLabel(
		self,
		self.fetchedText,
		self.pos.x,
		self.pos.y + self.radius * scaleFactor + self.textHeight * scaleFactor,
		self.drawLayer,
		self.flags,
		self.fontSize * scaleFactor,
		self.textAlign,
		self.lineAlign
	)
end

-- What the two markers with a text do for the fields they share.
local function controlText(self: ObjectiveMarker, name: string, p1: number)
	if name == "fontSize" then
		self.fontSize = f32(p1)
	elseif name == "textAlign" then
		self.textAlign = toInt(p1)
	elseif name == "lineAlign" then
		self.lineAlign = toInt(p1)
	elseif name == "outline" then
		self.flags = withFlag(self.flags, flagOutline, isTrue(p1))
	elseif name == "labelFlags" then
		self.flags = withFlag(self.flags, flagBackground, isTrue(p1))
	end
end

function ShapeTextMarker.control(self: ObjectiveMarker, type: any, p1: number, p2: number, p3: number)
	PosMarker.control(self, type, p1, p2, p3)

	local name = type.name
	if not isNaN(p1) then
		controlText(self, name, p1)
		if name == "textHeight" then
			self.textHeight = f32(p1)
		elseif name == "radius" then
			self.radius = f32(p1)
		elseif name == "rotation" then
			self.rotation = f32(p1)
		elseif name == "color" then
			self.color:fromDouble(p1)
		elseif name == "shape" then
			self.sides = toInt(p1)
		end
	end

	if not isNaN(p2) then
		if name == "labelFlags" then
			self.flags = withFlag(self.flags, flagOutline, isTrue(p2))
		end
	end
end

local function setText(self: ObjectiveMarker, text: string, fetch: boolean)
	self.text = text
	if fetch then
		self.fetchedText = ObjectiveMarker.fetchText(self.text)
	else
		self.fetchedText = self.text
	end
end

ShapeTextMarker.setText = setText

-- Displays a circle in the world.
local PointMarker = extend("PointMarker", PosMarker)

function PointMarker.new(x: number?, y: number?, a: any?, stroke: number?, color: any?): ObjectiveMarker
	local self = newPosMarker(PointMarker, x, y)
	self.radius = 5
	self.stroke = 11
	if type(a) == "number" then
		self.radius = f32(a)
		self.stroke = f32(stroke :: number)
		self.color = color
	elseif a ~= nil then
		self.color = a
	else
		self.color = Color.valueOf("f25555")
	end
	return self
end

function PointMarker.draw(self: ObjectiveMarker, scaleFactor: number)
	local Draw = (require :: any)("../arc/graphics/g2d/Draw")
	local Lines = (require :: any)("../arc/graphics/g2d/Lines")
	local rad = f32(f32(self.radius * vars().tilesize) * scaleFactor)
	local fin = Interp.pow2Out(f32(Time.globalTime / 100) % 1)

	Draw.z(self.drawLayer)
	Lines.stroke(Scl.scl(f32(f32(f32(1 - fin) * self.stroke) + f32(0.1))), self.color)
	Lines.circle(self.pos.x, self.pos.y, f32(rad * fin))
end

function PointMarker.drawLight(self: ObjectiveMarker, scaleFactor: number)
	local rad = f32(f32(self.radius * vars().tilesize) * scaleFactor)

	lights():add(self.pos.x, self.pos.y, rad, self.color, self.color.a)
end

function PointMarker.control(self: ObjectiveMarker, type: any, p1: number, p2: number, p3: number)
	PosMarker.control(self, type, p1, p2, p3)

	if not isNaN(p1) then
		local name = type.name
		if name == "radius" then
			self.radius = f32(p1)
		elseif name == "stroke" then
			self.stroke = f32(p1)
		elseif name == "color" then
			self.color:fromDouble(p1)
		end
	end
end

-- Displays a shape with an outline and color.
local ShapeMarker = extend("ShapeMarker", PosMarker)

function ShapeMarker.new(x: number?, y: number?, radius: number?, rotation: number?): ObjectiveMarker
	local self = newPosMarker(ShapeMarker, x, y)
	self.radius = if radius == nil then 8 else f32(radius)
	self.rotation = if rotation == nil then 0 else f32(rotation)
	self.stroke = 1
	self.startAngle = 0
	self.endAngle = 360
	self.fill = false
	self.outline = true
	self.sides = 4
	self.color = Color.valueOf("ffd37f")
	return self
end

function ShapeMarker.draw(self: ObjectiveMarker, scaleFactor: number)
	local Draw = (require :: any)("../arc/graphics/g2d/Draw")
	local Fill = (require :: any)("../arc/graphics/g2d/Fill")
	local Lines = (require :: any)("../arc/graphics/g2d/Lines")
	local Pal = (require :: any)("../graphics/Pal")
	-- in case some idiot decides to make 9999999 sides and freeze the game
	local sides = math.min(self.sides, 200)
	local x, y = self.pos.x, self.pos.y
	local from, to = f32(self.rotation + self.startAngle), f32(self.rotation + self.endAngle)

	Draw.z(self.drawLayer)
	if not self.fill then
		if self.outline then
			Lines.stroke((self.stroke + 2) * scaleFactor, Pal.gray)
			Lines.poly(x, y, sides, (self.radius + 1) * scaleFactor, from, to)
		end

		Lines.stroke(self.stroke * scaleFactor, self.color)
		Lines.poly(x, y, sides, (self.radius + 1) * scaleFactor, from, to)
	else
		Draw.color(self.color)
		if self.startAngle < self.endAngle then
			local fraction = f32(f32(self.endAngle - self.startAngle) / 360)
			Fill.arc(x, y, self.radius * scaleFactor, fraction, from, sides)
		else
			local fraction = f32(f32(self.startAngle - self.endAngle) / 360)
			Fill.arc(x, y, self.radius * scaleFactor, fraction, to, sides)
		end
	end
end

function ShapeMarker.control(self: ObjectiveMarker, type: any, p1: number, p2: number, p3: number)
	PosMarker.control(self, type, p1, p2, p3)

	local name = type.name
	if not isNaN(p1) then
		if name == "radius" then
			self.radius = f32(p1)
		elseif name == "stroke" then
			self.stroke = f32(p1)
		elseif name == "outline" then
			self.outline = isTrue(p1)
		elseif name == "rotation" then
			self.rotation = f32(p1)
		elseif name == "color" then
			self.color:fromDouble(p1)
		elseif name == "shape" then
			self.sides = toInt(p1)
		elseif name == "arc" then
			self.startAngle = f32(p1)
		end
	end

	if not isNaN(p2) then
		if name == "shape" then
			self.fill = isTrue(p2)
		elseif name == "arc" then
			self.endAngle = f32(p2)
		end
	end

	if not isNaN(p3) then
		if name == "shape" then
			self.outline = isTrue(p3)
		end
	end
end

-- Displays text at a location.
local TextMarker = extend("TextMarker", PosMarker)

function TextMarker.new(text: string?, x: number?, y: number?, fontSize: number?, flags: number?): ObjectiveMarker
	local self = newPosMarker(TextMarker, x, y)
	self.text = if x == nil then "uwu" else text
	self.fontSize = if fontSize == nil then 1 else f32(fontSize)
	self.flags = if flags == nil then flagBackground + flagOutline else flags
	self.textAlign = Align.center
	self.lineAlign = Align.center

	-- Cached localized text.
	self.fetchedText = nil
	return self
end

function TextMarker.draw(self: ObjectiveMarker, scaleFactor: number)
	-- font size cannot be 0
	if Mathf.equal(self.fontSize, 0) then
		return
	end

	if self.fetchedText == nil then
		self.fetchedText = ObjectiveMarker.fetchText(self.text)
	end

	drawLabel(
		self,
		self.fetchedText,
		self.pos.x,
		self.pos.y,
		self.drawLayer,
		self.flags,
		self.fontSize * scaleFactor,
		self.textAlign,
		self.lineAlign
	)
end

function TextMarker.control(self: ObjectiveMarker, type: any, p1: number, p2: number, p3: number)
	PosMarker.control(self, type, p1, p2, p3)

	if not isNaN(p1) then
		controlText(self, type.name, p1)
	end

	if not isNaN(p2) then
		if type.name == "labelFlags" then
			self.flags = withFlag(self.flags, flagOutline, isTrue(p2))
		end
	end
end

TextMarker.setText = setText

-- Displays a line from pos1 to pos2.
local LineMarker = extend("LineMarker", PosMarker)

function LineMarker.new(x1: number?, y1: number?, x2: number?, y2: number?, stroke: number?): ObjectiveMarker
	local self = newPosMarker(LineMarker, x1, y1)
	self.endPos = Vec2.new(if x2 == nil then 0 else f32(x2), if y2 == nil then 0 else f32(y2))
	self.stroke = if stroke == nil then 1 else f32(stroke)
	self.outline = true
	self.color1 = Color.valueOf("ffd37f")
	self.color2 = Color.valueOf("ffd37f")
	return self
end

function LineMarker.draw(self: ObjectiveMarker, scaleFactor: number)
	local Draw = (require :: any)("../arc/graphics/g2d/Draw")
	local Lines = (require :: any)("../arc/graphics/g2d/Lines")
	local Pal = (require :: any)("../graphics/Pal")
	local pos, endPos = self.pos, self.endPos

	Draw.z(self.drawLayer)
	if self.outline then
		Lines.stroke((self.stroke + 2) * scaleFactor, Pal.gray)
		Lines.line(pos.x, pos.y, endPos.x, endPos.y)
	end

	Lines.stroke(self.stroke * scaleFactor, Color.white)
	Lines.line(pos.x, pos.y, self.color1, endPos.x, endPos.y, self.color2)
end

function LineMarker.drawLight(self: ObjectiveMarker, _scaleFactor: number)
	lights():line(self.pos.x, self.pos.y, self.endPos.x, self.endPos.y, self.stroke, self.color1, self.color1.a)
end

function LineMarker.control(self: ObjectiveMarker, type: any, p1: number, p2: number, p3: number)
	PosMarker.control(self, type, p1, p2, p3)

	local name = type.name
	if not isNaN(p1) then
		if name == "endPos" then
			self.endPos.x = toWorld(p1)
		elseif name == "stroke" then
			self.stroke = f32(p1)
		elseif name == "color" then
			self.color1:set(self.color2:fromDouble(p1))
		elseif name == "outline" then
			self.outline = isTrue(p1)
		end
	end

	if not isNaN(p2) then
		if name == "endPos" then
			self.endPos.y = toWorld(p2)
		end
	end

	-- Upstream writes any other index's value to a scratch object.
	local index = toInt(p1)
	local point = if index == 0 then self.pos elseif index == 1 then self.endPos else nil

	if not isNaN(p1) and not isNaN(p2) then
		if name == "posi" then
			if point ~= nil then
				point.x = toWorld(p2)
			end
		elseif name == "colori" then
			if index == 0 then
				self.color1:fromDouble(p2)
			elseif index == 1 then
				self.color2:fromDouble(p2)
			end
		end
	end

	if not isNaN(p1) and not isNaN(p3) then
		if name == "posi" and point ~= nil then
			point.y = toWorld(p3)
		end
	end
end

-- The parts of a texture a marker can show: a region's name, content, or the building of a display or a canvas.
local TextureHolder: Class = { simpleName = "TextureHolder" }
TextureHolder.__index = TextureHolder
TextureHolder[JsonSerializable] = true
MapObjectives.TextureHolder = TextureHolder

function TextureHolder.new(): any
	return setmetatable({ value = "white" :: any }, TextureHolder)
end

-- x instanceof a class: the class or one of its parents is x's metatable.
local function isA(x: any, class: Class): boolean
	local parent = if type(x) == "table" then getmetatable(x) else nil
	while type(parent) == "table" do
		if parent == class then
			return true
		end
		parent = getmetatable(parent :: any)
	end
	return false
end

local function isContent(x: any): boolean
	return isA(x, (require :: any)("../ctype/UnlockableContent"))
end

local function isBuilding(x: any): boolean
	return (require :: any)("../entities/Building").instanceOf(x)
end

function TextureHolder.write(self: any, json: any)
	local value = self.value
	if type(value) == "string" then
		json:writeValueNamed("string", value)
	elseif isContent(value) then
		json:writeValueNamed("content", value.name)
	elseif isBuilding(value) then
		json:writeValueNamed("building", value:pos())
	end
end

function TextureHolder.read(self: any, _json: any, jsonData: any)
	if jsonData:has("string") then
		self.value = jsonData:get("string"):asString()
	elseif jsonData:has("content") then
		self.value = vars().content:byName(jsonData:get("content"):asString())
	elseif jsonData:has("building") then
		self.value = vars().world:build(jsonData:get("building"):asInt())
	else
		self.value = "white"
	end
end

-- texture instanceof LogicDisplayBuild d && d.isAdded(), and for a CanvasBuild.
local function isDisplay(texture: any): boolean
	local LogicDisplayBuild = (require :: any)("../world/blocks/logic/LogicDisplay").LogicDisplayBuild
	return Obj.instanceOf(texture, LogicDisplayBuild) and texture:isAdded()
end

local function isCanvas(texture: any): boolean
	local CanvasBuild = (require :: any)("../world/blocks/logic/CanvasBlock").CanvasBuild
	return Obj.instanceOf(texture, CanvasBuild) and texture:isAdded()
end

local function textureClass(): any
	return (require :: any)("../arc/graphics/Texture")
end

local function lookupRegion(texture: any, out: any)
	local Core = core()
	if type(texture) == "string" then
		local region = Core.atlas:find(texture)
		if region:found() then
			out:set(region)
		elseif rawget(Core, "assets") ~= nil and Core.assets:isLoaded(texture, textureClass()) then
			out:set(Core.assets:get(texture, textureClass()))
		else
			out:set(Core.atlas:find("error"))
		end
	elseif isContent(texture) then
		out:set(texture.fullIcon)
	elseif isDisplay(texture) then
		texture.rootDisplay:ensureBuffer()
		texture.rootDisplay:getBufferRegion(out)
	elseif isCanvas(texture) then
		texture:updateTexture()
		if texture.texture ~= nil then
			out:set(texture.texture)
		end
	else
		out:set(Core.atlas:find("error"))
	end
end

local function prepareTexture(marker: ObjectiveMarker, texture: any)
	if type(texture) ~= "table" then
		return
	elseif isDisplay(texture) then
		local display = texture.rootDisplay
		if display.buffer == nil or display.buffer:isDisposed() then
			marker:setTexture("error")
		else
			display:processCommands()
		end
	elseif isCanvas(texture) then
		if texture.texture == nil or texture.texture:isDisposed() then
			marker:setTexture("error")
		else
			texture:updateTexture()
		end
	end
end

-- Displays a texture with specified name.
local TextureMarker = extend("TextureMarker", PosMarker)

function TextureMarker.new(texture: any?, x: number?, y: number?, width: number?, height: number?): ObjectiveMarker
	local self = newPosMarker(TextureMarker, x, y)
	-- Zero width/height scales marker to original texture's size
	self.rotation = 0
	self.width = if width == nil then 0 else f32(width)
	self.height = if height == nil then 0 else f32(height)
	self.texture = TextureHolder.new()
	if x ~= nil then
		self.texture.value = texture
	end
	self.color = Color.white:cpy()

	self.fetchedRegion = nil
	return self
end

function TextureMarker.control(self: ObjectiveMarker, type: any, p1: number, p2: number, p3: number)
	PosMarker.control(self, type, p1, p2, p3)

	local name = type.name
	if not isNaN(p1) then
		if name == "rotation" then
			self.rotation = f32(p1)
		elseif name == "textureSize" then
			self.width = toWorld(p1)
		elseif name == "color" then
			self.color:fromDouble(p1)
		end
	end

	if not isNaN(p2) then
		if name == "textureSize" then
			self.height = toWorld(p2)
		end
	end
end

function TextureMarker.draw(self: ObjectiveMarker, scaleFactor: number)
	local Draw = (require :: any)("../arc/graphics/g2d/Draw")
	if self.fetchedRegion == nil then
		self:setTexture(self.texture.value)
	end
	prepareTexture(self, self.texture.value)

	local width, height = self.width, self.height
	local region = self.fetchedRegion

	-- Zero width/height scales marker to original texture's size
	if Mathf.equal(width, 0) then
		width = region.width * region:scl() * Draw.xscl
	end
	if Mathf.equal(height, 0) then
		height = region.height * region:scl() * Draw.yscl
	end

	Draw.z(self.drawLayer)
	Draw.color(self.color)
	Draw.rect(region, self.pos.x, self.pos.y, width * scaleFactor, height * scaleFactor, self.rotation)
end

function TextureMarker.setTexture(self: ObjectiveMarker, texture: any)
	self.texture.value = texture

	if vars().headless then
		return
	end
	if self.fetchedRegion == nil then
		self.fetchedRegion = (require :: any)("../arc/graphics/g2d/TextureRegion").new()
	end
	lookupRegion(texture, self.fetchedRegion)
end

local QuadMarker = extend("QuadMarker", ObjectiveMarker)

-- vertices is a Luau array of 24 floats, x, y, color, u, v and mix color four times over: Java's vertices[i] is
-- vertices[i + 1].
function QuadMarker.new(): ObjectiveMarker
	local self = newMarker(QuadMarker)
	self.texture = TextureHolder.new()
	self.vertices = table.create(24, 0)
	self.mapRegion = true

	self.fetchedRegion = nil
	for i = 0, 3 do
		self.vertices[i * 6 + 2 + 1] = Color.white:toFloatBits()
		self.vertices[i * 6 + 5 + 1] = Color.clearFloatBits
	end
	return self
end

function QuadMarker.draw(self: ObjectiveMarker, _scaleFactor: number)
	local Draw = (require :: any)("../arc/graphics/g2d/Draw")
	if self.fetchedRegion == nil then
		self:setTexture(self.texture.value)
	end
	prepareTexture(self, self.texture.value)

	Draw.z(self.drawLayer)
	Draw.vert(self.fetchedRegion.texture, self.vertices, 0, #self.vertices)
end

local function packedColor(p: number): number
	return Color.new():fromDouble(p):toFloatBits()
end

local function setPos(self: ObjectiveMarker, i: number, x: number, y: number)
	if i >= 0 and i < 4 then
		if not isNaN(x) then
			self.vertices[i * 6 + 1] = toWorld(x)
		end
		if not isNaN(y) then
			self.vertices[i * 6 + 1 + 1] = toWorld(y)
		end
	end
end

local function setColor(self: ObjectiveMarker, i: number, c: number)
	if i >= 0 and i < 4 then
		self.vertices[i * 6 + 2 + 1] = packedColor(c)
	end
end

local function clamps(wrap: any): boolean
	local TextureWrap = (require :: any)("../arc/graphics/Texture").TextureWrap
	return wrap ~= TextureWrap.mirroredRepeat and wrap ~= TextureWrap["repeat"]
end

local function setUv(self: ObjectiveMarker, i: number, u: number, v: number)
	if vars().headless then
		return
	end

	if i >= 0 and i < 4 then
		if self.fetchedRegion == nil then
			self:setTexture(self.texture)
		end
		local region = self.fetchedRegion

		if not isNaN(u) then
			local value = if clamps(region.texture:getUWrap()) then Mathf.clamp(f32(u)) else f32(u)
			self.vertices[i * 6 + 3 + 1] = Mathf.map(value, region.u, region.u2)
		end
		if not isNaN(v) then
			local value = if clamps(region.texture:getVWrap()) then f32(1 - Mathf.clamp(f32(v))) else f32(1 - f32(v))
			self.vertices[i * 6 + 4 + 1] = Mathf.map(value, region.v, region.v2)
		end
	end
end

function QuadMarker.control(self: ObjectiveMarker, type: any, p1: number, p2: number, p3: number)
	ObjectiveMarker.control(self, type, p1, p2, p3)

	local name = type.name
	if not isNaN(p1) then
		if name == "color" then
			local col = packedColor(p1)
			for i = 0, 3 do
				self.vertices[i * 6 + 2 + 1] = col
			end
		elseif name == "pos" then
			self.vertices[1] = toWorld(p1)
		elseif name == "posi" then
			setPos(self, toInt(p1), p2, p3)
		elseif name == "uvi" then
			setUv(self, toInt(p1), p2, p3)
		end
	end

	if not isNaN(p2) then
		if name == "pos" then
			-- p1, as upstream has it.
			self.vertices[2] = toWorld(p1)
		end
	end

	if not isNaN(p1) and not isNaN(p2) then
		if name == "colori" then
			setColor(self, toInt(p1), p2)
		end
	end
end

local function unmap(x: number, from: number, to: number): number
	if Mathf.equal(from, to) then
		return x
	end
	return f32(f32(x - from) / f32(to - from))
end

function QuadMarker.setTexture(self: ObjectiveMarker, texture: any)
	self.texture.value = texture
	if vars().headless then
		return
	end

	local firstUpdate = self.fetchedRegion == nil

	if firstUpdate then
		self.fetchedRegion = (require :: any)("../arc/graphics/g2d/TextureRegion").new()
	end
	local region = self.fetchedRegion
	local u, v, u2, v2 = region.u, region.v, region.u2, region.v2

	lookupRegion(texture, region)

	if firstUpdate then
		if self.mapRegion then
			self.mapRegion = false
			for i = 0, 3 do
				setUv(self, i, self.vertices[i * 6 + 3 + 1], self.vertices[i * 6 + 4 + 1])
			end
		end
	else
		for i = 0, 3 do
			setUv(
				self,
				i,
				unmap(self.vertices[i * 6 + 3 + 1], u, u2),
				f32(1 - unmap(self.vertices[i * 6 + 4 + 1], v, v2))
			)
		end
	end
end

-- Displays a single point light.
local LightMarker = extend("LightMarker", PosMarker)

function LightMarker.new(x: number?, y: number?, a: any?, color: any?): ObjectiveMarker
	local self = newPosMarker(LightMarker, x, y)
	self.radius = 5
	if type(a) == "number" then
		self.radius = f32(a)
		self.color = color
	elseif a ~= nil then
		self.color = a
	else
		self.color = Color.valueOf("ffd37f")
	end
	return self
end

function LightMarker.drawLight(self: ObjectiveMarker, scaleFactor: number)
	local rad = f32(f32(self.radius * vars().tilesize) * scaleFactor)

	lights():add(self.pos.x, self.pos.y, rad, self.color, self.color.a)
end

function LightMarker.control(self: ObjectiveMarker, type: any, p1: number, p2: number, p3: number)
	PosMarker.control(self, type, p1, p2, p3)

	if not isNaN(p1) then
		if type.name == "radius" then
			self.radius = f32(p1)
		elseif type.name == "color" then
			self.color:fromDouble(p1)
		end
	end
end

MapObjectives.registerObjective(
	ResearchObjective,
	ProduceObjective,
	ItemObjective,
	CoreItemObjective,
	BuildCountObjective,
	UnitCountObjective,
	DestroyUnitsObjective,
	TimerObjective,
	DestroyBlockObjective,
	DestroyBlocksObjective,
	DestroyCoreObjective,
	CommandModeObjective,
	FlagObjective
)

MapObjectives.registerMarker(
	ShapeTextMarker,
	PointMarker,
	ShapeMarker,
	TextMarker,
	LineMarker,
	TextureMarker,
	QuadMarker,
	LightMarker
)

MapObjectives.registerLegacyMarker("Minimap", PointMarker)

return MapObjectives
