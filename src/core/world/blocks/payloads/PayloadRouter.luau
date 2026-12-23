--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/PayloadRouter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- A payload conveyor that sorts: the block or unit type it is configured
-- with goes straight on (or, with invert, everything else does), and the
-- rest are turned aside.
--
-- The translation: Block.class and UnitType.class, the config keys, are
-- those modules, and the handlers write the building's sorted as upstream's
-- do. canSort's two forms (a Block, a UnitType) are one method, told apart
-- as it runs.
local Block = require("../../Block")
local Building = require("../../../entities/Building")
local BuildPayload = require("./BuildPayload")
local ContentType = require("../../../ctype/ContentType")
local Draw = require("../../../arc/graphics/g2d/Draw")
local ItemSelection = require("../ItemSelection")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local PayloadConveyor = require("./PayloadConveyor")
local Rules = require("../../../game/Rules")
local Time = require("../../../arc/util/Time")
local UnitPayload = require("./UnitPayload")
local UnitType = require("../../../type/UnitType")
local Vars = require("../../../Vars")

local f32, imod = Num.f32, Num.imod

local PayloadRouter = setmetatable({}, PayloadConveyor)
PayloadRouter.__index = PayloadRouter

export type PayloadRouter = any

function PayloadRouter.construct(self: PayloadRouter, name: string)
	PayloadConveyor.construct(self, name)
	self.invert = false

	self.overRegion = nil

	self.outputsPayload = true
	self.outputFacing = false
	self.configurable = true
	self.clearOnDoubleTap = true

	self:config(Block, function(tile: any, item: any)
		tile.sorted = item
	end)
	self:config(UnitType, function(tile: any, item: any)
		tile.sorted = item
	end)
	self:configClear(function(tile: any)
		tile.sorted = nil
	end)
end

function PayloadRouter.new(name: string): PayloadRouter
	local self = setmetatable({}, PayloadRouter)
	PayloadRouter.construct(self, name)
	return self
end

function PayloadRouter.drawPlanRegion(self: PayloadRouter, plan: any, list: any)
	PayloadConveyor.drawPlanRegion(self, plan, list)

	Draw.rect(self.overRegion, plan:drawx(), plan:drawy())
end

function PayloadRouter.getPlanConfigs(self: PayloadRouter, options: any)
	options:addSeq(Vars.content:blocks():select(function(b: any): boolean
		return self:canSort(b)
	end))
	options:addSeq(Vars.content:units():select(function(t: any): boolean
		return self:canSort(t)
	end))
end

-- canSort(block) and canSort(unitType): what the sort config may name.
function PayloadRouter.canSort(self: PayloadRouter, x: any): boolean
	if Block.instanceOf(x) then
		local CoreBlock = (require :: any)("../storage/CoreBlock")
		return x:isVisible()
			and x.size <= self.size
			and not CoreBlock.instanceOf(x)
			and not Rules.isBanned(Vars.state.rules, x)
			and x:environmentBuildable()
	elseif UnitType.instanceOf(x) then
		return not x:isHidden() and not x:isBanned() and x:supportsEnv(Vars.state.rules.env)
	end
	error("ClassCastException: not a Block or a UnitType", 2)
end

-- PayloadRouterBuild: a belt that turns to face where its payload goes next.
local PayloadConveyorBuild = PayloadConveyor.PayloadConveyorBuild
local PayloadRouterBuild = setmetatable({}, PayloadConveyorBuild)
PayloadRouterBuild.__index = PayloadRouterBuild
PayloadRouter.PayloadRouterBuild = PayloadRouterBuild
PayloadRouter.buildClass = PayloadRouterBuild

export type PayloadRouterBuild = any

function PayloadRouterBuild.construct(self: PayloadRouterBuild, block: any)
	PayloadConveyorBuild.construct(self, block)
	self.sorted = nil
	self.recDir = 0
	self.matches = false
	self.smoothRot = 0
	self.controlTime = -1
end

function PayloadRouterBuild.add(self: PayloadRouterBuild)
	PayloadConveyorBuild.add(self)
	self.smoothRot = self:rotdeg()
end

function PayloadRouterBuild.pickNext(self: PayloadRouterBuild)
	if self.item ~= nil and self.controlTime <= 0 then
		if self.matches then
			--when the item matches, always move forward.
			self.rotation = self.recDir
			self:onProximityUpdate()
		else
			local rotations = 0
			while true do
				self.rotation = imod(self.rotation + 1, 4)
				--if it doesn't match the sort item and this router is facing forward, skip this rotation
				if not self.matches and self.sorted ~= nil and self.rotation == self.recDir then
					self.rotation += 1
				end
				self:onProximityUpdate()

				--force update to transfer if necessary
				local nextBuild = self.next
				if
					Building.instanceOf(nextBuild, PayloadConveyorBuild)
					and not Building.instanceOf(nextBuild, PayloadRouterBuild)
				then
					nextBuild:updateTile()
				end
				--this condition intentionally uses "accept from itself" conditions, because payload conveyors only accept during the start
				--"accept from self" conditions are for dropped payloads and are less restrictive
				if not (self.blocked or self.next == nil or not self.next:acceptPayload(self.next, self.item)) then
					break
				end
				rotations += 1
				if rotations >= 4 then
					break
				end
			end
		end
	else
		self:onProximityUpdate()
	end
