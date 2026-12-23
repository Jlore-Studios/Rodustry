--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/PowerDiode.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, bar, the bar slots and PowerDiodeBuild; no rendering or bar contents.

-- A one-way bridge between two graphs: insulated itself, it moves stored power from the
-- graph behind it to the emptier graph in front, half the gap at a time.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Rendering: drawPlanRegion and the building's draw. UI: setBars' back and front bars are stored under their
--     names, their contents error, though the fraction they show is bar's, which is live.
--     The arrow region stays nil, as every block's does.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Env = require("../../meta/Env")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")

local f32 = Num.f32

local PowerDiode = setmetatable({}, Block)
PowerDiode.__index = PowerDiode

export type PowerDiode = any

local function notPorted(what: string): never
	error(`PowerDiode: not yet ported ({what})`, 3)
end

function PowerDiode.construct(self: PowerDiode, name: string)
	Block.construct(self, name)
	self.arrow = nil

	self.rotate = true
	self.update = true
	self.solid = true
	self.insulated = true
	self.group = BlockGroup.power
	self.noUpdateDisabled = true
	self.schematicPriority = 10
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
end

function PowerDiode.new(name: string): PowerDiode
	local self = setmetatable({}, PowerDiode)
	PowerDiode.construct(self, name)
	return self
end

function PowerDiode.setBars(self: PowerDiode)
	Block.setBars(self)

	self:addBar("back", function(_entity: any): any
		return notPorted("UI")
	end)
	self:addBar("front", function(_entity: any): any
		return notPorted("UI")
	end)
end

function PowerDiode.drawPlanRegion(_self: PowerDiode, _plan: any, _list: any)
	notPorted("rendering")
end

-- battery % of the graph on either side, defaults to zero
function PowerDiode.bar(_self: PowerDiode, tile: any): number
	return if tile ~= nil and tile.block.hasPower
		then f32(tile.power.graph:getLastPowerStored() / tile.power.graph:getTotalBatteryCapacity())
		else 0
end

-- Upstream's inner class PowerDiodeBuild.
local PowerDiodeBuild: any = setmetatable({}, Building)
PowerDiodeBuild.__index = PowerDiodeBuild
PowerDiode.PowerDiodeBuild = PowerDiodeBuild

function PowerDiodeBuild.new(): any
	return setmetatable(Building.new() :: any, PowerDiodeBuild)
end

function PowerDiodeBuild.draw(_self: any)
	notPorted("rendering")
end

function PowerDiodeBuild.updateTile(self: any)
	Building.updateTile(self)

	if self.tile == nil then
		return
	end
	local front, back = self:front(), self:back()
	if
		front == nil
		or back == nil
		or not back.block.hasPower
		or not front.block.hasPower
		or back.team ~= self.team
		or front.team ~= self.team
	then
		return
	end

	local backGraph = back.power.graph
	local frontGraph = front.power.graph
	if backGraph == frontGraph then
		return
	end

	local backStored = backGraph:getBatteryStored()
	local backCapacity = backGraph:getTotalBatteryCapacity()
	local frontStored = frontGraph:getBatteryStored()
	local frontCapacity = frontGraph:getTotalBatteryCapacity()

	if f32(backStored / backCapacity) <= f32(frontStored / frontCapacity) then
		return
	end

	local targetPercentage = f32(f32(frontStored + backStored) / f32(frontCapacity + backCapacity))

	-- send half of the difference
	local amount = f32(f32(f32(targetPercentage * frontCapacity) - frontStored) / 2)

	-- prevent sending more than the front can handle
	amount = Mathf.clamp(amount, 0, f32(frontCapacity - frontStored))

	backGraph:transferPower(-amount)
	frontGraph:transferPower(amount)
end

-- Whether x is a PowerDiode: its class, or a superclass of its class, is PowerDiode.
function PowerDiode.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PowerDiode then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PowerDiode
