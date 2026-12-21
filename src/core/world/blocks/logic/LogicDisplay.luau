--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/LogicDisplay.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, the command constants, GraphicsType, unpackSign and init's clip; no building or stats.

-- A screen logic draws on: processors append packed draw commands (the
-- command constants, one per GraphicsType but for the two virtual ones)
-- to its building's queue, and the building replays them into a frame
-- buffer of displaySize pixels square. Every placed display building is
-- listed in displays, which a reset clears, so a command can copy
-- another display's buffer by its index there.
--
-- The translation: the statics are module fields, as statics are, and
-- the static block's reset is wired where upstream's is. init's clip
-- reads Draw.scl upstream; Draw isn't ported and its scale is 1 in a
-- headless run, which the content dump's clip sizes confirm, so the
-- factor is written as that 1. DisplayCmd, upstream's generated
-- packed-command struct, comes with the logic executor (M11).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LogicDisplayBuild, upstream's inner class, comes
--     with the buildings, and with it the command queue, the transform
--     it saves and the frame buffer (gl-rendering, src/view's).
--   - Stats: setStats.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local EventType = require("../../../game/EventType")
local Events = require("../../../arc/Events")
local Integer = require("../../../java/Integer")
local JavaEnum = require("../../../java/JavaEnum")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Seq = require("../../../arc/struct/Seq")

local f32 = Num.f32

local LogicDisplay = setmetatable({}, Block)
LogicDisplay.__index = LogicDisplay

export type LogicDisplay = any

LogicDisplay.commandClear = 0
LogicDisplay.commandColor = 1
--virtual command, unpacked in instruction
LogicDisplay.commandColorPack = 2
LogicDisplay.commandStroke = 3
LogicDisplay.commandLine = 4
LogicDisplay.commandRect = 5
LogicDisplay.commandLineRect = 6
LogicDisplay.commandPoly = 7
LogicDisplay.commandLinePoly = 8
LogicDisplay.commandTriangle = 9
LogicDisplay.commandImage = 10
--note that this command actually only draws 1 character, unpacked in instruction
LogicDisplay.commandPrint = 11

LogicDisplay.commandTranslate = 12
LogicDisplay.commandScale = 13
LogicDisplay.commandRotate = 14
LogicDisplay.commandResetTransform = 15

LogicDisplay.displays = Seq.new(false)
-- When the content type of a draw command is this number, it counts as a display.
LogicDisplay.displayDrawType = 30

LogicDisplay.scaleStep = f32(0.05)

Events.on(EventType.ResetEvent, function(_e: any)
	LogicDisplay.displays:clear()
end)

local GraphicsType: { [string]: any } = {
	clear = JavaEnum.value("clear", 0),
	color = JavaEnum.value("color", 1),
	--virtual
	col = JavaEnum.value("col", 2),
	stroke = JavaEnum.value("stroke", 3),
	line = JavaEnum.value("line", 4),
	rect = JavaEnum.value("rect", 5),
	lineRect = JavaEnum.value("lineRect", 6),
	poly = JavaEnum.value("poly", 7),
	linePoly = JavaEnum.value("linePoly", 8),
	triangle = JavaEnum.value("triangle", 9),
	image = JavaEnum.value("image", 10),
	--note that this command actually only draws 1 character, unpacked in instruction
	print = JavaEnum.value("print", 11),
	translate = JavaEnum.value("translate", 12),
	scale = JavaEnum.value("scale", 13),
	rotate = JavaEnum.value("rotate", 14),
	reset = JavaEnum.value("reset", 15),
}
GraphicsType.all = table.freeze(JavaEnum.values(GraphicsType))
LogicDisplay.GraphicsType = table.freeze(GraphicsType)

export type GraphicsType = any

local function notPorted(what: string): never
	error(`LogicDisplay: not yet ported ({what})`, 3)
end

function LogicDisplay.construct(self: LogicDisplay, name: string)
	Block.construct(self, name)
	self.maxSides = 25

	self.displaySize = 64
	self.scaleFactor = 1
	self.backgroundColor = Pal.darkerMetal

	self.update = true
	self.solid = true
	self.canOverdrive = false
	self.group = BlockGroup.logic
	self.drawDisabled = false
	self.envEnabled = Env.any
end

function LogicDisplay.new(name: string): LogicDisplay
	local self = setmetatable({}, LogicDisplay)
	LogicDisplay.construct(self, name)
	return self
end

function LogicDisplay.setStats(_self: LogicDisplay)
	notPorted("Stats")
end

function LogicDisplay.init(self: LogicDisplay)
	Block.init(self)

	-- Draw.scl upstream: 1 in a headless run (the header says so).
	self.clipSize = Num.max(self.clipSize, f32(self.scaleFactor * 1 * self.displaySize))
end

function LogicDisplay.unpackSign(value: number): number
	return Integer.band(value, 511) * (if Integer.band(value, 512) ~= 0 then -1 else 1)
end

-- Whether x is a LogicDisplay: its class, or a superclass of its class, is LogicDisplay.
function LogicDisplay.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LogicDisplay then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LogicDisplay
