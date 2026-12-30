--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/core/ContentLoader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the base content is made from data.

-- Holds every piece of content by type, id and name. Vars.content is the game's.
--
-- createBaseContent builds the base game's content from the data modules (src/core/content/ContentData.luau), in
-- upstream's order, rather than from upstream's content classes (Items.java, Blocks.java), which set the same values.
local ContentType = require("../ctype/ContentType")
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Fi = require("../arc/files/Fi")
local Log = require("../arc/util/Log")
local Obj = require("../java/Obj")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Seq = require("../arc/struct/Seq")
local PlanetGrid = require("../graphics/g3d/PlanetGrid")
local SaveFileReader = require("../io/SaveFileReader")
local Threads = require("../arc/util/Threads")
local Throwable = require("../java/Throwable")

local ContentLoader = {}
ContentLoader.__index = ContentLoader

export type ContentLoader = typeof(setmetatable(
	{} :: {
		contentNameMap: { any },
		contentMap: { any },
		nameMap: any,
		currentMod: any?,
		lastAdded: any?,
		initialization: any,
		temporaryMapper: any?,
	},
	ContentLoader
))

-- x instanceof MappableContent. (Required here, on use: the content classes require Vars, which holds this loader.)
local function isMappable(x: any): boolean
	return Obj.instanceOf(x, (require :: any)("../ctype/MappableContent"))
end

