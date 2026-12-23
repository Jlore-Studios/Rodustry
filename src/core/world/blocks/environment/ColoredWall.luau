--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/ColoredWall.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but the drawing and the UI.

-- A static wall whose color each tile holds (in its extra data), set in the editor.
--
-- The translation: a config that is an Integer in Java is a whole number here.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawing
-- (drawBase, drawPlanRegion) and the editor's color picker (buildEditorConfig).
local Color = require("../../../arc/graphics/Color")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Integer = require("../../../java/Integer")
local StaticWall = require("./StaticWall")
local Tmp = require("../../../arc/util/Tmp")

local ColoredWall = setmetatable({}, StaticWall)
ColoredWall.__index = ColoredWall

export type ColoredWall = any

local function notPorted(what: string): never
	error(`ColoredWall: not yet ported ({what})`, 3)
end

-- If the alpha value of the color is set to this value, different colors are ignored and no border is drawn.
ColoredWall.flagIgnoreDifferentColor = 1
-- If the alpha value of the color is set to this value, the wall will have darkness applied, as other walls do.
ColoredWall.flagApplyDarkness = 2

function ColoredWall.construct(self: ColoredWall, name: string)
	StaticWall.construct(self, name)
	self.defaultColor = Color.white
	self.defaultColorRgba = 0

	self.saveData = true
	self.editorConfigurable = true
	self.saveConfig = true
end

function ColoredWall.new(name: string): ColoredWall
	local self = setmetatable({}, ColoredWall)
	ColoredWall.construct(self, name)
	return self
end

function ColoredWall.init(self: ColoredWall)
	StaticWall.init(self)
	self.defaultColorRgba = self.defaultColor:rgba()
	self.lastConfig = self.defaultColorRgba
end

function ColoredWall.getConfig(_self: ColoredWall, tile: any): any
	return tile.extraData
end

function ColoredWall.buildEditorConfig(_self: ColoredWall, _table: any)
	notPorted("UI")
end

function ColoredWall.drawBase(self: ColoredWall, tile: any)
	-- make sure to mask out the alpha channel - it's generally undesirable, and leads to invisible blocks when the data is
	-- not initialized
	Draw.colorInt(Integer.bor(tile.extraData, 0xff))
	StaticWall.drawBase(self, tile)
	Draw.color()
end

function ColoredWall.blockChanged(self: ColoredWall, tile: any)
	-- reset to white on first placement
	if tile.extraData == 0 then
		tile.extraData = self.defaultColorRgba
	end
end

function ColoredWall.placeEnded(_self: ColoredWall, tile: any, _builder: any, _rotation: number, config: any)
	-- config is assumed to be an integer RGBA color
	if type(config) == "number" and config % 1 == 0 then
		tile.extraData = config
	end
end

function ColoredWall.editorPicked(self: ColoredWall, tile: any)
	self.lastConfig = tile.extraData
end

function ColoredWall.drawPlanRegion(self: ColoredWall, plan: any, list: any)
	if type(plan.config) == "number" and plan.config % 1 == 0 then
		Draw.tint(Tmp.c1:setInt(Integer.bor(plan.config, 0xff)))
	end
	self:drawDefaultPlanRegion(plan, list)
end

function ColoredWall.checkAutotileSame(self: ColoredWall, tile: any, other: any): boolean
	return other ~= nil
		and other:block() == self
		and (tile.extraData == ColoredWall.flagIgnoreDifferentColor or tile.extraData == other.extraData)
end

function ColoredWall.isDarkened(_self: ColoredWall, tile: any): boolean
	return tile.extraData == ColoredWall.flagApplyDarkness
end

function ColoredWall.minimapColor(_self: ColoredWall, tile: any): number
	return Integer.bor(tile.extraData, 0xff)
end

return ColoredWall
