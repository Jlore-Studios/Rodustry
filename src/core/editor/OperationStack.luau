--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/OperationStack.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: faithful.
local Seq = require("../arc/struct/Seq")

local OperationStack = {}
OperationStack.__index = OperationStack

local maxSize = 30

export type OperationStack = typeof(setmetatable({} :: { stack: any, index: number }, OperationStack))

function OperationStack.new(): OperationStack
	return setmetatable({ stack = Seq.new() :: any, index = 0 }, OperationStack)
end

function OperationStack.clear(self: OperationStack)
	self.stack:clear()
	self.index = 0
end

function OperationStack.add(self: OperationStack, action: any)
	self.stack:truncate(self.stack.size + self.index)
	self.index = 0
	self.stack:add(action)

	if self.stack.size > maxSize then
		self.stack:removeInt(0)
	end
end

function OperationStack.canUndo(self: OperationStack): boolean
	return not (self.stack.size - 1 + self.index < 0)
end

function OperationStack.canRedo(self: OperationStack): boolean
	return not (self.index > -1 or self.stack.size + self.index < 0)
end

function OperationStack.undo(self: OperationStack)
	if not self:canUndo() then
		return
	end

	self.stack:get(self.stack.size - 1 + self.index):undo()
	self.index -= 1
end

function OperationStack.redo(self: OperationStack)
	if not self:canRedo() then
		return
	end

	self.index += 1
	self.stack:get(self.stack.size - 1 + self.index):redo()
end

return OperationStack
