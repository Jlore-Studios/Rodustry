--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/MultiReqImage.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Several ReqImages in one place: the first valid one is shown, or else each in turn, for a second.
local Class = require("../java/Class")
local Element = require("../arc/scene/Element")
local Num = require("../java/Num")
local Seq = require("../arc/struct/Seq")
local Stack = require("../arc/scene/ui/layout/Stack")
local Time = require("../arc/util/Time")

local f32, toInt = Num.f32, Num.toInt

local MultiReqImage: any = setmetatable({}, Stack)
MultiReqImage.__index = MultiReqImage
MultiReqImage.__newindex = Element.__newindex

export type MultiReqImage = any

function MultiReqImage.construct(self: any)
	Stack.construct(self)
	self.displays = Seq.new()
	self.time = 0
end

function MultiReqImage.new(): MultiReqImage
	local self = setmetatable({}, MultiReqImage)
	MultiReqImage.construct(self)
	return self
end

function MultiReqImage.add(self: MultiReqImage, display: any)
	self.displays:add(display)
	Stack.add(self, display)
end

function MultiReqImage.act(self: MultiReqImage, delta: number)
	Stack.act(self, delta)

	self.time = f32(self.time + f32(Time.delta / 60))

	local displays = self.displays
	local valid: any = nil
	for _, req in displays do
		req.visibleField = false
	end
	for _, req in displays do
		if req:valid() then
			valid = req
			break
		end
	end
	if valid ~= nil then
		valid.visibleField = true
	elseif displays.size > 0 then
		displays:get(toInt(self.time) % displays.size).visibleField = true
	end
end

Class.define(MultiReqImage, {
	name = "mindustry.ui.MultiReqImage",
	kind = "class",
	super = "arc.scene.ui.layout.Stack",
	make = "0",
	opaque = true,
})

return table.freeze(MultiReqImage) :: any
