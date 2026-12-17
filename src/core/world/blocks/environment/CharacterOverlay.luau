--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/CharacterOverlay.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: chars and charToData; no drawing, Tile or UI.

-- A floor overlay that draws one character of a reduced set per tile, set in the editor.
--
-- The translation: charToData takes a Java char (a UTF-16 unit) as a number, and returns a Java byte as a number.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawBase and drawPlanRegion
-- (rendering), the editor's text field (buildEditorConfig), what reads or sets a Tile's or a plan's data (getConfig,
-- placeEnded, editorPicked, onPicked), and the packed overlay data (CharOverlayData), which comes with the Tile.
-- The letter regions stay nil.
local Character = require("../../../java/Character")
local Color = require("../../../arc/graphics/Color")
local OverlayFloor = require("./OverlayFloor")

local CharacterOverlay = setmetatable({}, OverlayFloor)
CharacterOverlay.__index = CharacterOverlay

export type CharacterOverlay = any

local function notPorted(what: string): never
	error(`CharacterOverlay: not yet ported ({what})`, 3)
end

-- A special reduced character set that fits in 6 bits! It is not ASCII!
CharacterOverlay.chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890"!?.,;:()[]{}<>|/@\\^-%+=#_&~'

function CharacterOverlay.construct(self: CharacterOverlay, name: string)
	OverlayFloor.construct(self, name)
	self.letterRegions = nil
	self.color = Color.white

	self.saveData = true
	self.variants = 0
	self.rotate = true
	self.drawArrow = false
	self.saveConfig = true
	self.editorConfigurable = true
end

function CharacterOverlay.new(name: string): CharacterOverlay
	local self = setmetatable({}, CharacterOverlay)
	CharacterOverlay.construct(self, name)
	return self
end

-- charToData(c): the index of c's uppercase in chars, or 0 when it isn't there.
function CharacterOverlay.charToData(c: number): number
	local upper = Character.toUpperCase(c)
	if upper > 255 then
		return 0
	end
	local at = string.find(CharacterOverlay.chars, string.char(upper), 1, true)
	return if at == nil then 0 else at - 1
end

function CharacterOverlay.drawBase(_self: CharacterOverlay, _tile: any)
	notPorted("rendering")
end

function CharacterOverlay.getConfig(_self: CharacterOverlay, _tile: any): any
	-- (int)tile.overlayData
	return notPorted("Tile")
end

function CharacterOverlay.drawPlanRegion(_self: CharacterOverlay, _plan: any, _list: any)
	notPorted("rendering")
end

function CharacterOverlay.onPicked(_self: CharacterOverlay, _tile: any)
	-- Vars.control.input.rotation = CharOverlayData.rotation(tile.overlayData)
	notPorted("Tile")
end

function CharacterOverlay.buildEditorConfig(_self: CharacterOverlay, _table: any)
	notPorted("UI")
end

function CharacterOverlay.placeEnded(
	_self: CharacterOverlay,
	_tile: any,
	_builder: any,
	_rotation: number,
	_config: any
)
	-- tile.overlayData = CharOverlayData.get(data, rotation)
	notPorted("Tile")
end

function CharacterOverlay.editorPicked(_self: CharacterOverlay, _tile: any)
	-- lastConfig = (int)CharOverlayData.character(tile.overlayData)
	notPorted("Tile")
end

return CharacterOverlay
