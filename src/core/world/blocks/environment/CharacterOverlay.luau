--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/CharacterOverlay.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: charToData takes a UTF-16 unit; CharOverlayData is written out.

-- A floor overlay that draws one character of a reduced set per tile, set in the editor.
--
-- The translation: charToData takes a Java char (a UTF-16 unit) as a number, and returns a Java byte as a number.
--
-- CharOverlayData is the packer upstream's annotation processor generates from CharOverlayDataStruct: a byte that holds
-- the character in its low 6 bits and the rotation in the top 2. A config that is an Integer in Java is a whole number
-- here.
local Character = require("../../../java/Character")
local Color = require("../../../arc/graphics/Color")
local Draw = require("../../../arc/graphics/g2d/Draw")
local JavaString = require("../../../java/JavaString")
local Num = require("../../../java/Num")
local OverlayFloor = require("./OverlayFloor")
local Vars = require("../../../Vars")

local CharacterOverlay = setmetatable({}, OverlayFloor)
CharacterOverlay.__index = CharacterOverlay

export type CharacterOverlay = any

local CharOverlayData = {}
CharacterOverlay.CharOverlayData = CharOverlayData

function CharOverlayData.get(character: number, rotation: number): number
	return Num.int8(bit32.bor(bit32.band(character, 0x3f), bit32.lshift(bit32.band(rotation, 0x3), 6)))
end

function CharOverlayData.character(data: number): number
	return bit32.band(data, 0x3f)
end

function CharOverlayData.rotation(data: number): number
	return bit32.band(bit32.rshift(data, 6), 0x3)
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

-- The index of c's uppercase in chars, or -1.
local function indexOf(c: number): number
	local upper = Character.toUpperCase(c)
	if upper > 127 then
		return -1
	end
	local at = string.find(CharacterOverlay.chars, string.char(upper), 1, true)
	return if at == nil then -1 else at - 1
end

-- text.charAt(0).
local function firstChar(text: string): number
	return buffer.readu16((JavaString.toChars(text)), 0)
end

-- charToData(c): the index of c's uppercase in chars, or 0 when it isn't there.
function CharacterOverlay.charToData(c: number): number
	return math.max(indexOf(c), 0)
end

function CharacterOverlay.drawBase(self: CharacterOverlay, tile: any)
	Draw.color(self.color)
	local letterChar = CharOverlayData.character(tile.overlayData)
	Draw.rect(
		self.letterRegions[letterChar + 1],
		tile:worldx(),
		tile:worldy(),
		CharOverlayData.rotation(tile.overlayData) * 90
	)
	Draw.color()
end

function CharacterOverlay.getConfig(_self: CharacterOverlay, tile: any): any
	return tile.overlayData
end

function CharacterOverlay.drawPlanRegion(self: CharacterOverlay, plan: any, _list: any)
	local data = 0
	if type(plan.config) == "number" and plan.config % 1 == 0 then
		data = Num.int8(plan.config)
	end

	local letterChar = CharOverlayData.character(data)
	local reg = self.letterRegions[letterChar + 1]

	Draw.tint(self.color)
	Draw.rect(reg, plan:drawx(), plan:drawy(), plan.rotation * 90)
	Draw.tint(Color.white)
end

function CharacterOverlay.onPicked(_self: CharacterOverlay, tile: any)
	(Vars :: any).control.input.rotation = CharOverlayData.rotation(tile.overlayData)
end

function CharacterOverlay.buildEditorConfig(self: CharacterOverlay, table_: any)
	local config = self.lastConfig
	local at = if type(config) == "number" and config % 1 == 0 then CharOverlayData.character(Num.int8(config)) else 0
	table_
		:field(string.sub(CharacterOverlay.chars, at + 1, at + 1), function(val: string)
			if JavaString.length(val) == 1 then
				self.lastConfig = CharacterOverlay.charToData(firstChar(val))
			end
		end)
		:valid(function(t: string): boolean
			return JavaString.length(t) == 1 and indexOf(firstChar(t)) ~= -1
		end)
		:maxTextLength(1)
end

function CharacterOverlay.placeEnded(_self: CharacterOverlay, tile: any, _builder: any, rotation: number, config: any)
	local data = 0
	if type(config) == "number" and config % 1 == 0 then
		data = Num.int8(config)
	end
	tile.overlayData = CharOverlayData.get(data, Num.int8(rotation))
end

function CharacterOverlay.editorPicked(self: CharacterOverlay, tile: any)
	self.lastConfig = CharOverlayData.character(tile.overlayData)
end

return CharacterOverlay
