--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/MessageBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, the text config, accessible, canBreak and MessageBuild; no drawing or edit dialog.

-- A sign: its building holds a short text players can edit and logic can
-- print to. The config trims the text and keeps only the first
-- maxNewlines + 1 of its newlines (the counter passes the limit before
-- it is compared), and an over-long text is refused whole. A privileged
-- message can only be edited where the rules allow world processors.
--
-- The translation: String.class, the config key, is Block.STRING
-- (Block's header), and the building's message is a StringBuilder, whose
-- lengths and indices are UTF-16 chars, as Java's are. print(StringBuilder)
-- takes the executor's.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The text that MessageBuild's drawSelect shows (fonts), its edit dialog and the
--     table's place (UI).
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Env = require("../../meta/Env")
local Graphics = require("../../../arc/Graphics")
local JavaString = require("../../../java/JavaString")
local LAccess = require("../../../logic/LAccess")
local Obj = require("../../../java/Obj")
local StringBuilder = require("../../../java/StringBuilder")
local Vars = require("../../../Vars")

local MessageBlock = setmetatable({}, Block)
MessageBlock.__index = MessageBlock

export type MessageBlock = any

local function notPorted(what: string): never
	error(`MessageBlock: not yet ported ({what})`, 3)
end

local NEWLINE = 10

-- Java's String.trim: every leading and trailing character at or below a space goes.
local function trim(text: string): string
	local first, last = 1, #text
	while first <= last and string.byte(text, first) <= 32 do
		first += 1
	end
	while last >= first and string.byte(text, last) <= 32 do
		last -= 1
	end
	return string.sub(text, first, last)
end

function MessageBlock.construct(self: MessageBlock, name: string)
	Block.construct(self, name)
	--writeUTF maximum UTF-8 length per char is 3, so 3*400 = 1200 bytes, the max string byte size
	self.maxTextLength = 400
	self.maxNewlines = 24

	self.configurable = true
	self.solid = true
	self.destructible = true
	self.group = BlockGroup.logic
	self.drawDisabled = false
	self.envEnabled = Env.any

	self:config(Block.STRING, function(tile: any, text: string)
		if JavaString.length(text) > self.maxTextLength or not self:accessible() then
			return --no.
		end

		tile.message:setLength(0)

		text = trim(text)
		local count = 0
		local chars, length = JavaString.toChars(text)
		for i = 0, length - 1 do
			local c = buffer.readu16(chars, 2 * i)
			if c == NEWLINE then
				local keep = count <= self.maxNewlines
				count += 1
				if keep then
					tile.message:appendChar(NEWLINE)
				end
			else
				tile.message:appendChar(c)
			end
		end
	end)
end

function MessageBlock.new(name: string): MessageBlock
	local self = setmetatable({}, MessageBlock)
	MessageBlock.construct(self, name)
	return self
end

function MessageBlock.accessible(self: MessageBlock): boolean
	return not self.privileged or Vars.state.rules.editor or Vars.state.rules.allowEditWorldProcessors
end

function MessageBlock.canBreak(self: MessageBlock, _tile: any): boolean
	return self:accessible()
end

-- Java's MessageBlock.MessageBuild.
local MessageBuild: any = setmetatable({}, Building)
MessageBuild.__index = MessageBuild
MessageBlock.MessageBuild = MessageBuild
MessageBlock.buildClass = MessageBuild

function MessageBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.message = StringBuilder.new()
end

function MessageBuild.drawSelect(_self: any)
	if (Vars :: any).renderer.pixelate then
		return
	end

	notPorted("fonts")
end

function MessageBuild.shouldShowConfigure(self: any, _player: any): boolean
	return self.block:accessible()
end

function MessageBuild.buildConfiguration(_self: any, _table: any)
	notPorted("UI")
end

function MessageBuild.onConfigureBuildTapped(self: any, other: any): boolean
	if self == other or not self.block:accessible() then
		self:deselect()
		return false
	end

	return true
end

function MessageBuild.getCursor(self: any): any
	return if not self.block:accessible() then Graphics.Cursor.SystemCursor.arrow else Building.getCursor(self)
end

function MessageBuild.readable(self: any, _exec: any): boolean
	return self:isValid()
end

function MessageBuild.readLVar(self: any, position: any, output: any)
	local address = position:numi()
	output:setnum(if address < 0 or address >= self.message:length() then 0 / 0 else self.message:charAt(address))
end

function MessageBuild.printable(self: any, exec: any): boolean
	return self:isValid() and (exec.privileged or (self.team == exec.team and not self.block.privileged))
end

function MessageBuild.print(self: any, text: any)
	self.message:setLength(0)
	self.message:append(text:toString(), 0, math.min(text:length(), self.block.maxTextLength))
end

function MessageBuild.sense(self: any, sensor: any): number
	if sensor == LAccess.bufferSize then
		return self.message:length()
	end
	return Building.sense(self, sensor)
end

function MessageBuild.damage(self: any, amount: number)
	if self.block.privileged then
		return
	end
	Building.damage(self, amount)
end

function MessageBuild.canPickup(_self: any): boolean
	return false
end

function MessageBuild.collide(self: any, _other: any): boolean
	return not self.block.privileged
end

function MessageBuild.handleString(self: any, value: any)
	self.message:setLength(0)
	self.message:append(Obj.toString(value))
end

function MessageBuild.updateTableAlign(_self: any, _table: any)
	notPorted("UI")
end

function MessageBuild.config(self: any): string
	return self.message:toString()
end

function MessageBuild.write(self: any, write: any)
	Building.write(self, write)
	write:str(self.message:toString())
end

function MessageBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.message = StringBuilder.new():append(read:str())
end

-- Whether x is a MessageBlock: its class, or a superclass of its class, is MessageBlock.
function MessageBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MessageBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MessageBlock
