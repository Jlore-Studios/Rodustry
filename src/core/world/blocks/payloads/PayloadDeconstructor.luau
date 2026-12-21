--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadDeconstructor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and the progress bar slot; no building.

-- Takes a payload apart for its requirements, at deconstructSpeed, up to
-- maxPayloadSize across: the items it recovers pile up (itemBuffer lets a
-- payload too rich for the remaining space come in anyway) and are dumped
-- dumpRate at a time.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: PayloadDeconstructorBuild, upstream's inner class,
--     comes with the buildings, and with it the deconstructing.
--   - UI: the progress bar is stored by Block's addBar, its contents error,
--     as every bar's do.
local Num = require("../../../java/Num")
local PayloadBlock = require("./PayloadBlock")

local f32 = Num.f32

local PayloadDeconstructor = setmetatable({}, PayloadBlock)
PayloadDeconstructor.__index = PayloadDeconstructor

export type PayloadDeconstructor = any

local function notPorted(what: string): never
	error(`PayloadDeconstructor: not yet ported ({what})`, 3)
end

function PayloadDeconstructor.construct(self: PayloadDeconstructor, name: string)
	PayloadBlock.construct(self, name)
	self.maxPayloadSize = 4
	self.deconstructSpeed = f32(2.5)
	self.dumpRate = 4
	-- Any payload with build requirements equalling or exceeding this value is accepted regardless.
	self.itemBuffer = 0

	self.outputsPayload = false
	self.acceptsPayload = true
	self.update = true
	self.rotate = false
	self.solid = true
	self.size = 5
	self.payloadSpeed = 1
	--make sure to display large units.
	self.clipSize = 120
	self.hasItems = true
	self.hasPower = true
	self.itemCapacity = 100
end

function PayloadDeconstructor.new(name: string): PayloadDeconstructor
	local self = setmetatable({}, PayloadDeconstructor)
	PayloadDeconstructor.construct(self, name)
	return self
end

function PayloadDeconstructor.icons(self: PayloadDeconstructor): { any }
	return { self.region, self.topRegion }
end

function PayloadDeconstructor.setBars(self: PayloadDeconstructor)
	PayloadBlock.setBars(self)

	self:addBar("progress", function(_entity: any): any
		return notPorted("UI")
	end)
end

-- Whether x is a PayloadDeconstructor: its class, or a superclass of its class, is PayloadDeconstructor.
function PayloadDeconstructor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadDeconstructor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadDeconstructor
