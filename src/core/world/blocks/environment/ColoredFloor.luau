--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/ColoredFloor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: no drawing, Tile or UI.

-- A floor whose color each tile holds (in its extra data), set in the editor.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawing (drawBase, drawOverlay,
-- drawPlanRegion), the editor's color picker (buildEditorConfig, showColorEdit), and what reads or sets a Tile's
-- data or the world's tiles (getConfig, sample, floorChanged, placeEnded, editorPicked, checkAutotileSame,
-- minimapColor).
local Color = require("../../../arc/graphics/Color")
local Floor = require("./Floor")

local ColoredFloor = setmetatable({}, Floor)
ColoredFloor.__index = ColoredFloor

export type ColoredFloor = any

local function notPorted(what: string): never
	error(`ColoredFloor: not yet ported ({what})`, 3)
end

-- If the alpha value of the color is set to this value, different colors are ignored and no border is drawn.
ColoredFloor.flagIgnoreDifferentColor = 1
-- If the alpha value of the color is set to this value, colors are interpolated across corners. This is essentially
-- linear filtering for the whole "image".
ColoredFloor.flagSmoothBlend = 2

function ColoredFloor.construct(self: ColoredFloor, name: string)
	Floor.construct(self, name)
	self.defaultColor = Color.white
	self.defaultColorRgba = 0

	self.saveData = true
	self.editorConfigurable = true
	self.saveConfig = true
end

function ColoredFloor.new(name: string): ColoredFloor
	local self = setmetatable({}, ColoredFloor)
	ColoredFloor.construct(self, name)
	return self
end

function ColoredFloor.init(self: ColoredFloor)
	Floor.init(self)
	self.defaultColorRgba = self.defaultColor:rgba()
	self.lastConfig = self.defaultColorRgba
end

function ColoredFloor.buildEditorConfig(_self: ColoredFloor, _table: any)
	notPorted("UI")
end

function ColoredFloor.showColorEdit(_t: any, _block: any)
	notPorted("UI")
end

function ColoredFloor.getConfig(_self: ColoredFloor, _tile: any): any
	-- tile.extraData
	return notPorted("Tile")
end

function ColoredFloor.drawBase(_self: ColoredFloor, _tile: any)
	notPorted("rendering")
end

function ColoredFloor.sample(
	_target: any,
	_tx1: number,
	_ty1: number,
	_tx2: number,
	_ty2: number,
	_tx3: number,
	_ty3: number,
	_tx4: number,
	_ty4: number
): number
	return notPorted("World")
end

function ColoredFloor.drawOverlay(_self: ColoredFloor, _tile: any)
	notPorted("rendering")
end

function ColoredFloor.floorChanged(_self: ColoredFloor, _tile: any)
	-- reset to white: tile.extraData = defaultColorRgba if it's 0
	notPorted("Tile")
end

function ColoredFloor.placeEnded(_self: ColoredFloor, _tile: any, _builder: any, _rotation: number, _config: any)
	-- config is assumed to be an integer RGBA color
	notPorted("Tile")
end

function ColoredFloor.editorPicked(_self: ColoredFloor, _tile: any)
	notPorted("Tile")
end

function ColoredFloor.drawPlanRegion(_self: ColoredFloor, _plan: any, _list: any)
	notPorted("rendering")
end

function ColoredFloor.checkAutotileSame(_self: ColoredFloor, _tile: any, _other: any): boolean
	return notPorted("Tile")
end

function ColoredFloor.minimapColor(_self: ColoredFloor, _tile: any): number
	-- tile.extraData | 0xff
	return notPorted("Tile")
end

return ColoredFloor