end

function PayloadRouterBuild.control(
	self: PayloadRouterBuild,
	access: any,
	p1: number,
	p2: number,
	p3: number,
	p4: number
)
	PayloadConveyorBuild.control(self, access, p1, p2, p3, p4)
	if access == LAccess.config then
		local prev = self.rotation
		self.rotation = Mathf.modInt(Num.toInt(p1), 4)
		--when manually controlled, routers do not turn automatically for a while, same as turrets
		self.controlTime = 60 * 6
		if prev ~= self.rotation then
			self:onProximityUpdate()
		end
	end
end

function PayloadRouterBuild.onControlSelect(self: PayloadRouterBuild, player: any)
	PayloadConveyorBuild.onControlSelect(self, player)
	--this will immediately snap back if logic controlled
	self.recDir = self.rotation
	self:checkMatch()
end

function PayloadRouterBuild.handlePayload(self: PayloadRouterBuild, source: any, payload: any)
	PayloadConveyorBuild.handlePayload(self, source, payload)
	if self.controlTime < 0 then --don't overwrite logic recDir
		self.recDir = if source == nil then self.rotation else source:relativeTo(self)
	end
	self:checkMatch()
	self:pickNext()
end

function PayloadRouterBuild.checkMatch(self: PayloadRouterBuild)
	local item = self.item
	self.matches = (self.sorted ~= nil and BuildPayload.instanceOf(item) and item:block() == self.sorted)
		or (UnitPayload.instanceOf(item) and item.unit.type == self.sorted)

	if self.block.invert then
		self.matches = not self.matches
	end
end

function PayloadRouterBuild.moveFailed(self: PayloadRouterBuild)
	self:pickNext()
end

function PayloadRouterBuild.updateTile(self: PayloadRouterBuild)
	PayloadConveyorBuild.updateTile(self)

	self.controlTime = f32(self.controlTime - Time.delta)
	self.smoothRot = Mathf.slerpDelta(self.smoothRot, self:rotdeg(), f32(0.2))
end

function PayloadRouterBuild.drawSelect(self: PayloadRouterBuild)
	self:drawItemSelection(self.sorted)
end

function PayloadRouterBuild.draw(self: PayloadRouterBuild)
	local block = self.block
	Draw.rect(block.region, self.x, self.y)

	local dst = f32(0.8)

	Draw.mixcol(self.team.color, Num.max(f32(f32(dst - f32(math.abs(f32(self:fract() - 0.5)) * 2)) / dst), 0))
	Draw.rect(block.topRegion, self.x, self.y, self.smoothRot)
	Draw.reset()

	Draw.rect(block.overRegion, self.x, self.y)

	Draw.z(Layer.blockOver)

	if self.item ~= nil then
		self.item:draw()
	end
end

function PayloadRouterBuild.buildConfiguration(self: PayloadRouterBuild, into: any)
	local block, content = self.block, Vars.content
	local function canSort(sorted: any): boolean
		return block:canSort(sorted)
	end
	ItemSelection.buildTable(
		block,
		into,
		content:blocks():select(canSort):addAll(content:units():select(canSort)),
		function(): any
			return self:config()
		end,
		function(value: any)
			self:configure(value)
		end
	)
end

function PayloadRouterBuild.config(self: PayloadRouterBuild): any?
	return self.sorted
end

function PayloadRouterBuild.version(_self: PayloadRouterBuild): number
	return 1
end

function PayloadRouterBuild.write(self: PayloadRouterBuild, write: any)
	PayloadConveyorBuild.write(self, write)
	write:b(if self.sorted == nil then -1 else self.sorted:getContentType().ordinal)
	write:s(if self.sorted == nil then -1 else self.sorted.id)
	write:b(self.recDir)
end

function PayloadRouterBuild.read(self: PayloadRouterBuild, read: any, revision: number)
	PayloadConveyorBuild.read(self, read, revision)
	if revision >= 1 then
		local ctype = read:b()
		local sort = read:s()
		self.sorted = if ctype == -1 then nil else Vars.content:getByID(ContentType.all[ctype + 1], sort)
		self.recDir = read:b()
		self:checkMatch()
	end
end

-- Whether x is a PayloadRouter: its class, or a superclass of its class, is PayloadRouter.
function PayloadRouter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PayloadRouter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PayloadRouter
