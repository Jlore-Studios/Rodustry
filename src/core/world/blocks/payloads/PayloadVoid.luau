--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadVoid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; no building.

-- Incinerates whatever payload slides into it, with its effect and sound.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: PayloadVoidBuild, upstream's inner class, comes with
--     the buildings, and with it the incinerating. The sound is nil, as
--     every block's is.
local Fx = require("../../../content/Fx")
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
