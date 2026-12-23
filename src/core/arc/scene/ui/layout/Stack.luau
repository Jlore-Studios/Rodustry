--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/layout/Stack.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the two constructors are one.
--
-- Copyright (c) 2011, Nathan Sweet <nathan.sweet@gmail.com>
-- All rights reserved.
--
-- Redistribution and use in source and binary forms, with or without
-- modification, are permitted provided that the following conditions are met:
--     * Redistributions of source code must retain the above copyright
--       notice, this list of conditions and the following disclaimer.
--     * Redistributions in binary form must reproduce the above copyright
--       notice, this list of conditions and the following disclaimer in the
--       documentation and/or other materials provided with the distribution.
--     * Neither the name of the <organization> nor the
--       names of its contributors may be used to endorse or promote products
--       derived from this software without specific prior written permission.
--
-- THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
-- ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
-- WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
-- DISCLAIMED. IN NO EVENT SHALL <COPYRIGHT HOLDER> BE LIABLE FOR ANY
-- DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
-- (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
-- LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
-- ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
-- (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
-- SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

-- A stack is a container that sizes its children to its size and positions them at 0,0 on top of each other.
--
-- The preferred and min size of the stack is the largest preferred and min size of any children. The max size of the stack
-- is the smallest max size of any children.
-- @author Nathan Sweet
local Class = require("../../../../java/Class")
local Element = require("../../Element")
local Num = require("../../../../java/Num")
local Touchable = require("../../event/Touchable")
local WidgetGroup = require("./WidgetGroup")

local max = Num.max

local Stack: any = setmetatable({}, WidgetGroup)
Stack.__index = Stack
Stack.__newindex = Element.__newindex

export type Stack = any

function Stack.construct(self: any, actors: { any }?)
	WidgetGroup.construct(self)
	self.prefWidth = 0
	self.prefHeight = 0
	self.minWidth = 0
	self.minHeight = 0
	self.sizeInvalid = true
	self:setTransform(false)
	self:setWidth(150)
	self:setHeight(150)
	self.touchableField = Touchable.childrenOnly
	if actors ~= nil then
		for _, actor in actors do
			self:addChild(actor)
		end
	end
end

-- new(), and new(actors).
function Stack.new(actors: { any }?): Stack
	local self = setmetatable({}, Stack)
	Stack.construct(self, actors)
	return self
end

function Stack.invalidate(self: Stack)
	WidgetGroup.invalidate(self)
	self.sizeInvalid = true
end

local function computeSize(self: Stack)
	self.sizeInvalid = false
	self.prefWidth = 0
	self.prefHeight = 0
	self.minWidth = 0
	self.minHeight = 0
	local children = self:getChildren()
	local i, n = 0, children.size
	while i < n do
		local child = children:get(i)
		self.prefWidth = max(self.prefWidth, child:getPrefWidth())
		self.prefHeight = max(self.prefHeight, child:getPrefHeight())
		self.minWidth = max(self.minWidth, child:getMinWidth())
		self.minHeight = max(self.minHeight, child:getMinHeight())
		i += 1
	end
end

function Stack.add(self: Stack, actor: any)
	self:addChild(actor)
end

function Stack.layout(self: Stack)
	if self.sizeInvalid then
		computeSize(self)
	end
	local width, height = self:getWidth(), self:getHeight()
	local children = self:getChildren()
	local i, n = 0, children.size
	while i < n do
		local child = children:get(i)
		child:setBounds(0, 0, width, height)
		child:validate()
		i += 1
	end
end

function Stack.getPrefWidth(self: Stack): number
	if self.sizeInvalid then
		computeSize(self)
	end
	return self.prefWidth
end

function Stack.getPrefHeight(self: Stack): number
	if self.sizeInvalid then
		computeSize(self)
	end
	return self.prefHeight
end

function Stack.getMinWidth(self: Stack): number
	if self.sizeInvalid then
		computeSize(self)
	end
	return self.minWidth
end

function Stack.getMinHeight(self: Stack): number
	if self.sizeInvalid then
		computeSize(self)
	end
	return self.minHeight
end

Class.define(Stack, {
	name = "arc.scene.ui.layout.Stack",
	kind = "class",
	super = "arc.scene.ui.layout.WidgetGroup",
	make = "0",
	opaque = true,
})

return table.freeze(Stack) :: any
