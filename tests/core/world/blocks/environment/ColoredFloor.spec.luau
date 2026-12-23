--!strict
-- Rodustry: original file (GPL-3.0).
-- The editor-tinted floors and overlays (src/core/world/blocks/environment/): ColoredFloor's white default,
-- CharacterOverlay's character codec, RuneOverlay's rune codec, and the tiled constructors. UI and
-- rendering paths error "not yet ported".

local assert = require("../../../../assert")
local CharacterOverlay = require("../../../../../src/core/world/blocks/environment/CharacterOverlay")
local Color = require("../../../../../src/core/arc/graphics/Color")
local ColoredFloor = require("../../../../../src/core/world/blocks/environment/ColoredFloor")
local drawn = require("../../../../drawn")
local RuneOverlay = require("../../../../../src/core/world/blocks/environment/RuneOverlay")
local TiledFloor = require("../../../../../src/core/world/blocks/environment/TiledFloor")
local TiledWall = require("../../../../../src/core/world/blocks/environment/TiledWall")
local Vars = require("../../../../../src/core/Vars")

local function setup()
	Vars.init()
end

return {
	["a colored floor saves its color, defaulting to white"] = function()
		setup()
		local floor = ColoredFloor.new("colored-floor")
		assert.equal(floor.saveData, true)
		assert.equal(floor.editorConfigurable, true)
		assert.equal(floor.saveConfig, true)
		floor:init()
		assert.equal(floor.defaultColor, Color.white)
		assert.equal(floor.defaultColorRgba, Color.white:rgba())
		assert.equal(floor.lastConfig, Color.white:rgba())
		assert.equal(
			drawn.drawnBy({ "colored-floor1", "colored-floor2", "colored-floor3" }, function()
				floor.variants = 1
				floor:load()
				floor:drawBase(drawn.tileOf(floor))
			end),
			{ "colored-floor1" }
		)
	end,

	["CharacterOverlay holds upstream's 64 characters"] = function()
		assert.equal(#CharacterOverlay.chars, 64)
		assert.equal(string.sub(CharacterOverlay.chars, 1, 36), "ABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890")
	end,

	["charToData finds a character's index, uppercasing it first"] = function()
		assert.equal(CharacterOverlay.charToData(string.byte("A")), 0)
		assert.equal(CharacterOverlay.charToData(string.byte("Z")), 25)
		assert.equal(CharacterOverlay.charToData(string.byte("a")), 0, "lowercase maps to its uppercase")
		-- Upstream orders the digits 1 to 9, then 0.
		assert.equal(CharacterOverlay.charToData(string.byte("1")), 26)
		assert.equal(CharacterOverlay.charToData(string.byte("9")), 34)
		assert.equal(CharacterOverlay.charToData(string.byte("0")), 35)
		-- Magic pattern characters match literally, not as patterns.
		assert.equal(CharacterOverlay.charToData(string.byte("(")), 43)
		assert.equal(CharacterOverlay.charToData(string.byte(".")), 39)
		assert.equal(CharacterOverlay.charToData(string.byte("~")), 63)
		assert.equal(CharacterOverlay.charToData(string.byte(" ")), 0, "missing reads 0")
		assert.equal(CharacterOverlay.charToData(0x142B), 0, "a rune is not in the set")
	end,

	["rune bytes show as runes and read back, wrapping like Java's"] = function()
		assert.equal(RuneOverlay.characters, 109)
		assert.equal(RuneOverlay.unicodeOffset, 0x142B)
		local first = utf8.char(0x142B)
		assert.equal(RuneOverlay.bytesToString({ 0 }), first)
		assert.equal(RuneOverlay.stringToBytes(first), { 0 })
		assert.equal(RuneOverlay.stringToBytes(RuneOverlay.bytesToString({ -1, 0, 108 })), { -1, 0, 108 })
		assert.equal(RuneOverlay.bytesToString({}), "")
		-- (byte)("A" - unicodeOffset): Java's narrowing cast wraps the same way.
		assert.equal(RuneOverlay.stringToBytes("A"), { 22 })
	end,

	["a character overlay saves its letter, defaulting to white"] = function()
		setup()
		local overlay = CharacterOverlay.new("character-overlay")
		assert.equal(overlay.saveData, true)
		assert.equal(overlay.variants, 0)
		assert.equal(overlay.rotate, true)
		assert.equal(overlay.drawArrow, false)
		assert.equal(overlay.saveConfig, true)
		assert.equal(overlay.editorConfigurable, true)
		assert.equal(overlay.color, Color.white)
		assert.equal(
			drawn.drawnBy({ "character-overlay0" }, function()
				overlay:load()
				overlay:drawBase(drawn.tileOf(nil, overlay))
			end),
			{ "character-overlay0" }
		)

		local runes = RuneOverlay.new("rune-overlay")
		assert.equal(runes.saveData, true)
		assert.equal(runes.variants, 0)
		assert.equal(runes.saveConfig, true)
		assert.equal(runes.editorConfigurable, true)
		assert.equal(runes.color, Color.white)
		assert.equal(
			drawn.drawnBy({ "rune-overlay0" }, function()
				runes:load()
				runes:drawBase(drawn.tileOf(nil, runes))
			end),
			{ "rune-overlay0" }
		)
	end,

	["tiled floors and walls take their variants and size"] = function()
		setup()
		local floor = TiledFloor.new("tiled-floor")
		assert.equal(floor.maxSize, 3)
		local big = TiledFloor.new("big-floor", 2, 5)
		assert.equal(big.variants, 2)
		assert.equal(big.maxSize, 5)
		assert.equal(
			drawn.drawnBy({ "big-floor1", "big-floor2", "big-floor-1" }, function()
				big:load()
				big:drawMain(drawn.tileOf(big))
			end),
			{ "big-floor-1" }
		)

		local wall = TiledWall.new("tiled-wall")
		assert.equal(wall.maxSize, 3)
		local tall = TiledWall.new("tall-wall", 2, 4)
		assert.equal(tall.variants, 2)
		assert.equal(tall.maxSize, 4)
		assert.equal(
			drawn.drawnBy({ "tall-wall", "tall-wall-1" }, function()
				tall:load()
				tall:drawBase(drawn.tileOf(nil, nil, tall))
			end),
			{ "tall-wall-1" }
		)
	end,
}
