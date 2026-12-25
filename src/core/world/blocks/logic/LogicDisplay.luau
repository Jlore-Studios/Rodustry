--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/LogicDisplay.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: draw(LongSeq) is drawLongSeq, and a clear is a step of the draw list.

-- A screen logic draws on: processors append packed draw commands (the
-- command constants, one per GraphicsType but for the two virtual ones)
-- to its building's queue, and the building replays them into a frame
-- buffer of displaySize pixels square. Every placed display building is
-- listed in displays, which a reset clears, so a command can copy
-- another display's buffer by its index there.
--
-- The translation: the statics are module fields, as statics are, and
-- the static block's reset is wired where upstream's is. DisplayCmd,
-- upstream's generated packed-command struct, is
-- src/core/logic/DisplayCmd.luau. draw(LongSeq) is drawLongSeq. What
-- fills the screen, Core.graphics.clear upstream, is the step "clear" of
-- the draw list (src/view/DrawList), so that it keeps its place among
-- the draws.
local Block = require("../../Block")
local Fonts = require("../../../ui/Fonts")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local ContentType = require("../../../ctype/ContentType")
local Core = require("../../../arc/Core")
local DisplayCmd = require("../../../logic/DisplayCmd")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Env = require("../../meta/Env")
local EventType = require("../../../game/EventType")
local Events = require("../../../arc/Events")
local Fill = require("../../../arc/graphics/g2d/Fill")
local FrameBuffer = require("../../../arc/graphics/gl/FrameBuffer")
local Integer = require("../../../java/Integer")
local JavaEnum = require("../../../java/JavaEnum")
local lazy = require("../../../java/lazy")
local LAccess = require("../../../logic/LAccess")
local Lines = require("../../../arc/graphics/g2d/Lines")
local LongQueue = require("../../../arc/struct/LongQueue")
local Mat = require("../../../arc/math/Mat")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Pal = require("../../../graphics/Pal")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")
local Tmp = require("../../../arc/util/Tmp")
local UnlockableContent = require("../../../ctype/UnlockableContent")
local Vars: any = require("../../../Vars")
local Blending = require("../../../arc/graphics/Blending")

local f32 = Num.f32

-- The executor's module needs this one, so it loads on first use (CLAUDE.md, rule 3).
local LExecutor = lazy(function(): any
	return (require :: any)("../../../logic/LExecutor")
end)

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

