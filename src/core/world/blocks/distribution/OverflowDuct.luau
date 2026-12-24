--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/OverflowDuct.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none but that one that is empty or blocked rests (Idle.luau).

-- The ducts' overflow gate: items go straight while ahead takes them, else to the
-- sides, one every speed ticks; inverted (an underflow duct) the sides come first.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local DuctRest = require("./DuctRest")
local Edges = require("../../Edges")
local Env = require("../../meta/Env")
local Idle = require("../../../entities/Idle")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")
local Time = require("../../../arc/util/Time")

local scratch = buffer.create(4)
-- Num.f32, here so that the compiler puts it in place of its calls.
local function f32(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readf32(scratch, 0)
end

local OverflowDuct = setmetatable({}, Block)
OverflowDuct.__index = OverflowDuct

export type OverflowDuct = any

function OverflowDuct.construct(self: OverflowDuct, name: string)
	Block.construct(self, name)
	self.speed = f32(5)
	self.invert = false

	self.topRegion = nil

	self.group = BlockGroup.transportation
	self.update = true
	self.solid = false
	self.hasItems = true
	self.conveyorPlacement = true
	self.unloadable = false
	self.itemCapacity = 1
	self.noUpdateDisabled = true
	self.rotate = true
	self.underBullets = true
	self.priority = TargetPriority.transport
	self.envEnabled = Num.int32(bit32.bor(Env.space, Env.terrestrial, Env.underwater))
	self.regionRotated1 = 1
	self.drawCached = true
	self.drawDynamic = false
end

function OverflowDuct.new(name: string): OverflowDuct
	local self = setmetatable({}, OverflowDuct)
	OverflowDuct.construct(self, name)
	return self
end

function OverflowDuct.setStats(self: OverflowDuct)
	Block.setStats(self)

	self.stats:add(Stat.itemsMoved, f32(60 / self.speed), StatUnit.itemsSecond)
end

function OverflowDuct.icons(self: OverflowDuct): { any }
	return { self.region, self.topRegion }
end

function OverflowDuct.drawPlanRegion(self: OverflowDuct, plan: any, _list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
end

function OverflowDuct.rotatedOutput(_self: OverflowDuct, _x: number, _y: number, _destination: any?): boolean
	return false
end

-- Java's OverflowDuct.OverflowDuctBuild.
local OverflowDuctBuild = setmetatable({}, Building)
OverflowDuctBuild.__index = OverflowDuctBuild
OverflowDuct.OverflowDuctBuild = OverflowDuctBuild
OverflowDuct.buildClass = OverflowDuctBuild

function OverflowDuctBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.progressField = 0
	self.current = nil
end

function OverflowDuctBuild.draw(self: any)
	Draw.rect(self.block.region, self.x, self.y)
	Draw.rect(self.block.topRegion, self.x, self.y, self:rotdeg())
end

function OverflowDuctBuild.updateTile(self: any)
	if self.current ~= nil then
		-- edelta() / speed * 2
		local speed = self.block.speed
		local moved = f32(f32(f32(self.efficiency * f32(Time.delta * self.timeScale)) / speed) * 2)
		self.progressField = f32(self.progressField + moved)
		if self.progressField >= f32(1 - f32(1 / speed)) then
			local target = self:target()
			if target ~= nil then
				target:handleItem(self, self.current)
				self.cdump = if self.cdump == 0 then 2 else 0
				self.items:remove(self.current, 1)
				self.current = nil
				self.progressField = math.fmod(self.progressField, f32(1 - f32(1 / speed)))
			end
		end
	else
		self.progressField = 0
	end

	if self.current == nil and self.items:total() > 0 then
		self.current = self.items:first()
	end
end

function OverflowDuctBuild.target(self: any): any?
	local current = self.current
	if current == nil then
		return nil
	end

	if self.block.invert then --Lots of extra code. Make separate UnderflowDuct class?
		local l, r = self:left(), self:right()
		local lc = l ~= nil and l.team == self.team and l:acceptItem(self, current)
		local rc = r ~= nil and r.team == self.team and r:acceptItem(self, current)

		if lc and not rc then
			return l
		elseif rc and not lc then
			return r
		elseif lc and rc then
			return if self.cdump == 0 then l else r
		end
	end

	local front = self:front()
	if front ~= nil and front.team == self.team and front:acceptItem(self, current) then
		return front
	end

	if self.block.invert then
		return nil
	end

	for i = -1, 1 do
		-- i + cdump + 1 is never negative, so Luau's % is Java's here.
		local dir = Mathf.modInt(self.rotation + (((i + self.cdump + 1) % 3) - 1), 4)
		if dir == self.rotation then
			continue
		end
		local other = self:nearby(dir)
		if other ~= nil and other.team == self.team and other:acceptItem(self, current) then
			return other
		end
	end

	return nil
end

-- Whether nobody takes its item: target() asks these three, inverted or not.
local function stuck(self: any): boolean
	return DuctRest.refused(self, self:front())
		and DuctRest.refused(self, self:left())
		and DuctRest.refused(self, self:right())
end

-- One rests that is empty, or whose item nobody takes (Idle.luau).
function OverflowDuctBuild.idleFor(self: any): number
	if
		DuctRest.may(self, OverflowDuctBuild.updateTile)
		and (self.current == nil or (DuctRest.tried(self) and stuck(self)))
	then
		return Idle.steady(self)
	end
	return 0
end

function OverflowDuctBuild.catchUp(self: any, idle: any, from: number, to: number)
	if self.current ~= nil then
		DuctRest.catchUp(self, idle, from, to)
	end
end

function OverflowDuctBuild.acceptItem(self: any, source: any, _item: any): boolean
	return self.current == nil
		and self.items:total() == 0
		and Edges.getFacingEdge(source.tile, self.tile):relativeTo(self.tile) == self.rotation
end

Idle.accepting(OverflowDuctBuild, Idle.byItems)

function OverflowDuctBuild.removeStack(self: any, item: any, amount: number): number
	local removed = Building.removeStack(self, item, amount)
	if item == self.current then
		self.current = nil
	end
	return removed
end

function OverflowDuctBuild.handleStack(self: any, item: any, amount: number, source: any)
	Building.handleStack(self, item, amount, source)
	self.current = item
end

function OverflowDuctBuild.handleItem(self: any, _source: any, item: any)
	Idle.wake(self)
	self.current = item
	self.progressField = -1
	self.items:add(item, 1)
	self:noSleep()
end

-- Whether x is an OverflowDuct: its class, or a superclass of its class, is OverflowDuct.
function OverflowDuct.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == OverflowDuct then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return OverflowDuct
