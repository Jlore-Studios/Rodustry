--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/DuctJunction.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the block and its building; no load or drawing.

-- The ducts' crossing: an item keeps the direction it came in on, one per side,
-- crossing in speed ticks. No base block is one; Duct's junctionReplacement is
-- upstream's commented-out seam for it.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Rendering: load, which would also mark the sprite square, and the building's
--     drawing. The regions stay nil.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local TargetPriority = require("../../../entities/TargetPriority")

local f32 = Num.f32

local DuctJunction = setmetatable({}, Block)
DuctJunction.__index = DuctJunction

export type DuctJunction = any

local function notPorted(what: string): never
	error(`DuctJunction: not yet ported ({what})`, 3)
end

-- TypeIO.writeItem: an item's id as a short, or -1 for null. The saves lane's TypeIO takes over once it is in main.
local function writeItem(write: any, item: any)
	write:s(if item == nil then -1 else item.id)
end

local function readItem(read: any): any
	local id = read:s()
	return if id == -1 then nil else (require :: any)("../../../Vars").content:item(id)
end

function DuctJunction.construct(self: DuctJunction, name: string)
	Block.construct(self, name)
	self.transparentColor = Color.new(f32(0.4), f32(0.4), f32(0.4), f32(0.1))
	self.bottomRegion = nil
	self.topRegion = nil
	self.speed = f32(5)

	self.update = true
	self.solid = false
	self.underBullets = true
	self.group = BlockGroup.transportation
	self.unloadable = false
	self.floating = true
	self.noUpdateDisabled = true
	self.hasItems = true

	self.priority = TargetPriority.transport
	self.envEnabled = Num.int32(bit32.bor(Env.space, Env.terrestrial, Env.underwater))
end

function DuctJunction.new(name: string): DuctJunction
	local self = setmetatable({}, DuctJunction)
	DuctJunction.construct(self, name)
	return self
end

function DuctJunction.setStats(self: DuctJunction)
	Block.setStats(self)
	--4 tems is misleading
	self.stats:remove(Stat.itemCapacity)
end

function DuctJunction.load(_self: DuctJunction)
	notPorted("rendering")
end

function DuctJunction.outputsItems(_self: DuctJunction): boolean
	return true
end

function DuctJunction.init(self: DuctJunction)
	self.itemCapacity = 4
	Block.init(self)
end

-- Java's DuctJunction.DuctJunctionBuild.
local DuctJunctionBuild = setmetatable({}, Building)
DuctJunctionBuild.__index = DuctJunctionBuild
DuctJunction.DuctJunctionBuild = DuctJunctionBuild
DuctJunction.buildClass = DuctJunctionBuild

function DuctJunctionBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.itemdata = {}
	self.times = { 0, 0, 0, 0 }
end

function DuctJunctionBuild.draw(_self: any)
	notPorted("rendering")
end

function DuctJunctionBuild.updateTile(self: any)
	local speed = self.block.speed
	local inc = f32(f32(self:edelta() / speed) * 2)
	local itemdata, times = self.itemdata, self.times

	for i = 0, 3 do
		local item = itemdata[i + 1]
		if item ~= nil then
			times[i + 1] = f32(times[i + 1] + inc)
			if times[i + 1] >= f32(1 - f32(1 / speed)) then
				local next = self:nearby(i)

				if next ~= nil and next.team == self.team and next:acceptItem(self, item) then
					next:handleItem(self, item)
					itemdata[i + 1] = nil
					self.items:remove(item, 1)
					times[i + 1] = math.fmod(times[i + 1], f32(1 - f32(1 / speed)))
				end
			end
		else
			--TODO: reset progress or not?
			times[i + 1] = 0
		end
	end
end

function DuctJunctionBuild.handleItem(self: any, source: any, item: any)
	local relative = source:relativeTo(self.tile)
	if relative == -1 then
		return
	end
	self.itemdata[relative + 1] = item
	self.times[relative + 1] = -1
	self.items:add(item, 1)
end

function DuctJunctionBuild.acceptItem(self: any, source: any, _item: any): boolean
	local relative = source:relativeTo(self.tile)

	if relative == -1 or self.itemdata[relative + 1] ~= nil then
		return false
	end
	local to = self:nearby(relative)
	return to ~= nil and to.team == self.team
end

function DuctJunctionBuild.acceptStack(_self: any, _item: any, _amount: number, _source: any): number
	return 0
end

function DuctJunctionBuild.removeStack(self: any, item: any, amount: number): number
	local removed = 0
	for i = 1, 4 do
		if amount <= 0 then
			break
		end
		if self.itemdata[i] == item then
			amount -= 1
			removed += 1
			self.itemdata[i] = nil
			self.items:remove(item, 1)
		end
	end
	return removed
end

function DuctJunctionBuild.write(self: any, write: any)
	Building.write(self, write)
	for i = 1, 4 do
		write:f(self.times[i])
		writeItem(write, self.itemdata[i])
	end
end

function DuctJunctionBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	for i = 1, 4 do
		self.times[i] = read:f()
		self.itemdata[i] = readItem(read)
	end
end

-- Whether x is a DuctJunction: its class, or a superclass of its class, is DuctJunction.
function DuctJunction.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DuctJunction then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DuctJunction
