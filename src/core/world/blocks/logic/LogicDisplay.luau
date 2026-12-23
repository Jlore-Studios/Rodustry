--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/LogicDisplay.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, the command constants, GraphicsType, unpackSign, setStats and init's clip and LogicDisplayBuild; no drawing.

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
-- packed-command struct, is src/core/logic/DisplayCmd.luau.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building's drawing: the frame buffer and the commands' replay
--     (gl-rendering, src/view's). Its queue, transform and place in
--     displays are here. draw(LongSeq) is drawLongSeq.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Env = require("../../meta/Env")
local EventType = require("../../../game/EventType")
local Events = require("../../../arc/Events")
local Integer = require("../../../java/Integer")
local JavaEnum = require("../../../java/JavaEnum")
local LAccess = require("../../../logic/LAccess")
local LongQueue = require("../../../arc/struct/LongQueue")
local Mat = require("../../../arc/math/Mat")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")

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

function LogicDisplay.setStats(self: LogicDisplay)
	Block.setStats(self)

	self.stats:add(Stat.displaySize, "@x@", { self.displaySize, self.displaySize })
end

function LogicDisplay.init(self: LogicDisplay)
	Block.init(self)

	-- Draw.scl upstream: 1 in a headless run (the header says so).
	self.clipSize = Num.max(self.clipSize, f32(self.scaleFactor * 1 * self.displaySize))
end

function LogicDisplay.unpackSign(value: number): number
	return Integer.band(value, 511) * (if Integer.band(value, 512) ~= 0 then -1 else 1)
end

-- Java's LogicDisplay.LogicDisplayBuild.
local LogicDisplayBuild: any = setmetatable({}, Building)
LogicDisplayBuild.__index = LogicDisplayBuild
LogicDisplay.LogicDisplayBuild = LogicDisplayBuild
LogicDisplay.buildClass = LogicDisplayBuild

function LogicDisplayBuild.construct(self: any, block: any)
	Building.construct(self, block)
	--The root display (bottom left corner of display for tileable displays)
	self.rootDisplay = self
	self.buffer = nil
	self.color = Color.whiteFloatBits
	self.stroke = 1
	self.commands = LongQueue.new(256)
	self.transform = nil
	self.operations = 0
	self.index = -1
	self.processing = false
end

function LogicDisplayBuild.draw(_self: any)
	notPorted("rendering")
end

function LogicDisplayBuild.sense(self: any, sensor: any): number
	if sensor == LAccess.displayWidth or sensor == LAccess.displayHeight then
		return self.block.displaySize
	elseif sensor == LAccess.bufferSize then
		return self.rootDisplay.commands.size
	elseif sensor == LAccess.operations then
		return self.rootDisplay.operations
	end
	return Building.sense(self, sensor)
end

function LogicDisplayBuild.drawable(self: any, exec: any): boolean
	return self:isValid() and (exec.privileged or (self.team == exec.team and not self.block.privileged))
end

function LogicDisplayBuild.drawLongSeq(self: any, graphicsBuffer: any)
	-- On first use: the executor's module needs this one.
	local LExecutor = (require :: any)("../../../logic/LExecutor")
	local added = math.min(graphicsBuffer.size, LExecutor.maxDisplayBuffer - self.commands.size)

	for i = 0, added - 1 do
		self.commands:addLast(graphicsBuffer:get(i))
	end

	self.operations += 1
end

function LogicDisplayBuild.ensureBuffer(_self: any)
	notPorted("rendering")
end

function LogicDisplayBuild.getBufferRegion(_self: any, _region: any)
	notPorted("rendering")
end

function LogicDisplayBuild.processCommands(self: any)
	--don't bother processing commands if displays are off
	if not self.commands:isEmpty() and self.buffer ~= nil then
		notPorted("rendering")
	end
end

function LogicDisplayBuild.version(_self: any): number
	return 1
end

function LogicDisplayBuild.write(self: any, write: any)
	Building.write(self, write)

	if self.transform ~= nil then
		write:bool(true)
		for i = 1, #self.transform.val do
			write:f(self.transform.val[i])
		end
	else
		write:bool(false)
	end
end

function LogicDisplayBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)

	if revision >= 1 then
		local hasTransform = read:bool()
		if hasTransform then
			self.transform = Mat.new()

			for i = 1, #self.transform.val do
				self.transform.val[i] = read:f()
			end
		end
	end
end

function LogicDisplayBuild.add(self: any)
	Building.add(self)

	self.index = LogicDisplay.displays.size
	LogicDisplay.displays:add(self)
end

function LogicDisplayBuild.remove(self: any)
	Building.remove(self)

	if self.index ~= -1 then
		local displays = LogicDisplay.displays
		local last = displays:get(displays.size - 1)
		last.index = self.index
		displays:set(self.index, last)
		displays:removeInt(displays.size - 1)
		self.index = -1
	end

	if self.buffer ~= nil then
		self.buffer:dispose()
		self.buffer = nil
	end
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
