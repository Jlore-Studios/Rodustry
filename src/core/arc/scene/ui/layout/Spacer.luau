--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/layout/Spacer.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- An element whose size is what two functions say, scaled.
local Class = require("../../../../java/Class")
local Element = require("../../Element")
local Scl = require("./Scl")

local Spacer: any = setmetatable({}, Element)
Spacer.__index = Spacer
Spacer.__newindex = Element.__newindex

export type Spacer = any

function Spacer.construct(self: any, widthFunc: () -> number, heightFunc: () -> number)
	Element.construct(self)
	self.widthFunc = widthFunc
	self.heightFunc = heightFunc

	self.width = Scl.scl(widthFunc())
	self.height = Scl.scl(heightFunc())
end

function Spacer.new(widthFunc: () -> number, heightFunc: () -> number): Spacer
	local self = setmetatable({}, Spacer)
	Spacer.construct(self, widthFunc, heightFunc)
	return self
end

function Spacer.act(self: Spacer, delta: number)
	Element.act(self, delta)

	local w, h = Scl.scl(self.widthFunc()), Scl.scl(self.heightFunc())
	if w ~= self.width or h ~= self.height then
		self.width = w
		self.height = h
		self:invalidateHierarchy()
	end
end

function Spacer.getPrefHeight(self: Spacer): number
	return Scl.scl(self.heightFunc())
end

function Spacer.getPrefWidth(self: Spacer): number
	return Scl.scl(self.widthFunc())
end

Class.define(Spacer, {
	name = "arc.scene.ui.layout.Spacer",
	kind = "class",
	super = "arc.scene.Element",
	opaque = true,
})

return table.freeze(Spacer) :: any