function ContentLoader.new(): ContentLoader
	local self = setmetatable({
		-- By ordinal, from 1: contentNameMap[type.ordinal + 1].
		contentNameMap = table.create(#ContentType.all),
		contentMap = table.create(#ContentType.all),
		nameMap = ObjectMap.new(),
		currentMod = nil,
		lastAdded = nil,
		initialization = ObjectSet.new(),
		temporaryMapper = nil :: any?,
	}, ContentLoader)
	for _, type in ContentType.all do
		self.contentMap[type.ordinal + 1] = Seq.new()
		self.contentNameMap[type.ordinal + 1] = ObjectMap.new()
	end
	return self
end

function ContentLoader.copy(self: ContentLoader): ContentLoader
	local result = ContentLoader.new()
	result.initialization:addAll(self.initialization)
	result.lastAdded = self.lastAdded
	result.currentMod = self.currentMod
	result.temporaryMapper = self.temporaryMapper
	result.nameMap:putAll(self.nameMap)
	for i = 1, #self.contentMap do
		result.contentMap[i]:addAll(self.contentMap[i])
		result.contentNameMap[i]:putAll(self.contentNameMap[i])
	end
	return result
end

-- Creates all base types. Each holder's load() constructs its type's content from the dump in upstream's order, which
-- gives each its id; ContentData.finish then sets every value.
-- (Required here, on first use: the content classes require Vars, which holds this loader.)
function ContentLoader.createBaseContent(_self: ContentLoader)
	local Blocks = (require :: any)("../content/Blocks")
	local Bullets = (require :: any)("../content/Bullets")
	local ContentData = (require :: any)("../content/ContentData")
	local ErekirTechTree = (require :: any)("../content/ErekirTechTree")
	local Fx = (require :: any)("../content/Fx")
	local Items = (require :: any)("../content/Items")
	local Liquids = (require :: any)("../content/Liquids")
	local Loadouts = (require :: any)("../content/Loadouts")
	local Planets = (require :: any)("../content/Planets")
	local SectorPresets = (require :: any)("../content/SectorPresets")
	local SerpuloTechTree = (require :: any)("../content/SerpuloTechTree")
	local StatusEffects = (require :: any)("../content/StatusEffects")
	local TeamEntries = (require :: any)("../content/TeamEntries")
	local UnitCommand = (require :: any)("../ai/UnitCommand")
	local UnitStance = (require :: any)("../ai/UnitStance")
	local UnitTypes = (require :: any)("../content/UnitTypes")
	local Weathers = (require :: any)("../content/Weathers")

	UnitCommand.loadAll()
	TeamEntries.load()
	Items.load()
	UnitStance.loadAll() -- needs to access items
	-- Fx's statics initialize on first use upstream, in StatusEffects.load (StatusEffect's field initializers read
	-- Fx.none): this load is that first use.
	Fx.load()
	StatusEffects.load()
	Liquids.load()
	-- The bullets that UnitTypes and Blocks make inline come after these, in id order, so loading them all here
	-- gives each its id; load() also binds Bullets' statics to the holder.
	Bullets.load()
	UnitTypes.load()
	Threads.rest()
	Blocks.load()
	Threads.rest()
	Loadouts.load()
	Weathers.load()
	Planets.load()
	SectorPresets.load()
	SerpuloTechTree.load()
	Threads.rest()
	ErekirTechTree.load()
	Threads.rest()
	ContentData.finish()
	Blocks.sorts()
end

-- Creates mod content, if applicable.
function ContentLoader.createModContent(_self: ContentLoader)
	local mods = ((require :: any)("../Vars") :: any).mods
	if mods ~= nil then
		mods:loadContent()
	end
end

-- Logs content statistics.
function ContentLoader.logContent(self: ContentLoader)
	-- check up ID mapping, make sure it's linear (debug only)
	for _, arr in self.contentMap do
		for i = 0, arr.size - 1 do
			local id = arr:get(i).id
			if id ~= i then
				error(
					Throwable.new(
						"java.lang.IllegalArgumentException",
						`Out-of-order IDs for content '{arr:get(i):toString()}' (expected {i} but got {id})`
					),
					0
				)
			end
		end
	end

	Log.debug("--- CONTENT INFO ---")
	local total = 0
	for k, type in ContentType.all do
		Log.debug("[@]: loaded @", { type.name, self.contentMap[k].size })
		total += self.contentMap[k].size
	end
	Log.debug("Total content loaded: @", { total })
	Log.debug("-------------------")
end

-- Calls init() and then postInit() on everything. Use only after all modules have been created.
function ContentLoader.init(self: ContentLoader)
	self:initialize("init")
	self:initialize("postInit")
	-- Vars is required here, on use: it requires this module.
	local logicVars = (require :: any)("../Vars").logicVars
	if logicVars ~= nil then
		Threads.rest(true)
		logicVars:init()
	end
	Events.fire(EventType.ContentInitEvent.new())
end

-- Calls loadIcon() and load() on everything. Use only after all modules have been created on the client.
function ContentLoader.load(self: ContentLoader)
	self:initialize("loadIcon")
	self:initialize("load")
	-- The planets' meshes are made.
	PlanetGrid.release()
end

-- Calls the method of the given name on every piece of content, once per name: upstream keys this by the method
-- reference (Content::init), here by its name. Java wraps what one throws in a RuntimeException; here it goes on as it is.
function ContentLoader.initialize(self: ContentLoader, method: string)
	if self.initialization:contains(method) then
		return
	end
	for _, type in ContentType.all do
		for _, content in self.contentMap[type.ordinal + 1] do
			if content.minfo.mod == nil then
				content[method](content)
			else
				local ok, err = pcall(content[method], content)
				if not ok then
					local thrown = Throwable.of(err)
					local mods = ((require :: any)("../Vars") :: any).mods
					if mods == nil or string.find(thrown:printStackTrace(), "[Nn]ot yet ported") then
						error(err, 0)
					end
					Log.errThrowable(thrown)
					mods:handleContentError(content, thrown)
				end
			end
			-- There are a thousand of them.
			Threads.rest()
		end
	end
	self.initialization:add(method)
end

-- Loads block colors.
function ContentLoader.loadColors(self: ContentLoader)
	local Core = (require :: any)("../arc/Core")
	local pixmap = (require :: any)("../arc/graphics/Pixmap").new(Core.files:internal("sprites/block_colors.png"))
	for i = 0, pixmap.width - 1 do
		if self:blocks().size > i then
			local color = pixmap:get(i, 0)

			if color == 0 or color == 255 then
				continue
			end

			local block = self:block(i) :: any
			block.mapColor:rgba8888(color)
			--partial alpha colors indicate a square sprite
			block.squareSprite = block.mapColor.a > 0.5
			block.mapColor.a = 1
			block.hasColor = true
		end
	end
	pixmap:dispose()
	local ColorMapper = (require :: any)("../world/ColorMapper")
	ColorMapper.load()
end

-- The last piece of content created, for error-handling purposes.
function ContentLoader.getLastAdded(self: ContentLoader): any?
	return self.lastAdded
end

-- Removes the last content added in case of an exception.
function ContentLoader.removeLast(self: ContentLoader)
	local last: any = self.lastAdded
	if last == nil then
		return
	end
	local ordinal = last:getContentType().ordinal + 1
	if self.contentMap[ordinal]:peek() == last then
		self.contentMap[ordinal]:pop()
		if isMappable(last) then
			self.contentNameMap[ordinal]:remove(last.name)
		end
	end
end

function ContentLoader.handleContent(self: ContentLoader, content: any)
	self.lastAdded = content
	self.contentMap[content:getContentType().ordinal + 1]:add(content)
end

function ContentLoader.setCurrentMod(self: ContentLoader, mod: any?)
	self.currentMod = mod
end

function ContentLoader.transformName(self: ContentLoader, name: string): string
	return if self.currentMod == nil then name else (self.currentMod :: any).name .. "-" .. name
end

function ContentLoader.handleMappableContent(self: ContentLoader, content: any)
	local ordinal = content:getContentType().ordinal + 1
	if self.contentNameMap[ordinal]:containsKey(content.name) then
		local list = self.contentMap[ordinal]
		-- This method is only called when registering content, and after handleContent. If this is the last
		-- registered content, and it is invalid, make sure to remove it from the list to prevent invalid stuff from
		-- being registered.
		if list.size > 0 and list:peek() == content then
			list:pop()
		end
		error(
			Throwable.new(
				"java.lang.IllegalArgumentException",
				`Two content objects defined with the same name: '{content.name}'`
			),
			0
		)
	end
	if self.currentMod ~= nil then
		content.minfo.mod = self.currentMod
		if content.minfo.sourceFile == nil then
			content.minfo.sourceFile = Fi.new(content.name)
		end
	end
	self.contentNameMap[ordinal]:put(content.name, content)
	self.nameMap:put(content.name, content)
end

-- The content a save's ids stand for while it is read, by type's ordinal from 1, or nil for none. Each type's is
-- Java's array: its length n, and its content by id from 1, nil where the game no longer has it.
function ContentLoader.setTemporaryMapper(self: ContentLoader, temporaryMapper: any?)
	self.temporaryMapper = temporaryMapper
end

-- The last registered content with the specified name. Note that the content loader makes no attempt to resolve name
-- conflicts. This method can be unreliable.
function ContentLoader.byName(self: ContentLoader, name: string): any?
	return self.nameMap:get(name)
end

-- The content of each type, by ordinal from 1.
function ContentLoader.getContentMap(self: ContentLoader): { any }
	return self.contentMap
end

function ContentLoader.each(self: ContentLoader, cons: (any) -> ())
	for _, seq in self.contentMap do
		seq:each(cons)
	end
end

function ContentLoader.getByName(self: ContentLoader, type: any, name: string?): any?
	if name == nil then
		return nil
	end
	-- Load fallbacks. (Upstream names the map through SaveVersion, which inherits it from SaveFileReader.)
	if type == ContentType.block then
		name = SaveFileReader.modContentNameMap:get(name, name)
	end
	return self.contentNameMap[type.ordinal + 1]:get(name)
end

function ContentLoader.getByID(self: ContentLoader, type: any, id: number): any?
	local list = self.contentMap[type.ordinal + 1]
	local mapped = if self.temporaryMapper ~= nil then self.temporaryMapper[type.ordinal + 1] else nil
	if mapped ~= nil and mapped.n ~= 0 then
		-- -1 = invalid content
		if id < 0 then
			return nil
		end
		if mapped.n <= id or mapped[id + 1] == nil then
			return list:get(0) -- default value is always ID 0
		end
		return mapped[id + 1]
	end

	if id >= list.size or id < 0 then
		return nil
	end
	return list:get(id)
end

function ContentLoader.getBy(self: ContentLoader, type: any): any
	return self.contentMap[type.ordinal + 1]
end

function ContentLoader.getNamesBy(self: ContentLoader, type: any): any
	return self.contentNameMap[type.ordinal + 1]
end

-- Only use this for modded/data patcher content.
function ContentLoader.remove(self: ContentLoader, content: any?)
	if content == nil then
		return
	end
	local type = (content :: any):getContentType()
	self:getBy(type):remove(content)
	if isMappable(content) then
		local name = (content :: any).name
		self:getNamesBy(type):remove(name)
		if self.nameMap:get(name) == content then
			self.nameMap:remove(name)
		end
	end

	(content :: any):removeContent()
end

function ContentLoader.items(self: ContentLoader): any
	return self:getBy(ContentType.item)
end

function ContentLoader.item(self: ContentLoader, a: number | string): any?
	return if type(a) == "number" then self:getByID(ContentType.item, a) else self:getByName(ContentType.item, a)
end

function ContentLoader.liquids(self: ContentLoader): any
	return self:getBy(ContentType.liquid)
end

function ContentLoader.liquid(self: ContentLoader, a: number | string): any?
	return if type(a) == "number" then self:getByID(ContentType.liquid, a) else self:getByName(ContentType.liquid, a)
end

function ContentLoader.bullets(self: ContentLoader): any
	return self:getBy(ContentType.bullet)
end

function ContentLoader.bullet(self: ContentLoader, id: number): any?
	return self:getByID(ContentType.bullet, id)
end

function ContentLoader.units(self: ContentLoader): any
	return self:getBy(ContentType.unit)
end

function ContentLoader.unit(self: ContentLoader, a: number | string): any?
	return if type(a) == "number" then self:getByID(ContentType.unit, a) else self:getByName(ContentType.unit, a)
end

function ContentLoader.blocks(self: ContentLoader): any
	return self:getBy(ContentType.block)
end

function ContentLoader.block(self: ContentLoader, a: number | string): any?
	return if type(a) == "number" then self:getByID(ContentType.block, a) else self:getByName(ContentType.block, a)
end

function ContentLoader.statusEffects(self: ContentLoader): any
	return self:getBy(ContentType.status)
end

function ContentLoader.statusEffect(self: ContentLoader, a: number | string): any?
	return if type(a) == "number" then self:getByID(ContentType.status, a) else self:getByName(ContentType.status, a)
end

function ContentLoader.weathers(self: ContentLoader): any
	return self:getBy(ContentType.weather)
end

function ContentLoader.weather(self: ContentLoader, name: string): any?
	return self:getByName(ContentType.weather, name)
end

function ContentLoader.sectors(self: ContentLoader): any
	return self:getBy(ContentType.sector)
end

function ContentLoader.sector(self: ContentLoader, name: string): any?
	return self:getByName(ContentType.sector, name)
end

function ContentLoader.planets(self: ContentLoader): any
	return self:getBy(ContentType.planet)
end

function ContentLoader.planet(self: ContentLoader, a: number | string): any?
	return if type(a) == "number" then self:getByID(ContentType.planet, a) else self:getByName(ContentType.planet, a)
end

function ContentLoader.unitStances(self: ContentLoader): any
	return self:getBy(ContentType.unitStance)
end

function ContentLoader.unitStance(self: ContentLoader, a: number | string): any?
	return if type(a) == "number"
		then self:getByID(ContentType.unitStance, a)
		else self:getByName(ContentType.unitStance, a)
end

function ContentLoader.unitCommands(self: ContentLoader): any
	return self:getBy(ContentType.unitCommand)
end

function ContentLoader.unitCommand(self: ContentLoader, a: number | string): any?
	return if type(a) == "number"
		then self:getByID(ContentType.unitCommand, a)
		else self:getByName(ContentType.unitCommand, a)
end

return ContentLoader