Events.onStatic(EventType.ResetEvent, function(_e: any)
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

	self.clipSize = Num.max(self.clipSize, f32(f32(self.scaleFactor * Draw.sclField) * self.displaySize))
end

@native
function LogicDisplay.unpackSign(value: number): number
	return Integer.band(value, 511) * (if Integer.band(value, 512) ~= 0 then -1 else 1)
end
local unpackSign = LogicDisplay.unpackSign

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

function LogicDisplayBuild.draw(self: any)
	Building.draw(self)

	--don't even bother processing anything when displays are off.
	if not Vars.renderer.drawDisplays then
		return
	end

	Draw.draw(Draw.z(), function()
		self:ensureBuffer()
	end)
	self:processCommands()

	Draw.blend(Blending.disabled)
	Draw.draw(Draw.z(), function()
		local buffer = self.buffer
		if buffer ~= nil then
			local scale = f32(self.block.scaleFactor * Draw.sclField)
			Draw.rect(
				Draw.wrap(buffer:getTexture()),
				self.x,
				self.y,
				f32(buffer:getWidth() * scale),
				f32(-buffer:getHeight() * scale)
			)
		end
	end)
	Draw.blend()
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
	local added = math.min(graphicsBuffer.size, LExecutor().maxDisplayBuffer - self.commands.size)

	for i = 0, added - 1 do
		self.commands:addLast(graphicsBuffer:get(i))
	end

	self.operations += 1
end

function LogicDisplayBuild.ensureBuffer(self: any)
	if self.buffer == nil then
		self.buffer = FrameBuffer.new(self.block.displaySize, self.block.displaySize)
		--clear the buffer - some OSs leave garbage in it
		self.buffer:begin(self.block.backgroundColor)
		self.buffer:end_()
	end
end

function LogicDisplayBuild.getBufferRegion(self: any, region: any)
	if self.rootDisplay.buffer ~= nil then
		local texture = self.rootDisplay.buffer:getTexture()
		region:set(texture, 0, texture.height, texture.width, -texture.height)
	end
end

-- The type and id that an image command packs: a kind of content and one of it, or displayDrawType and a display.
local function unpackImage(hi: number, lo: number): (number, number)
	local packed = bit32.bor(bit32.lshift(DisplayCmd.p4(hi, lo), 10), DisplayCmd.p1(hi, lo))
	return bit32.band(packed, 0x1F), bit32.rshift(packed, 5)
end

-- The display that an image command of this one's copies, if it has a buffer.
local function sourceOf(self: any, id: number): any?
	local displays = LogicDisplay.displays
	if id ~= self.index and id < displays.size and id >= 0 and displays:get(id).buffer ~= nil then
		return displays:get(id).rootDisplay
	end
	return nil
end

local function transformOf(self: any): any
	if self.transform == nil then
		self.transform = Mat.new()
	end
	return self.transform
end

-- Java's switch in processCommands, by a command's type.
type Command = (self: any, x: number, y: number, p1: number, p2: number, p3: number, p4: number) -> ()
local commands: { [number]: Command } = {
	[LogicDisplay.commandClear] = function(_self, x, y, p1)
		--discard any pending batched sprites, so they don't get drawn over the cleared screen later
		Draw.discard()
		Core.batch:call({ name = "clear", clear = Color.new(f32(x / 255), f32(y / 255), f32(p1 / 255), 1) })
	end,
	[LogicDisplay.commandLine] = function(_self, x, y, p1, p2)
		Lines.line(x, y, p1, p2)
	end,
	[LogicDisplay.commandRect] = function(_self, x, y, p1, p2)
		Fill.crect(x, y, p1, p2)
	end,
	[LogicDisplay.commandLineRect] = function(_self, x, y, p1, p2)
		Lines.rect(x, y, p1, p2)
	end,
	[LogicDisplay.commandPoly] = function(self, x, y, p1, p2, p3)
		Fill.poly(x, y, math.min(p1, self.block.maxSides), p2, p3)
	end,
	[LogicDisplay.commandLinePoly] = function(self, x, y, p1, p2, p3)
		Lines.poly(x, y, math.min(p1, self.block.maxSides), p2, p3)
	end,
	[LogicDisplay.commandTriangle] = function(_self, x, y, p1, p2, p3, p4)
		Fill.tri(x, y, p1, p2, p3, p4)
	end,
	[LogicDisplay.commandColor] = function(self, x, y, p1, p2)
		self.color = Color.toFloatBitsInt(x, y, p1, p2)
		Draw.color(self.color)
	end,
	[LogicDisplay.commandStroke] = function(self, x)
		self.stroke = x
		Lines.stroke(x)
	end,
	[LogicDisplay.commandPrint] = function(_self, x, y, p1)
		local data = Fonts.logic:getData()
		local glyph = data:getGlyph(bit32.band(p1, 0xffff))
		if glyph ~= nil then
			local region = Tmp.tr1
			region:set(Fonts.logic:getRegion().texture)
			region:set(glyph.u, glyph.v2, glyph.u2, glyph.v)

			Draw.rect(
				region,
				f32(f32(x + region.width / 2) + glyph.xoffset),
				f32(f32(f32(f32(y + region.height / 2) + glyph.yoffset) + data.capHeight) + data.ascent),
				region.width,
				region.height
			)
		end
	end,
	[LogicDisplay.commandTranslate] = function(self, x, y)
		Draw.trans(transformOf(self):translate(x, y))
	end,
	[LogicDisplay.commandScale] = function(self, x, y)
		Draw.trans(transformOf(self):scale(f32(x * LogicDisplay.scaleStep), f32(y * LogicDisplay.scaleStep)))
	end,
	[LogicDisplay.commandRotate] = function(self, _x, _y, p1)
		Draw.trans(transformOf(self):rotate(p1))
	end,
	[LogicDisplay.commandResetTransform] = function(self)
		Draw.trans(transformOf(self):idt())
	end,
}

local function drawImage(self: any, hi: number, lo: number, x: number, y: number, p2: number, p3: number)
	local ctype, id = unpackImage(hi, lo)
	if ctype == LogicDisplay.displayDrawType then
		local source = sourceOf(self, id)
		if source ~= nil then
			source:getBufferRegion(Tmp.tr1)
			Draw.rect(Tmp.tr1, x, y, p2, f32(p2 / Tmp.tr1:ratio()), p3)
		end
	elseif ctype < #ContentType.all then
		local u = Vars.content:getByID(ContentType.all[ctype + 1], id)
		if Obj.instanceOf(u, UnlockableContent) then
			local icon = u.fullIcon
			Draw.rect(icon, x, y, p2, f32(p2 / icon:ratio()), p3)
		end
	end
end

function LogicDisplayBuild.processCommands(self: any)
	--don't bother processing commands if displays are off
	if not self.commands:isEmpty() and self.buffer ~= nil then
		self.processing = true

		--force update of off-screen displays used as a source in commandImage
		for i = 0, self.commands.size - 1 do
			local hi, lo = self.commands:get(i)
			if DisplayCmd.type(hi, lo) ~= LogicDisplay.commandImage then
				continue
			end
			local ctype, id = unpackImage(hi, lo)
			if ctype ~= LogicDisplay.displayDrawType then
				continue
			end

			local source = sourceOf(self, id)
			if source ~= nil and source:isAdded() and not source.processing then
				source.rootDisplay:processCommands()
			end
		end

		Draw.draw(Draw.z(), function()
			local buffer = self.buffer
			if buffer == nil or self.commands:isEmpty() then
				return
			end

			Tmp.m1:set(Draw.proj())
			Tmp.m2:set(Draw.trans())
			Draw.proj(0, 0, buffer:getWidth(), buffer:getHeight())
			if self.transform ~= nil then
				Draw.trans(self.transform)
			end
			buffer:begin()
			Draw.color(self.color)
			Lines.stroke(self.stroke)

			while not self.commands:isEmpty() do
				local hi, lo = self.commands:removeFirst()
				local type = DisplayCmd.type(hi, lo)
				local x, y = unpackSign(DisplayCmd.x(hi, lo)), unpackSign(DisplayCmd.y(hi, lo))
				local p1, p2 = unpackSign(DisplayCmd.p1(hi, lo)), unpackSign(DisplayCmd.p2(hi, lo))
				local p3, p4 = unpackSign(DisplayCmd.p3(hi, lo)), unpackSign(DisplayCmd.p4(hi, lo))

				if type == LogicDisplay.commandImage then
					drawImage(self, hi, lo, x, y, p2, p3)
				else
					local command = commands[type]
					if command ~= nil then
						command(self, x, y, p1, p2, p3, p4)
					end
				end
			end

			buffer:end_()
			Draw.proj(Tmp.m1)
			Draw.trans(Tmp.m2)
			Draw.reset()
		end)

		self.processing = false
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
