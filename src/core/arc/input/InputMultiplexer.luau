--!strict
-- Rodustry: derived from Arc arc-core/src/arc/input/InputMultiplexer.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: one loop over the processors, shared by the events.

-- An InputProcessor that delegates to an ordered list of other InputProcessors. Delegation for an event stops if a
-- processor returns true, which indicates that the event was handled.
-- @author Nathan Sweet
--
-- addProcessor(processor) and addProcessor(index, processor) are one method. removeProcessor(int) is
-- removeProcessorInt. setProcessors takes an array, Java's varargs, or a Seq.
local InputProcessor = require("./InputProcessor")
local KeyCode = require("./KeyCode")
local SnapshotSeq = require("../struct/SnapshotSeq")

type KeyCode = KeyCode.KeyCode

local InputMultiplexer = setmetatable({}, InputProcessor :: any)
InputMultiplexer.__index = InputMultiplexer

export type InputMultiplexer = any

-- InputMultiplexer.new(), or InputMultiplexer.new({ a, b }) with its first processors.
function InputMultiplexer.new(processors: { any }?): InputMultiplexer
	local self: any = setmetatable({ processors = SnapshotSeq.new(4) }, InputMultiplexer)
	if processors ~= nil then
		self.processors:addAll(processors)
	end
	return self
end

function InputMultiplexer.addProcessor(self: InputMultiplexer, a: any, b: any?)
	local index: number?, processor: any = nil, a
	if type(a) == "number" then
		index, processor = a, b
	end
	if processor == nil then
		error("NullPointerException: processor cannot be null", 0)
	end
	if index ~= nil then
		self.processors:insert(index, processor)
	else
		self.processors:add(processor)
	end
end

function InputMultiplexer.removeProcessorInt(self: InputMultiplexer, index: number)
	self.processors:removeInt(index)
end

function InputMultiplexer.removeProcessor(self: InputMultiplexer, processor: any)
	self.processors:remove(processor, true)
end

-- The number of processors in this multiplexer.
function InputMultiplexer.size(self: InputMultiplexer): number
	return self.processors.size
end

function InputMultiplexer.clear(self: InputMultiplexer)
	self.processors:clear()
end

function InputMultiplexer.getProcessors(self: InputMultiplexer): any
	return self.processors
end

function InputMultiplexer.setProcessors(self: InputMultiplexer, processors: any)
	self.processors:clear()
	self.processors:addAll(processors)
end

-- Calls handle on each processor until one returns true. As in Java's finally, the snapshot ends even if one errors.
local function delegate(self: InputMultiplexer, handle: (any) -> boolean): boolean
	local processors = self.processors
	local items = processors:begin()
	local ok, result = pcall(function(): boolean
		for i = 1, processors.size do
			if handle(items[i]) then
				return true
			end
		end
		return false
	end)
	processors:end_()
	if not ok then
		error(result, 0)
	end
	return result
end

function InputMultiplexer.keyDown(self: InputMultiplexer, keycode: KeyCode): boolean
	return delegate(self, function(processor)
		return processor:keyDown(keycode)
	end)
end

function InputMultiplexer.keyUp(self: InputMultiplexer, keycode: KeyCode): boolean
	return delegate(self, function(processor)
		return processor:keyUp(keycode)
	end)
end

function InputMultiplexer.keyTyped(self: InputMultiplexer, character: number): boolean
	return delegate(self, function(processor)
		return processor:keyTyped(character)
	end)
end

function InputMultiplexer.touchDown(
	self: InputMultiplexer,
	screenX: number,
	screenY: number,
	pointer: number,
	button: KeyCode
): boolean
	return delegate(self, function(processor)
		return processor:touchDown(screenX, screenY, pointer, button)
	end)
end

function InputMultiplexer.touchUp(
	self: InputMultiplexer,
	screenX: number,
	screenY: number,
	pointer: number,
	button: KeyCode
): boolean
	return delegate(self, function(processor)
		return processor:touchUp(screenX, screenY, pointer, button)
	end)
end

function InputMultiplexer.touchDragged(
	self: InputMultiplexer,
	screenX: number,
	screenY: number,
	pointer: number
): boolean
	return delegate(self, function(processor)
		return processor:touchDragged(screenX, screenY, pointer)
	end)
end

function InputMultiplexer.mouseMoved(self: InputMultiplexer, screenX: number, screenY: number): boolean
	return delegate(self, function(processor)
		return processor:mouseMoved(screenX, screenY)
	end)
end

function InputMultiplexer.scrolled(self: InputMultiplexer, amountX: number, amountY: number): boolean
	return delegate(self, function(processor)
		return processor:scrolled(amountX, amountY)
	end)
end

return InputMultiplexer
