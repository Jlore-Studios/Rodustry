--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ctype/Content.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no data patches; constructors are construct().

-- The base of every piece of content: an item, a block, a unit type. A content class is a table that is its instances'
-- metatable, its superclass's table its own metatable. Java's constructors are each class's construct(self, ...): it
-- runs on an instance that already has its final class, so a virtual call in a superclass's constructor
-- (getContentType here) reaches the subclass, as it does in Java. A subclass's construct calls its superclass's first,
-- then sets its own fields, as Java orders them; Class.new(...) makes an instance and constructs it.
--
-- Partial (port/status.json): isPatchContent waits for DataPatcher, the map data patches.
local Vars = require("../Vars")

local Content = {}
Content.__index = Content

-- Info on which mod a piece of content was loaded from.
local ModContentInfo = {}
ModContentInfo.__index = ModContentInfo
Content.ModContentInfo = ModContentInfo

export type ModContentInfo = typeof(setmetatable(
	{} :: {
		-- The mod that loaded this piece of content.
		mod: any?,
		-- File that this content was loaded from.
		sourceFile: any?,
		-- The error that occurred during loading, if applicable. Nil if no error occurred.
		error: string?,
		-- Base throwable that caused the error.
		baseError: any?,
		-- If this was loaded as part of a save, this is the associated content asset. Nil for mods.
		asset: any?,
	},
	ModContentInfo
))

function ModContentInfo.new(): ModContentInfo
	return setmetatable({}, ModContentInfo)
end

export type Content = any

-- Content(): takes the next id of its type and registers with Vars.content.
function Content.construct(self: Content)
	self.id = Vars.content:getBy(self:getContentType()).size
	-- Info on which mod this content was loaded from.
	self.minfo = ModContentInfo.new()
	-- If true, this content is invalid (added in a data patch and then removed).
	self.removed = false
	Vars.content:handleContent(self)
end

-- Returns the type name of this piece of content. This should return the same value for all instances of this
-- content type.
function Content.getContentType(_self: Content): any
	error("Content.getContentType is abstract", 2)
end

-- Called when this content is removed in a data patch.
function Content.removeContent(_self: Content) end

-- Called after all content and modules are created. Do not use to load regions or texture data!
function Content.init(_self: Content) end

-- Called after init().
function Content.postInit(_self: Content) end

-- Called after being patched.
function Content.afterPatch(_self: Content) end

-- Called after all content is created, only on non-headless versions. Use for loading regions or other image data.
function Content.load(_self: Content) end

-- Called right before load().
function Content.loadIcon(_self: Content) end

-- Whether an error occurred during mod loading.
function Content.hasErrored(self: Content): boolean
	return self.minfo.error ~= nil
end

-- Whether this is content from the base game.
function Content.isVanilla(self: Content): boolean
	return self.minfo.mod == nil
end

-- Whether this content is from a mod.
function Content.isModded(self: Content): boolean
	return not self:isVanilla()
end

-- Whether this content is from a map data patch. Not yet ported: DataPatcher.
function Content.isPatchContent(_self: Content): boolean
	error("Content.isPatchContent: not yet ported (DataPatcher)", 2)
end

function Content.compareTo(self: Content, c: Content): number
	return if self.id < c.id then -1 elseif self.id == c.id then 0 else 1
end

function Content.toString(self: Content): string
	return self:getContentType().name .. "#" .. self.id
end

-- Whether x is a Content: its class, or a superclass of its class, is Content.
function Content.instanceOf(x: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local class = getmetatable(x)
	while type(class) == "table" do
		if rawequal(class, Content) then
			return true
		end
		class = getmetatable(class)
	end
	return false
end

return Content
