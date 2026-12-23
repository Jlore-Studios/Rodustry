--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/MessageBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: read(LVar, LVar) is readLVar, and String.class is Block.STRING.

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
local Block = require("../../Block")
local Align = require("../../../arc/util/Align")
local BaseDialog = require("../../../ui/dialogs/BaseDialog")
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Fonts = require("../../../ui/Fonts")
local GlyphLayout = require("../../../arc/graphics/g2d/GlyphLayout")
local Icon: any = require("../../../gen/Icon")
local Input = require("../../../arc/Input")
local Num = require("../../../java/Num")
local Pools = require("../../../arc/util/pooling/Pools")
local Scl = require("../../../arc/scene/ui/layout/Scl")
local Styles: any = require("../../../ui/Styles")
local TextArea = require("../../../arc/scene/ui/TextArea")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Env = require("../../meta/Env")
local Graphics = require("../../../arc/Graphics")
local JavaString = require("../../../java/JavaString")
local LAccess = require("../../../logic/LAccess")
local Obj = require("../../../java/Obj")
local StringBuilder = require("../../../java/StringBuilder")
local Vars = require("../../../Vars")

local f32 = Num.f32

local MessageBlock = setmetatable({}, Block)
MessageBlock.__index = MessageBlock

export type MessageBlock = any

local NEWLINE = 10

-- UI requires the blocks, so it loads on first use.
local function UI(): any
	return (require :: any)("../../../core/UI")
end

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

function MessageBuild.drawSelect(self: any)
	if (Vars :: any).renderer.pixelate then
		return
	end

	local font = Fonts.outline
	local l = Pools.obtain(GlyphLayout, GlyphLayout.new :: any)
	local ints = font:usesIntegerPositions()
	font:getData():setScale(f32(0.25 / Scl.scl(1)))
	font:setUseIntegerPositions(false)

	local empty = self.message:length() == 0
	local text = if empty
		then "[lightgray]" .. Core.bundle:get("empty")
		else UI().formatIcons(UI().shown(self.message:toString()))

	l:setText(font, text, Color.white, 90, Align.left, true)
	local offset = 1
	local top = f32(self.y - Vars.tilesize / 2)

	Draw.color(0, 0, 0, f32(0.2))
	Fill.rect(self.x, f32(f32(top - f32(l.height / 2)) - offset), f32(l.width + offset * 2), f32(l.height + offset * 2))
	Draw.color()
	font:setColor(if empty then Color.lightGray else Color.white)
	font:draw(text, f32(self.x - f32(l.width / 2)), f32(top - offset), 90, Align.left, true)
	font:setUseIntegerPositions(ints)

	font:getData():setScale(1)

	Pools.free(l)
end

function MessageBuild.shouldShowConfigure(self: any, _player: any): boolean
	return self.block:accessible()
end

-- How many new lines a text has.
local function newlines(text: string): number
	local _, count = string.gsub(text, "\n", "")
	return count
end

-- Sets the text a player has written, if it isn't what is there. Where a host filters texts (UI.printed), what the player
-- was shown may be less than that, and leaving it as it was changes nothing.
local function writeText(self: any, text: string, shown: string)
	if text ~= self.message:toString() and (UI().printed == nil or text ~= shown) then
		self:configure(text)
	end
end

-- Where a phone's own keyboard types the text.
local function askText(self: any)
	local text = UI().shown(self.message:toString())
	local input = Input.TextInput.new()
	input.text = text
	input.multiline = true
	input.maxLength = self.block.maxTextLength
	function input.accepted(str: string)
		writeText(self, str, text)
	end
	Core.input:getTextInput(input)
end

local function editDialog(self: any)
	local block = self.block
	local text = UI().shown(self.message:toString())
	local dialog: any = BaseDialog.new("@editmessage")
	dialog:setFillParent(false)
	local a: any = dialog.cont:add(TextArea.new((string.gsub(text, "\r", "\n")))):size(380, 160):get()
	a:setFilter(function(textField: any, c: number): boolean
		if c == NEWLINE then
			return newlines(textField:getText()) < block.maxNewlines
		end
		return true
	end)
	a:setMaxLength(block.maxTextLength)
	dialog.cont:row()
	dialog.cont
		:label(function(): string
			return `{JavaString.length(a:getText())} / {block.maxTextLength}`
		end)
		:color(Color.lightGray)
	dialog.buttons
		:button("@ok", function()
			writeText(self, a:getText(), text)
			dialog:hide()
		end)
		:size(130, 60)
	dialog:update(function()
		if self.tile.build ~= self then
			dialog:hide()
		end
	end)
	dialog:closeOnBack()
	dialog:show()
end

function MessageBuild.buildConfiguration(self: any, table_: any)
	table_
		:button(Icon.pencil, Styles.cleari, function()
			if Vars.mobile then
				askText(self)
			else
				editDialog(self)
			end
			self:deselect()
		end)
		:size(40)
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

function MessageBuild.updateTableAlign(self: any, table_: any)
	local pos = Core.input:mouseScreen(self.x, f32(f32(self.y + f32(self.block.size * Vars.tilesize / 2)) + 1))
	table_:setPosition(f32(pos.x - Core.scene.marginLeft), f32(pos.y - Core.scene.marginBottom), Align.bottom)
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
