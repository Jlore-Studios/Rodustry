--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/Conduit.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: ConduitBuild's draw(boolean) is drawBool.

-- The pipe liquid flows along: it moves forward what it holds each flow tick, and
-- leaks what a full pipe ahead can't take unless leaks is off.
--
-- The translation: Conduit implements Autotiler, so it copies its defaults below and
-- defines blends (Autotiler's header); the statics rotatePad, hpad and rotateOffsets
-- are module fields, as statics are. timerFlow takes the timer index after Block's.
-- rotateRegions is Java's [rotation][fluid type][frame], each from 1 here.
local BuildingComp: any = require("../../../entities/comp/BuildingComp")
local Autotiler = require("../Autotiler")
local Block = require("../../Block")
local Blocks = require("../../../content/Blocks")
local BuildingCacheLayer = require("../../../graphics/BuildingCacheLayer")
local ChainedBuilding = require("../distribution/ChainedBuilding")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local DirectionBridge = require("../distribution/DirectionBridge")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Geometry = require("../../../arc/math/geom/Geometry")
local Idle = require("../../../entities/Idle")
local ItemBridge = require("../distribution/ItemBridge")
local Layer = require("../../../graphics/Layer")
local Liquid = require("../../../type/Liquid")
local LiquidBlock = require("./LiquidBlock")
local LiquidJunction = require("./LiquidJunction")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Placement = require("../../../input/Placement")
local TargetPriority = require("../../../entities/TargetPriority")
local TextureRegion = require("../../../arc/graphics/g2d/TextureRegion")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32
local SliceMode = Autotiler.SliceMode
local tilesize = Vars.tilesize

local Conduit = setmetatable({}, LiquidBlock)
Conduit.__index = Conduit

export type Conduit = any

Conduit.rotatePad = f32(6)
Conduit.hpad = f32(Conduit.rotatePad / 2 / 4)
Conduit.rotateOffsets = {
	{ Conduit.hpad, Conduit.hpad },
	{ -Conduit.hpad, Conduit.hpad },
	{ -Conduit.hpad, -Conduit.hpad },
	{ Conduit.hpad, -Conduit.hpad },
}

function Conduit.construct(self: Conduit, name: string)
	LiquidBlock.construct(self, name)
	self.timerFlow = self.timers
	self.timers += 1

	self.botColor = Color.valueOf("565656")

	self.topRegions = nil
	self.botRegions = nil
	self.capRegion = nil
	self.rotateRegions = nil

	self.padCorners = true
	self.leaks = true
	self.junctionReplacement = nil
	self.bridgeReplacement = nil
	self.rotBridgeReplacement = nil

	self.rotate = true
	self.solid = false
	self.floating = true
	self.underBullets = true
	self.conveyorPlacement = true
	self.noUpdateDisabled = true
	self.canOverdrive = false
	self.priority = TargetPriority.transport
	self.drawCached = true
	self.buildingCacheLayer = BuildingCacheLayer.under
end

function Conduit.new(name: string): Conduit
	local self = setmetatable({}, Conduit)
	Conduit.construct(self, name)
	return self
end

function Conduit.init(self: Conduit)
	Block.init(self)

	if self.junctionReplacement == nil then
		self.junctionReplacement = Blocks.liquidJunction
	end
	if self.bridgeReplacement == nil or not ItemBridge.instanceOf(self.bridgeReplacement) then
		self.bridgeReplacement = Blocks.bridgeConduit
	end
end

function Conduit.load(self: Conduit)
	Block.load(self)

	self.rotateRegions = { { {}, {} }, { {}, {} }, { {}, {} }, { {}, {} } }

	if Vars.renderer ~= nil then
		local pad = Conduit.rotatePad
		local frames = Vars.renderer:getFluidFrames()

		for rot = 0, 3 do
			for fluid = 1, 2 do
				for frame = 1, Liquid.animationFrames do
					local base = frames[fluid][frame]
					local result = TextureRegion.new()
					result:set(base)

					if rot == 0 then
						result:setX(result:getX() + pad)
						result:setHeight(result.height - pad)
					elseif rot == 1 then
						result:setWidth(result.width - pad)
						result:setHeight(result.height - pad)
					elseif rot == 2 then
						result:setWidth(result.width - pad)
						result:setY(result:getY() + pad)
					else
						result:setX(result:getX() + pad)
						result:setY(result:getY() + pad)
					end

					self.rotateRegions[rot + 1][fluid][frame] = result
				end
			end
		end
	end
end

function Conduit.drawPlanRegion(self: Conduit, plan: any, list: any)
	local bits = self:getTiling(plan, list)

	if bits == nil then
		return
	end

	local pa = Draw.getColorAlpha()

	Draw.scl(bits[2], bits[3])
	Draw.color(self.botColor, pa * self.botColor.a)
	Draw.rect(self.botRegions[bits[1] + 1], plan:drawx(), plan:drawy(), plan.rotation * 90)
	Draw.color(Color.white, pa)
	Draw.rect(self.topRegions[bits[1] + 1], plan:drawx(), plan:drawy(), plan.rotation * 90)
	Draw.scl()
end

function Conduit.getReplacement(self: Conduit, req: any, plans: any): any
	if self.junctionReplacement == nil then
		return self
	end

	-- Upstream asks for req's block, not the plan's it looks at, so this does too.
	local function cont(p: any): boolean
		return plans:containsBoolf(function(o: any): boolean
			return o.x == req.x + p.x
				and o.y == req.y + p.y
				and (Conduit.instanceOf(req.block) or LiquidJunction.instanceOf(req.block))
		end)
	end
	return if cont(Geometry.d4(req.rotation))
			and cont(Geometry.d4(req.rotation - 2))
			and req:tile() ~= nil
			and Conduit.instanceOf(req:tile():block())
			and Mathf.modInt(req:build().rotation - req.rotation, 2) == 1
		then self.junctionReplacement
		else self
end

function Conduit.blends(
	self: Conduit,
	tile: any,
	rotation: number,
	otherx: number,
	othery: number,
	otherrot: number,
	otherblock: any
): boolean
	return otherblock.hasLiquids
		and (otherblock.outputsLiquid or self:lookingAt(tile, rotation, otherx, othery, otherblock))
		and self:lookingAtEither(tile, rotation, otherx, othery, otherrot, otherblock)
end

local function isConduit(b: any): boolean
	return Conduit.instanceOf(b)
end

function Conduit.handlePlacementLine(self: Conduit, plans: any)
	if self.bridgeReplacement == nil then
		return
	end

	local duct = self.rotBridgeReplacement
	if duct ~= nil and DirectionBridge.instanceOf(duct) then
		Placement.calculateBridges(plans, duct, true, isConduit)
	else
		Placement.calculateBridges(plans, self.bridgeReplacement, true, isConduit)
	end
end

function Conduit.icons(self: Conduit): { any }
	return { Core.atlas:find("conduit-bottom"), self.topRegions[1] }
end

-- Autotiler's defaults, the ones this class doesn't define.
Conduit.sliced = Autotiler.sliced
Conduit.topHalf = Autotiler.topHalf
Conduit.botHalf = Autotiler.botHalf
Conduit.getTiling = Autotiler.getTiling
Conduit.buildBlending = Autotiler.buildBlending
Conduit.transformCase = Autotiler.transformCase
Conduit.facing = Autotiler.facing
Conduit.blendsBuildPlan = Autotiler.blendsBuildPlan
Conduit.blendsInt = Autotiler.blendsInt
Conduit.blendsArmored = Autotiler.blendsArmored
Conduit.notLookingAt = Autotiler.notLookingAt
Conduit.lookingAtEither = Autotiler.lookingAtEither
Conduit.lookingAt = Autotiler.lookingAt

-- Java's Conduit.ConduitBuild. draw(under) is drawBool, beside draw().
local LiquidBuild: any = LiquidBlock.LiquidBuild
local ConduitBuild: any = setmetatable({}, LiquidBuild)
ConduitBuild.__index = ConduitBuild
Conduit.ConduitBuild = ConduitBuild
Conduit.buildClass = ConduitBuild
ConduitBuild[ChainedBuilding] = true

function ConduitBuild.construct(self: any, block: any)
	LiquidBuild.construct(self, block)
	self.smoothLiquid = 0
	self.blendbits = 0
	self.xscl = 1
	self.yscl = 1
	self.blending = 0
	self.capped = false
	self.backCapped = false
end

function ConduitBuild.drawCached(self: any)
	self:drawBool(true)
end

function ConduitBuild.draw(self: any)
	self:drawBool(false)
end

function ConduitBuild.drawBool(self: any, under: boolean)
	Idle.settled(self)
	local block, x, y, r = self.block, self.x, self.y, self.rotation

	if under then
		Draw.color(block.botColor)
	end

	--draw extra conduits facing this one for tiling purposes
	Draw.z(Layer.blockUnder)
	for i = 0, 3 do
		if bit32.band(self.blending, bit32.lshift(1, i)) ~= 0 then
			local dir = r - i
			self:drawAt(
				x + Geometry.d4x(dir) * tilesize * 0.75,
				y + Geometry.d4y(dir) * tilesize * 0.75,
				0,
				if i == 0 then r else dir,
				if i ~= 0 then SliceMode.bottom else SliceMode.top,
				under
			)
		end
	end

	Draw.z(Layer.block)

	Draw.scl(self.xscl, self.yscl)
	self:drawAt(x, y, self.blendbits, r, SliceMode.none, under)
	Draw.reset()

	if not under then
		return
	end

	if self.capped and block.capRegion:found() then
		Draw.rect(block.capRegion, x, y, self:rotdeg())
	end
	if self.backCapped and block.capRegion:found() then
		Draw.rect(block.capRegion, x, y, self:rotdeg() + 180)
	end
end

function ConduitBuild.drawAt(
	self: any,
	x: number,
	y: number,
	bits: number,
	rotation: number,
	slice: any,
	under: boolean
)
	local block = self.block
	local angle = rotation * 90
	if under then
		Draw.rect(block:sliced(block.botRegions[bits + 1], slice), x, y, angle)
	else
		local offset = if self.yscl == -1 then 3 else 0

		local liquid = self.liquids:current()
		local frame = liquid:getAnimationFrame()
		local gas = if liquid.gas then 1 else 0
		local ox, oy = 0, 0
		local wrapRot = Num.imod(rotation + offset, 4)
		local corner = bits == 1 and block.padCorners
		local liquidr = if corner
			then block.rotateRegions[wrapRot + 1][gas + 1][frame + 1]
			else Vars.renderer.fluidFrames[gas + 1][frame + 1]

		if corner then
			ox = Conduit.rotateOffsets[wrapRot + 1][1]
			oy = Conduit.rotateOffsets[wrapRot + 1][2]
		end

		--the drawing state machine sure was a great design choice with no downsides or hidden behavior!!!
		local xscl, yscl = Draw.xscl, Draw.yscl
		Draw.scl(1, 1)
		Drawf.liquid(
			block:sliced(liquidr, slice),
			x + ox,
			y + oy,
			self.smoothLiquid,
			liquid.color:write(Tmp.c1):aFloat(1)
		)
		Draw.scl(xscl, yscl)

		Draw.rect(block:sliced(block.topRegions[bits + 1], slice), x, y, angle)
	end
end

function ConduitBuild.onProximityUpdate(self: any)
	LiquidBuild.onProximityUpdate(self)
	self:recache()

	local bits = self.block:buildBlending(self.tile, self.rotation, nil, true)
	self.blendbits = bits[1]
	self.xscl = bits[2]
	self.yscl = bits[3]
	self.blending = bits[5]

	local next, prev = self:front(), self:back()
	self.capped = next == nil or next.team ~= self.team or not next.block.hasLiquids
	self.backCapped = self.blendbits == 0 and (prev == nil or prev.team ~= self.team or not prev.block.hasLiquids)
end

-- Whether it takes liquids from where the source is, which isn't ahead of it. Those beside it ask in nearly each of their updates: their
-- answers are kept with what BuildingComp keeps of the neighbors. First where it stands and its rotation at the time, and then for each source
-- the building, its tile and the answer.
local function behind(self: any, source: any): boolean
	local near, tile, rotation = self.near, self.tile, self.rotation
	if tile == nil or source == self then
		return true
	end
	local known: { any } = near and near.behind
	if not known or known[1] ~= tile or known[2] ~= rotation then
		known = BuildingComp.keepNear(self, "behind", { tile, rotation } :: { any })
	end
	local from = source.tile
	for at = 3, #known, 3 do
		if known[at] == source and known[at + 1] == from then
			return known[at + 2]
		end
	end
	local answer = (source:relativeTo(tile.x, tile.y) + 2) % 4 ~= rotation
	if from ~= nil and self.proximity:contains(source) then
		table.insert(known, source)
		table.insert(known, from)
		table.insert(known, answer)
	end
	return answer
end

function ConduitBuild.acceptLiquid(self: any, source: any, liquid: any): boolean
	self:noSleep()
	local liquids = self.liquids
	return (liquids.currentField == liquid or liquids:currentAmount() < f32(0.2)) and behind(self, source)
end

-- Each question keeps an empty one from its sleep, which would change its place among those that are updated. So whoever asks
-- an empty one has to go on asking.
function ConduitBuild.saysLiquid(self: any): boolean
	return self.liquids:currentAmount() > f32(0.0001)
end
Idle.acceptingLiquid(ConduitBuild.acceptLiquid, ConduitBuild.saysLiquid)

function ConduitBuild.updateTile(self: any)
	local block, liquids = self.block, self.liquids
	local liquid = liquids.currentField
	local held = liquids.liquids[liquid.id + 1]
	local smooth, full = self.smoothLiquid, f32(held / block.liquidCapacity)
	if smooth ~= full then --from one to the same is the same
		self.smoothLiquid = Mathf.lerpDelta(smooth, full, f32(0.05))
	end

	if held > f32(0.0001) and self:timer(block.timerFlow, 1) then
		self:moveLiquidForward(block.leaks, liquid)
		self:noSleep()
	else
		self:sleep()
	end
end

-- It rests while nothing flows on. What shows of its liquid still evens out. An empty one soon sleeps by upstream's own rule.
function ConduitBuild.idleFor(self: any): number
	local block, liquids = self.block, self.liquids
	if
		getmetatable(self).updateTile ~= ConduitBuild.updateTile
		or not self.enabled
		or liquids:currentAmount() <= f32(0.0001)
	then
		return 0
	end
	local next = self.tile:nearby(self.rotation)
	if next ~= nil then
		if next.build == nil then
			if block.leaks then
				return 0
			end
		elseif not Idle.stays(self, next.build, liquids:current()) then
			return 0
		end
	end
	return Idle.steady(self)
end

function ConduitBuild.catchUp(self: any, idle: any, from: number, to: number)
	local block = self.block
	local full = f32(self.liquids:currentAmount() / block.liquidCapacity)
	self.smoothLiquid = Idle.lerps(idle, self.smoothLiquid, full, f32(0.05), from, to)
	-- An update that its timer has nothing flow in counts as sleep.
	local held, slept = self.timerField.times, self.sleepTime
	local came = held[block.timerFlow + 1]
	for pass = from + 1, to do
		local slot = pass % Idle.KEPT + 1
		local now = idle.times[slot]
		if f32(now - came) >= 1 or now < came then
			came, slept = now, 0
		else
			slept = f32(slept + idle.deltas[slot])
		end
	end
	held[block.timerFlow + 1] = came
	if slept ~= self.sleepTime then
		self.sleepTime = slept
	end
end

function ConduitBuild.next(self: any): any?
	local next = self.tile:nearby(self.rotation)
	if next ~= nil and Building.instanceOf(next.build, ConduitBuild) then
		return next.build
	end
	return nil
end

-- Whether x is a Conduit: its class, or a superclass of its class, is Conduit.
function Conduit.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Conduit then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Conduit
