--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadVoid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering.

-- Incinerates whatever payload slides into it, with its effect and sound.
--
-- Not yet ported, each path erroring so (port/status.json):
--   - Rendering: draw. The sound is nil, as every block's is.
local Draw = require("../../../arc/graphics/g2d/Draw")
local Fx = require("../../../content/Fx")
local Layer = require("../../../graphics/Layer")
local Num = require("../../../java/Num")
local PayloadBlock = require("./PayloadBlock")

local f32 = Num.f32

local PayloadVoid = setmetatable({}, PayloadBlock)
PayloadVoid.__index = PayloadVoid

export type PayloadVoid = any

function PayloadVoid.construct(self: PayloadVoid, name: string)
	PayloadBlock.construct(self, name)
	self.incinerateEffect = Fx.blastExplosion
	self.incinerateSound = nil -- Sounds.unitExplode1 (sounds aren't ported)

	self.outputsPayload = false
	self.acceptsPayload = true
	self.update = true
	self.rotate = false
	self.size = 3
	self.payloadSpeed = f32(1.2)
	--make sure to display large units.
	self.clipSize = 120
end

function PayloadVoid.new(name: string): PayloadVoid
	local self = setmetatable({}, PayloadVoid)
	PayloadVoid.construct(self, name)
	return self
end

function PayloadVoid.icons(self: PayloadVoid): { any }
	return { self.region, self.topRegion }
end

local PayloadBlockBuild = PayloadBlock.PayloadBlockBuild
local PayloadVoidBuild = setmetatable({}, PayloadBlockBuild)
PayloadVoidBuild.__index = PayloadVoidBuild
PayloadVoid.PayloadVoidBuild = PayloadVoidBuild
PayloadVoid.buildClass = PayloadVoidBuild

export type PayloadVoidBuild = any

function PayloadVoidBuild.draw(self: PayloadVoidBuild)
	local block = self.block
	Draw.rect(block.region, self.x, self.y)

	--draw input
	for i = 0, 3 do
		if self:blends(i) then
			Draw.rect(block.inRegion, self.x, self.y, i * 90 - 180)
		end
	end

	Draw.rect(block.topRegion, self.x, self.y)

	Draw.z(Layer.blockOver)
	self:drawPayload()
end

function PayloadVoidBuild.acceptUnitPayload(_self: PayloadVoidBuild, _unit: any): boolean
	return true
end

function PayloadVoidBuild.updateTile(self: PayloadVoidBuild)
	PayloadBlockBuild.updateTile(self)
	if self:moveInPayload(false) and self.efficiency > 0 then
		self.payload = nil
		self.block.incinerateEffect:at(self)
		-- incinerateSound.at(this): sounds aren't ported.
	end
end

-- Whether x is a PayloadVoid: its class, or a superclass of its class, is PayloadVoid.
function PayloadVoid.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadVoid then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadVoid
