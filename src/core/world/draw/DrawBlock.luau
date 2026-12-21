--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and hooks; drawing and the atlas error.

-- An implementation of custom rendering behavior for a crafter block. This is used mostly for mods.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": what a subclass draws (rendering)
-- and finalIcons where it reaches Core.atlas. The empty hooks, icons, expectCrafter and the constructors'
-- data are whole, held to Java's by drawers.json (tools/extract/Vectors.java).
--
-- Where the port differs from Java:
--   - drawPlan(Block, plan, list) is drawPlanBlock here, beside the drawPlan boolean field DrawRegion and
--     DrawPower carry (CLAUDE.md, rule 3), as Weapon's shoot is shootUnit beside its field.
--   - adopt is port-only: it gives a content dump's plain drawer table its ported class in a new table, a
--     DrawMulti's drawers with it, as UnitType's init does its weapons; a class not ported stays the table.
--     Block's init runs it on a dumped drawer. An Interp object the dump carries (a PowIn by its power)
--     stays that table, so the content check still compares it; a hand-made drawer holds the function.
local Rand = require("../../arc/math/Rand")

local DrawBlock = {}
DrawBlock.__index = DrawBlock

export type DrawBlock = any

DrawBlock.rand = Rand.new()

local function notPorted(what: string): never
	error(`DrawBlock: not yet ported ({what})`, 3)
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
		return notPorted("Core.atlas")
	end
	local icons = self:icons(block)
	if #icons == 0 then
		return notPorted("Core.atlas")
	end
	return icons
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

function DrawBlock.adopt(drawer: any): any
	if type(drawer) ~= "table" or type(drawer["$class"]) ~= "string" or getmetatable(drawer) ~= nil then
		-- Already an instance (a constructor-made drawer ContentData filled from a dump of
		-- its own class): a DrawMulti's dumped inner drawers still take their classes.
		if type(drawer) == "table" and type(drawer.drawers) == "table" then
			for i, inner in drawer.drawers do
				drawer.drawers[i] = DrawBlock.adopt(inner)
			end
		end
		return drawer
	end
	local ContentData = (require :: any)("../../content/ContentData")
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
