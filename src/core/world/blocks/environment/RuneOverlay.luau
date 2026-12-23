--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/RuneOverlay.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: all but the UI, onPicked and the loading of its letters.

-- A floor overlay that draws runes per tile, set in the editor.
--
-- The translation: a Java byte[] is a Luau array of numbers from 1, each a signed byte, as ByteSeq holds them; a
-- Java String is a Luau string, read and written as Java's UTF-16 units (JavaString). bytesToString and
-- stringToBytes convert between the two.
--
-- A config that is an Integer in Java is a whole number here. editorPicked stores the tile's
-- byte as a Byte in Java, which is no Integer: placeEnded and the editor's field then ignore it. Here it is a table
-- that holds the byte, so they do too.
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": the editor's number field
-- (buildEditorConfig) and onPicked, which sets the player's input (Vars.control). letterRegions is an @Load field:
-- Block.load fills it, once that is ported.
local Color = require("../../../arc/graphics/Color")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Integer = require("../../../java/Integer")
local JavaString = require("../../../java/JavaString")
local Num = require("../../../java/Num")
local OverlayFloor = require("./OverlayFloor")

local readu16, writeu16 = buffer.readu16, buffer.writeu16

local RuneOverlay = setmetatable({}, OverlayFloor)
RuneOverlay.__index = RuneOverlay

export type RuneOverlay = any

local function notPorted(what: string): never
	error(`RuneOverlay: not yet ported ({what})`, 3)
end

RuneOverlay.characters = 109
RuneOverlay.unicodeOffset = 0x142B

function RuneOverlay.construct(self: RuneOverlay, name: string)
	OverlayFloor.construct(self, name)
	self.letterRegions = nil
	self.color = Color.white

	self.saveData = true
	self.variants = 0
	self.saveConfig = true
	self.editorConfigurable = true
end

function RuneOverlay.new(name: string): RuneOverlay
	local self = setmetatable({}, RuneOverlay)
	RuneOverlay.construct(self, name)
	return self
end

-- The rune data as the string the font shows: each byte shifted into the runes' block.
function RuneOverlay.bytesToString(data: { number }): string
	local chars = buffer.create(2 * #data)
	for i, b in data do
		writeu16(chars, 2 * (i - 1), Integer.band(b, 0xFF) + RuneOverlay.unicodeOffset)
	end
	return JavaString.fromChars(chars, 0, #data)
end

-- A displayed rune string back into rune data bytes. Garbage in the string makes garbage bytes, as Java's do.
function RuneOverlay.stringToBytes(s: string): { number }
	local units, count = JavaString.toChars(s)
	local out = table.create(count)
	for i = 1, count do
		out[i] = Num.int8(readu16(units, 2 * (i - 1)) - RuneOverlay.unicodeOffset)
	end
	return out
end

function RuneOverlay.drawBase(self: RuneOverlay, tile: any)
	Draw.color(self.color)
	local letter = bit32.band(tile.overlayData, 0xff)
	if letter < RuneOverlay.characters then
		Draw.rect(self.letterRegions[letter + 1], tile:worldx(), tile:worldy())
	end
	Draw.color()
end

function RuneOverlay.getConfig(_self: RuneOverlay, tile: any): any
	return tile.overlayData
end

function RuneOverlay.drawPlanRegion(self: RuneOverlay, plan: any, _list: any)
	local data = 0
	if type(plan.config) == "number" and plan.config % 1 == 0 then
		data = Num.int8(plan.config)
	end

	local letterChar = bit32.band(data, 0xff)

	if letterChar < RuneOverlay.characters then
		local reg = self.letterRegions[letterChar + 1]

		Draw.tint(self.color)
		Draw.rect(reg, plan:drawx(), plan:drawy())
		Draw.tint(Color.white)
	end
end

function RuneOverlay.onPicked(_self: RuneOverlay, _tile: any)
	-- Vars.control.input.rotation = CharOverlayData.rotation(tile.overlayData)
	notPorted("Vars.control")
end

function RuneOverlay.buildEditorConfig(_self: RuneOverlay, _table: any)
	notPorted("UI")
end

function RuneOverlay.placeEnded(_self: RuneOverlay, tile: any, _builder: any, _rotation: number, config: any)
	if type(config) == "number" and config % 1 == 0 then
		tile.overlayData = Num.int8(config)
	end
end

function RuneOverlay.editorPicked(self: RuneOverlay, tile: any)
	self.lastConfig = table.freeze({ byte = tile.overlayData })
end

return RuneOverlay
