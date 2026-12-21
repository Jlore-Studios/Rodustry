--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadConveyor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, setStats and init's clip; no building or drawing.

-- A 3x3 belt that carries one payload a step at a time (moveTime ticks a
-- step, eased by interp), up to payloadLimit across, shoving the units that
-- stand on it (pushUnits, against moveForce).
--
-- Its moveTime, moveForce, payloadLimit, pushUnits, interp, topRegion and
-- edgeRegion hide Block's fields of the same names in Java; here the one
-- table simply takes these values, as it does for every hiding block.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: PayloadConveyorBuild, upstream's inner class, comes
--     with the buildings, and with it the stepping.
--   - Rendering: icons (the atlas) and drawPlace. The regions stay nil,
--     as every block's do.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local Interp = require("../../../arc/math/Interp")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local TargetPriority = require("../../../entities/TargetPriority")
local Vars = require("../../../Vars")

local f32 = Num.f32

local PayloadConveyor = setmetatable({}, Block)
PayloadConveyor.__index = PayloadConveyor

export type PayloadConveyor = any

local function notPorted(what: string): never
	error(`PayloadConveyor: not yet ported ({what})`, 3)
end

function PayloadConveyor.construct(self: PayloadConveyor, name: string)
	Block.construct(self, name)
	self.moveTime = 45
	self.moveForce = 201
	self.topRegion = nil
	self.edgeRegion = nil
	self.interp = Interp.pow5
	self.payloadLimit = 3
	self.pushUnits = true

	self.group = BlockGroup.payloads
	self.size = 3
	self.rotate = true
	self.update = true
	self.outputsPayload = true
	self.acceptsUnitPayloads = true
	self.priority = TargetPriority.transport
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space, Env.underwater))
	self.sync = true
	self.underBullets = true
end

function PayloadConveyor.new(name: string): PayloadConveyor
	local self = setmetatable({}, PayloadConveyor)
	PayloadConveyor.construct(self, name)
	return self
end

function PayloadConveyor.icons(_self: PayloadConveyor): { any }
	return notPorted("rendering")
end

function PayloadConveyor.drawPlace(_self: PayloadConveyor, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function PayloadConveyor.setStats(self: PayloadConveyor)
	Block.setStats(self)

	self.stats:add(Stat.payloadCapacity, StatValues.squared(self.payloadLimit, StatUnit.blocksSquared))
end

function PayloadConveyor.init(self: PayloadConveyor)
	Block.init(self)

	--increase clip size for oversize loads
	self.clipSize = Num.max(self.clipSize, f32(self.size * Vars.tilesize * f32(2.1)))
end

-- Whether x is a PayloadConveyor: its class, or a superclass of its class, is PayloadConveyor.
function PayloadConveyor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadConveyor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadConveyor
