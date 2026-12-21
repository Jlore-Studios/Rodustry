--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/MessageBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, the text config, accessible and canBreak; no building or drawing.

-- A sign: its building holds a short text players can edit and logic can
-- print to. The config trims the text and keeps only the first
-- maxNewlines + 1 of its newlines (the counter passes the limit before
-- it is compared), and an over-long text is refused whole. A privileged
-- message can only be edited where the rules allow world processors.
--
-- The translation: String.class, the config key, is Block.STRING
-- (Block's header). The building's StringBuilder is a plain string here
-- until the buildings land, so the handler builds the kept text and
-- assigns it to the holder's message, live on anything holding that
-- field; lengths are the string's Luau lengths. Java's trim takes the
-- characters up to a space off both ends.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: MessageBuild, upstream's inner class, comes with the
--     buildings, and with it the edit dialog, the printed and handled
--     strings and its saved text.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local Vars = require("../../../Vars")

local MessageBlock = setmetatable({}, Block)
MessageBlock.__index = MessageBlock

export type MessageBlock = any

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
		if #text > self.maxTextLength or not self:accessible() then
			return --no.
		end

		local kept = trim(text)
		local out: { string } = {}
		local count = 0
		for i = 1, #kept do
			local c = string.sub(kept, i, i)
			if c == "\n" then
				local keep = count <= self.maxNewlines
				count += 1
				if keep then
					table.insert(out, "\n")
				end
			else
				table.insert(out, c)
			end
		end
		tile.message = table.concat(out)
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
