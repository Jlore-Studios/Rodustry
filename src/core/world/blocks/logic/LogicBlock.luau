--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/LogicBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, configs, accessibility, link names, the code compression and setStats; no building or executor.

-- A logic processor: its building holds program text and named links to
-- nearby buildings and runs instructionsPerTick of them a tick within
-- range. A privileged processor (a world processor) runs anywhere, at
-- up to maxInstructionsPerTick, and can only be edited in the editor,
-- over a playtesting map or where the rules allow. The program and its
-- links travel as one deflated config: a version byte, the code's
-- bytes, then each link's name and position (compress, pointConfig).
--
-- The translation: byte[].class, String.class, Character.class and
-- Integer.class, the config keys, are Block.BYTE_ARRAY, Block.STRING,
-- Block.CHARACTER and Block.INTEGER (Block's header). A byte array is a
-- buffer, as the stream modules hold one, code is its UTF-8 bytes
-- (Vars' charset upstream), a character config is its code unit held
-- as a number, and compress of a string and of bytes are one function
-- told apart by the argument, as Vec2's class overloads are. Links are
-- LogicBlock.LogicLink, upstream's nested class, and Tmp.p1, the
-- transformed point, is a Point2 this module keeps. GameState has no
-- playtestingMap yet, so accessible reads it as the field it will be.
-- What Zlib deflates differs byte for byte from Java's Deflater, as
-- Strings' deflate does: valid zlib that inflates back.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LogicBuild, upstream's inner class, comes with the
--     buildings, and with it the executor and assembler (M11), the
--     link upkeep, readCompressed (the byte config calls it on the
--     holder, live on anything providing it) and its saved form. The
--     link config (Integer) reads the world, so it errors past its
--     accessibility check until the buildings land.
--   - Rendering: drawPlace past its privileged return.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local ByteArrayInputStream = require("../../../java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../java/ByteArrayOutputStream")
local DataInputStream = require("../../../java/DataInputStream")
local DataOutputStream = require("../../../java/DataOutputStream")
local DeflaterOutputStream = require("../../../java/DeflaterOutputStream")
local Env = require("../../meta/Env")
local InflaterInputStream = require("../../../java/InflaterInputStream")
local Num = require("../../../java/Num")
local Point2 = require("../../../arc/math/geom/Point2")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Strings = require("../../../arc/util/Strings")
local Vars = require("../../../Vars")

local f32 = Num.f32

local LogicBlock = setmetatable({}, Block)
LogicBlock.__index = LogicBlock

export type LogicBlock = any

local maxByteLen = 1024 * 100
local maxCompressedLen = 16000
local maxLinks = 6000
LogicBlock.maxNameLength = 32

local LogicLink = {}
LogicLink.__index = LogicLink
LogicBlock.LogicLink = LogicLink

export type LogicLink = any

function LogicLink.new(x: number, y: number, name: string, valid: boolean): LogicLink
	local self = setmetatable({}, LogicLink)
	self.x = x
	self.y = y
	self.name = name
	self.valid = valid
	self.lastBuild = nil
	self.logicVar = nil
	return self
end

function LogicLink.trySet(self: LogicLink, exec: any, value: any)
	if self.logicVar ~= nil then
		self.logicVar:setlink(value)
	else
		self.logicVar = exec:optionalVar(self.name)
		if self.logicVar ~= nil then
			self.logicVar:setlink(value)
		end
	end
end

function LogicLink.copy(self: LogicLink): LogicLink
	return LogicLink.new(self.x, self.y, self.name, self.valid)
end

local function notPorted(what: string): never
	error(`LogicBlock: not yet ported ({what})`, 3)
end

local tmpPoint = Point2.new(0, 0)

function LogicBlock.construct(self: LogicBlock, name: string)
	Block.construct(self, name)
	self.maxInstructionScale = 5
	self.instructionsPerTick = 1
	--privileged only
	self.maxInstructionsPerTick = 40
	self.range = 8 * 10

	self.update = true
	self.solid = true
	self.configurable = true
	self.group = BlockGroup.logic
	self.schematicPriority = 5
	self.ignoreResizeConfig = true
	self.drawCached = true
	self.drawDynamic = false

	--universal, no real requirements
	self.envEnabled = Env.any

	self:config(Block.BYTE_ARRAY, function(build: any, data: buffer)
		if not self:accessible() then
			return
		end

		build:readCompressed(data, true)
	end)

	self:config(Block.STRING, function(build: any, data: string?)
		if not self:accessible() or not self.privileged then
			return
		end

		if data ~= nil and #data < LogicBlock.maxNameLength then
			build.tag = data
		end
	end)

	self:config(Block.CHARACTER, function(build: any, data: number)
		if not self:accessible() or not self.privileged then
			return
		end

		build.iconTag = data
	end)

	self:config(Block.INTEGER, function(_entity: any, _pos: number)
		if not self:accessible() then
			return
		end

		notPorted("buildings")
	end)
end

function LogicBlock.new(name: string): LogicBlock
	local self = setmetatable({}, LogicBlock)
	LogicBlock.construct(self, name)
	return self
end

function LogicBlock.checkForceDark(self: LogicBlock, _tile: any): boolean
	return not self:accessible()
end

function LogicBlock.accessible(self: LogicBlock): boolean
	return not self.privileged
		or Vars.state.rules.editor
		or (Vars.state :: any).playtestingMap ~= nil
		or Vars.state.rules.allowEditWorldProcessors
end

function LogicBlock.canBreak(self: LogicBlock, _tile: any): boolean
	return self:accessible()
end

function LogicBlock.getLinkName(block: any): string
	local name: string = block.name
	if string.find(name, "-", 1, true) ~= nil then
		-- Java's split drops trailing empty pieces.
		local split: { string } = {}
		local at = 1
		while true do
			local found = string.find(name, "-", at, true)
			if found == nil then
				table.insert(split, string.sub(name, at))
				break
			end
			table.insert(split, string.sub(name, at, found - 1))
			at = found + 1
		end
		while #split > 0 and split[#split] == "" do
			table.remove(split)
		end
		--filter out 'large' at the end of block names
		if #split >= 2 and (split[#split] == "large" or Strings.canParseFloat(split[#split])) then
			name = split[#split - 1]
		else
			name = split[#split]
		end
	end
	return name
end

-- compress(String code, links) and compress(byte[] bytes, links): one function, told apart by the argument.
function LogicBlock.compress(codeOrBytes: string | buffer, links: any): buffer
	local bytes: buffer = if type(codeOrBytes) == "string"
		then buffer.fromstring(codeOrBytes)
		else codeOrBytes :: buffer
	local baos = ByteArrayOutputStream.new()
	local stream = DataOutputStream.new(DeflaterOutputStream.new(baos))

	--current version of config format
	stream:write(1)

	--write string data
	stream:writeInt(buffer.len(bytes))
	stream:write(bytes)

	stream:writeInt(links.size)
	for _, link in links do
		stream:writeUTF(link.name)
		stream:writeShort(link.x)
		stream:writeShort(link.y)
	end

	stream:close()

	return baos:toByteArray()
end

function LogicBlock.setStats(self: LogicBlock)
	Block.setStats(self)

	if not self.privileged then
		self.stats:add(Stat.linkRange, f32(self.range / 8), StatUnit.blocks)
		self.stats:add(Stat.instructions, self.instructionsPerTick * 60, StatUnit.perSecond)
	end
end

function LogicBlock.drawPlace(self: LogicBlock, _x: number, _y: number, _rotation: number, _valid: boolean)
	if self.privileged then
		return
	end

	notPorted("rendering")
end

function LogicBlock.pointConfig(_self: LogicBlock, config: any, transformer: (any) -> ()): any
	if type(config) == "buffer" and buffer.len(config) <= maxCompressedLen then
		local ok, result = pcall(function(): buffer
			local stream = DataInputStream.new(InflaterInputStream.new(ByteArrayInputStream.new(config)))
			--discard version for now
			stream:read()

			local bytelen = stream:readInt()

			if bytelen > maxByteLen then
				error(`Logic data too long or malformed! Length: {bytelen}`, 0)
			end

			local bytes = buffer.create(bytelen)
			stream:readFully(bytes)

			local total = math.min(stream:readInt(), maxLinks)

			local links = Seq.new()

			for _ = 1, total do
				local linkName = DataInputStream.readUTF(stream)
				local x, y = stream:readShort(), stream:readShort()

				tmpPoint:set(x, y)
				transformer(tmpPoint)
				links:add(LogicLink.new(tmpPoint.x, tmpPoint.y, linkName, true))
			end

			return LogicBlock.compress(bytes, links)
		end)
		if ok then
			return result
		elseif string.find(tostring(result), "Logic data too long", 1, true) ~= nil then
			error(result, 0)
		end
		--error should not be logged
	end
	return config
end

-- Whether x is a LogicBlock: its class, or a superclass of its class, is LogicBlock.
function LogicBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LogicBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LogicBlock
