--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: drawPlan(Block) is drawPlanBlock, and adopt is new.

-- An implementation of custom rendering behavior for a crafter block. This is used mostly for mods.
--
-- The constructors' data is held to Java's by drawers.json (tools/extract/Vectors.java), and what every drawer
-- draws by drawerdraws.json (tools/extract/VectorsView.java).
--
-- Where the port differs from Java:
--   - drawPlan(Block, plan, list) is drawPlanBlock here, beside the drawPlan boolean field DrawRegion and
--     DrawPower carry (CLAUDE.md, rule 3), as Weapon's shoot is shootUnit beside its field.
--   - adopt is port-only: it gives a content dump's plain drawer table its ported class in a new table, a
--     DrawMulti's drawers and a part-based drawer's parts with it, as UnitType's init does its weapons; a
--     class not ported stays the table.
--     Block's init runs it on a dumped drawer.
--   - A region is nil until load runs, and found takes that for a region the atlas hasn't.
local Core = require("../../arc/Core")
local Rand = require("../../arc/math/Rand")

local DrawBlock = {}
DrawBlock.__index = DrawBlock

export type DrawBlock = any

DrawBlock.rand = Rand.new()

-- Whether region was loaded and the atlas had it. A region is nil until load runs, which Java's drawing never sees.
function DrawBlock.found(region: any): boolean
	return region ~= nil and region:found()
end

function DrawBlock.construct(self: DrawBlock)
	-- If set, the icon is overridden to be these strings, in order. Each string is a suffix.
	self.iconOverride = nil
end

function DrawBlock.new(): DrawBlock
	local self = setmetatable({}, DrawBlock)
	DrawBlock.construct(self)
	return self
end

function DrawBlock.getRegionsToOutline(_self: DrawBlock, _block: any, _out: any) end

-- Draws the block itself.
function DrawBlock.draw(_self: DrawBlock, _build: any) end

-- Draws any extra light for the block.
function DrawBlock.drawLight(_self: DrawBlock, _build: any) end

-- Draws the planned version of this block.
function DrawBlock.drawPlanBlock(_self: DrawBlock, _block: any, _plan: any, _list: any) end

-- Load any relevant texture regions.
function DrawBlock.load(_self: DrawBlock, _block: any) end

-- The generated icons to be used for this block.
function DrawBlock.icons(_self: DrawBlock, _block: any): { any }
	return {}
end

function DrawBlock.finalIcons(self: DrawBlock, block: any): { any }
	if self.iconOverride ~= nil then
		local out = table.create(#self.iconOverride)
		for i, suffix in self.iconOverride do
			out[i] = Core.atlas:find(block.name .. suffix)
		end
		return out
	end
	local icons = self:icons(block)
	return if #icons == 0 then { Core.atlas:find("error") } else icons
end

function DrawBlock.expectCrafter(_self: DrawBlock, block: any): any
	local GenericCrafter = (require :: any)("../blocks/production/GenericCrafter")
	if not GenericCrafter.instanceOf(block) then
		error("ClassCastException: This drawer requires the block to be a GenericCrafter. Use a different drawer.", 2)
	end
	return block
end

-- Whether a class table is DrawBlock or extends it.
local function isDrawerClass(class: any): boolean
	local mt = class
	while mt ~= nil do
		if mt == DrawBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

local drawPartModule: any, objectMapModule: any, seqModule: any = nil, nil, nil

-- A part-based drawer's dumped parts (DrawTurret's and DrawBlockParts', ammo parts included) take
-- their classes the same way, and the lists and maps a decode left plain become Java's Seq and ObjectMap.
local function adoptParts(drawer: any)
	if type(drawer.parts) ~= "table" and type(drawer.ammoParts) ~= "table" then
		return
	end
	if seqModule == nil then
		drawPartModule = (require :: any)("../../entities/part/DrawPart")
		objectMapModule = (require :: any)("../../arc/struct/ObjectMap")
		seqModule = (require :: any)("../../arc/struct/Seq")
	end
	local DrawPart, ObjectMap, Seq = drawPartModule, objectMapModule, seqModule
	local function each(parts: any)
		for i, part in parts do
			parts[i] = DrawPart.adopt(part)
		end
	end
	if type(drawer.parts) == "table" then
		if not Seq.instanceOf(drawer.parts) then
			drawer.parts = Seq.new():addAll(drawer.parts)
		end
		for i = 0, drawer.parts.size - 1 do
			drawer.parts:set(i, DrawPart.adopt(drawer.parts:get(i)))
		end
	end
	local ammoParts = drawer.ammoParts
	if type(ammoParts) == "table" then
		if type(ammoParts["$map"]) == "table" then
			drawer.ammoParts = ObjectMap.new()
			for _, pair in ammoParts["$map"] do
				each(pair[2])
				drawer.ammoParts:put(pair[1], pair[2])
			end
		elseif getmetatable(ammoParts) ~= nil and type(ammoParts.values) == "function" then
			for _, ammo in ammoParts:values() do
				each(ammo)
			end
		end
	end
end

local contentDataModule: any = nil

function DrawBlock.adopt(drawer: any): any
	if type(drawer) ~= "table" or type(drawer["$class"]) ~= "string" or getmetatable(drawer) ~= nil then
		-- Already an instance (a constructor-made drawer ContentData filled from a dump of
		-- its own class): a DrawMulti's dumped inner drawers still take their classes.
		if type(drawer) == "table" and type(drawer.drawers) == "table" then
			for i, inner in drawer.drawers do
				drawer.drawers[i] = DrawBlock.adopt(inner)
			end
		end
		if type(drawer) == "table" then
			adoptParts(drawer)
		end
		return drawer
	end
	if contentDataModule == nil then
		contentDataModule = (require :: any)("../../content/ContentData")
	end
	local ContentData = contentDataModule
	local class = ContentData.module(drawer["$class"])
	if class == nil and drawer["$anon"] and drawer["$overrides"] ~= nil and #drawer["$overrides"] == 0 then
		class = ContentData.module(drawer["$extends"])
	end
	if class == nil or type(class.new) ~= "function" or not isDrawerClass(class) then
		return drawer
	end
	-- No construct: the dump holds every field the constructors set.
	local out = setmetatable({}, class)
	for key, value in drawer do
		if string.sub(key, 1, 1) ~= "$" then
			out[key] = value
		end
	end
	if type(out.drawers) == "table" then
		for i, inner in out.drawers do
			out.drawers[i] = DrawBlock.adopt(inner)
		end
	end
	adoptParts(out)
	return out
end

-- Whether x is a DrawBlock: its class, or a superclass of its class, is DrawBlock.
function DrawBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawBlock
