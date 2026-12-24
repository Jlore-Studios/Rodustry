--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/Junction.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none but the language.

-- The conveyors' crossing: an item keeps its direction, buffered capacity deep
-- per side and crossing in speed ticks.
--
-- The translation: Junction's public int capacity shares its name with nothing
-- here (Conveyor's is its own module field), so it keeps it.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local DirectionalItemBuffer = require("../../DirectionalItemBuffer")
local Idle = require("../../../entities/Idle")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Strings = require("../../../arc/util/Strings")
local Time = require("../../../arc/util/Time")

local f32 = Num.f32

local Junction = setmetatable({}, Block)
Junction.__index = Junction

export type Junction = any

function Junction.construct(self: Junction, name: string)
	Block.construct(self, name)
	self.speed = f32(26) --frames taken to go through this junction
	self.capacity = 6
	self.displayedSpeed = f32(13)

	self.update = true
	self.solid = false
	self.underBullets = true
	self.group = BlockGroup.transportation
	self.unloadable = false
	self.noUpdateDisabled = true
	self.drawCached = true
	self.drawDynamic = false
end

function Junction.new(name: string): Junction
	local self = setmetatable({}, Junction)
	Junction.construct(self, name)
	return self
end

function Junction.setStats(self: Junction)
	Block.setStats(self)

	--(60f / speed * capacity) returns 13.84 which is not the actual value (non linear, depends on fps)
	self.stats:add(Stat.itemsMoved, self.displayedSpeed, StatUnit.itemsSecond)
	self.stats:add(Stat.itemCapacity, function(table: any)
		table:add(`{Strings.autoFixed(self.capacity, 2)} {StatUnit.items:localized()} {StatUnit.perSide:localized()}`)
	end)
end

function Junction.outputsItems(_self: Junction): boolean
	return true
end

-- Java's Junction.JunctionBuild.
local JunctionBuild = setmetatable({}, Building)
JunctionBuild.__index = JunctionBuild
Junction.JunctionBuild = JunctionBuild
Junction.buildClass = JunctionBuild

function JunctionBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.buffer = DirectionalItemBuffer.new(block.capacity)
end

function JunctionBuild.acceptStack(_self: any, _item: any, _amount: number, _source: any): number
	return 0
end

function JunctionBuild.updateTile(self: any)
	local buffer = self.buffer
	for i = 0, 3 do
		if buffer.indexes[i + 1] > 0 then
			if buffer.indexes[i + 1] > self.block.capacity then
				buffer.indexes[i + 1] = self.block.capacity
			end
			-- BufferItem.time and item of the first entry, which poll and the port's packing keep together.
			local item, inTime = buffer:first(i)

			if Time.time >= f32(inTime + f32(self.block.speed / self.timeScale)) or Time.time < inTime then
				local dest = self:nearby(i)

				--skip blocks that don't want the item, keep waiting until they do
				if item == nil or dest == nil or not dest:acceptItem(self, item) or dest.team ~= self.team then
					continue
				end

				dest:handleItem(self, item)
				Idle.tell(self)
				buffer:remove(i)
			end
		end
	end
end

-- One rests that is empty, or whose first items aren't due yet, or nobody takes them (Idle.luau).
function JunctionBuild.idleFor(self: any): (number, number?, boolean?)
	local buffer, most = self.buffer, math.huge
	for i = 0, 3 do
		if buffer.indexes[i + 1] > 0 then
			local item, inTime = buffer:first(i)
			-- as Idle.left has it: the clock is rounded, and so is the sum
			local left = inTime + self.block.speed / self.timeScale - Time.time - (0.01 + Time.time * 2 ^ -22)
			if Time.time >= inTime and left > 0 then
				most = math.min(most, left)
				continue
			end
			local dest = self:nearby(i)
			if
				item ~= nil
				and dest ~= nil
				and dest.team == self.team
				and (dest:acceptItem(self, item) or not Idle.watchAccept(dest, self, self))
			then
				return 0
			end
		end
	end
	return math.min(Idle.steady(self), most), nil, true
end

function JunctionBuild.handleItem(self: any, source: any, item: any)
	Idle.wake(self)
	local relative = source:relativeTo(self.tile)
	self.buffer:accept(relative, item)
end

function JunctionBuild.acceptItem(self: any, source: any, _item: any): boolean
	local relative = source:relativeTo(self.tile)

	if relative == -1 or not self.buffer:accepts(relative) then
		return false
	end
	local to = self:nearby(relative)
	return to ~= nil and to.team == self.team
end
Idle.accepting(JunctionBuild, function(self: any, _source: any, who: any): boolean
	Idle.follow(self, who)
	return true
end)

function JunctionBuild.version(_self: any): number
	return 1
end

function JunctionBuild.write(self: any, write: any)
	Building.write(self, write)
	self.buffer:write(write)
end

function JunctionBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.buffer:read(read, revision == 0)
end

-- Whether x is a Junction: its class, or a superclass of its class, is Junction.
function Junction.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Junction then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Junction
