--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/ColoredWall.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing, Tile or UI.

-- A static wall whose color each tile holds (in its extra data), set in the editor.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawing (drawBase,
-- drawPlanRegion), the editor's color picker (buildEditorConfig), and what reads or sets a Tile's data (getConfig,
-- blockChanged, placeEnded, editorPicked, checkAutotileSame, isDarkened, minimapColor).
local Color = require("../../../arc/graphics/Color")
local StaticWall = require("./StaticWall")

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

function ColoredWall.getConfig(_self: ColoredWall, _tile: any): any
	return notPorted("Tile")
end

function ColoredWall.buildEditorConfig(_self: ColoredWall, _table: any)
	notPorted("UI")
end

function ColoredWall.drawBase(_self: ColoredWall, _tile: any)
	notPorted("rendering")
end

function ColoredWall.blockChanged(_self: ColoredWall, _tile: any)
	-- reset to white on first placement
	notPorted("Tile")
end

function ColoredWall.placeEnded(_self: ColoredWall, _tile: any, _builder: any, _rotation: number, _config: any)
	-- config is assumed to be an integer RGBA color
	notPorted("Tile")
end

function ColoredWall.editorPicked(_self: ColoredWall, _tile: any)
	notPorted("Tile")
end

function ColoredWall.drawPlanRegion(_self: ColoredWall, _plan: any, _list: any)
	notPorted("rendering")
end

function ColoredWall.checkAutotileSame(_self: ColoredWall, _tile: any, _other: any): boolean
	return notPorted("Tile")
end

function ColoredWall.isDarkened(_self: ColoredWall, _tile: any): boolean
	return notPorted("Tile")
end

function ColoredWall.minimapColor(_self: ColoredWall, _tile: any): number
	return notPorted("Tile")
end

return ColoredWall
