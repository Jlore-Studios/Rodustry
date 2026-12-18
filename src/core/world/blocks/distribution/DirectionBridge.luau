--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/DirectionBridge.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init and positionsValid; no building, linking or drawing.

-- A bridge that only faces one way: what it holds crosses up to range tiles to the
-- same bridge straight ahead of it.
--
-- The translation: drawPlace(x, y, rotation, valid, line) is the 4-argument
-- drawPlace with an optional last argument. The statics currentPlan and otherPlan
-- are module fields, as statics are; otherDst and planFinder are upstream's private
-- instance fields, the finder its own lambda over those statics.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: DirectionBridgeBuild, upstream's inner class, comes with the
--     buildings, and with it findLink and the flow across.
--   - Rendering: drawPlanRegion, drawPlanConfigTop, drawPlace and drawBridge. The
--     regions stay nil, and icons hands them back unset, as Radar's does.
--   - Placement: changePlacementPath, which is Placement's.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local Geometry = require("../../../arc/math/geom/Geometry")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local TargetPriority = require("../../../entities/TargetPriority")
local Vars = require("../../../Vars")

local f32 = Num.f32

local DirectionBridge = setmetatable({}, Block)
DirectionBridge.__index = DirectionBridge

export type DirectionBridge = any

DirectionBridge.currentPlan = nil
DirectionBridge.otherPlan = nil

local function notPorted(what: string): never
	error(`DirectionBridge: not yet ported ({what})`, 3)
end

function DirectionBridge.construct(self: DirectionBridge, name: string)
	Block.construct(self, name)
	self.otherDst = 0
	self.planFinder = function(other: any): boolean
		local currentPlan: any = DirectionBridge.currentPlan
		if
			other.block == self
			and currentPlan ~= other
			and Mathf.clampInt(other.x - currentPlan.x, -1, 1) == Geometry.d4x(currentPlan.rotation)
			and Mathf.clampInt(other.y - currentPlan.y, -1, 1) == Geometry.d4y(currentPlan.rotation)
		then
			local dst = math.max(math.abs(other.x - currentPlan.x), math.abs(other.y - currentPlan.y))
			if dst <= self.otherDst then
				DirectionBridge.otherPlan = other
				self.otherDst = dst
			end
		end
		return false
	end

	self.bridgeRegion = nil
	self.bridgeBotRegion = nil
	self.bridgeLiquidRegion = nil
	self.arrowRegion = nil
	self.dirRegion = nil

	self.range = 4

	self.update = true
	self.solid = true
	self.rotate = true
	self.group = BlockGroup.transportation
	self.noUpdateDisabled = true
	self.priority = TargetPriority.transport
	self.envEnabled = Num.int32(bit32.bor(Env.space, Env.terrestrial, Env.underwater))
	self.drawArrow = false
	self.allowDiagonal = false
	self.regionRotated1 = 1
	self.drawCached = true
end

function DirectionBridge.new(name: string): DirectionBridge
	local self = setmetatable({}, DirectionBridge)
	DirectionBridge.construct(self, name)
	return self
end

function DirectionBridge.init(self: DirectionBridge)
	self:updateClipRadius(f32((self.range + f32(0.5)) * Vars.tilesize))
	Block.init(self)
end

function DirectionBridge.drawPlanRegion(_self: DirectionBridge, _plan: any, _list: any)
	notPorted("rendering")
end

function DirectionBridge.drawPlanConfigTop(_self: DirectionBridge, _plan: any, _list: any)
	notPorted("rendering")
end

function DirectionBridge.icons(self: DirectionBridge): { any }
	return { self.region, self.dirRegion }
end

function DirectionBridge.changePlacementPath(_self: DirectionBridge, _points: any, _rotation: number)
	notPorted("Placement")
end

-- drawPlace(x, y, rotation, valid) and drawPlace(x, y, rotation, valid, line).
function DirectionBridge.drawPlace(
	_self: DirectionBridge,
	_x: number,
	_y: number,
	_rotation: number,
	_valid: boolean,
	_line: boolean?
)
	notPorted("rendering")
end

function DirectionBridge.drawBridge(
	_self: DirectionBridge,
	_rotation: number,
	_x1: number,
	_y1: number,
	_x2: number,
	_y2: number,
	_liquidColor: any
)
	notPorted("rendering")
end

function DirectionBridge.positionsValid(self: DirectionBridge, x1: number, y1: number, x2: number, y2: number): boolean
	if x1 == x2 then
		return math.abs(y1 - y2) <= self.range
	elseif y1 == y2 then
		return math.abs(x1 - x2) <= self.range
	else
		return false
	end
end

-- Whether x is a DirectionBridge: its class, or a superclass of its class, is DirectionBridge.
function DirectionBridge.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DirectionBridge then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DirectionBridge
