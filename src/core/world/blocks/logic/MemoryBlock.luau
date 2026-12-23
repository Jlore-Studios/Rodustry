--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/MemoryBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, accessible, canBreak, the capacity sense, setStats and MemoryBuild; an object in a slot is not saved yet.

-- A numbered memory for logic: each building holds memoryCapacity slots,
-- each a number or an object, that processors read and write by address.
-- A privileged cell (a world cell) can only be edited where the rules
-- allow world processors.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - MemoryBuild's saved objects, which wait for TypeIO (the saves lane).
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Env = require("../../meta/Env")
local LAccess = require("../../../logic/LAccess")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Vars = require("../../../Vars")

local MemoryBlock = setmetatable({}, Block)
MemoryBlock.__index = MemoryBlock

export type MemoryBlock = any

function MemoryBlock.construct(self: MemoryBlock, name: string)
	Block.construct(self, name)
	self.memoryCapacity = 32

	self.destructible = true
	self.solid = true
	self.group = BlockGroup.logic
	self.drawDisabled = false
	self.envEnabled = Env.any
	self.canOverdrive = false
end

function MemoryBlock.new(name: string): MemoryBlock
	local self = setmetatable({}, MemoryBlock)
	MemoryBlock.construct(self, name)
	return self
end

function MemoryBlock.setStats(self: MemoryBlock)
	Block.setStats(self)

	self.stats:add(Stat.memoryCapacity, self.memoryCapacity, StatUnit.none)
end

function MemoryBlock.accessible(self: MemoryBlock): boolean
	return not self.privileged or Vars.state.rules.editor or Vars.state.rules.allowEditWorldProcessors
end

function MemoryBlock.sense(self: MemoryBlock, sensor: any): number
	if sensor == LAccess.memoryCapacity then
		return self.memoryCapacity
	end
	return Block.sense(self, sensor)
end

function MemoryBlock.canBreak(self: MemoryBlock, _tile: any): boolean
	return self:accessible()
end

-- TypeIO, once the saves lane lands it.
local function typeIO(): any
	return error("MemoryBlock: not yet ported (TypeIO)", 3)
end

-- TypeIO's types of null and of a Double.
local NULL_TYPE, DOUBLE_TYPE = 0, 11

-- What a slot of objectMemory holds when its value is a number, in numberMemory.
local sentinel = table.freeze({})

-- Java's MemoryBlock.MemoryBuild.
local MemoryBuild: any = setmetatable({}, Building)
MemoryBuild.__index = MemoryBuild
MemoryBlock.MemoryBuild = MemoryBuild
MemoryBlock.buildClass = MemoryBuild

function MemoryBuild.construct(self: any, block: any)
	Building.construct(self, block)
	-- Objects stored in this memory building, nil for Java's null. All slots contain 0 when first initialized.
	self.objectMemory = table.create(block.memoryCapacity, sentinel)
	-- Numbers stored in this memory building.
	self.numberMemory = table.create(block.memoryCapacity, 0)
	-- Java's objectMemory.length, which a Luau array with nils in it doesn't know.
	self.memoryLength = block.memoryCapacity
end

--massive byte size means picking up causes sync issues
function MemoryBuild.canPickup(_self: any): boolean
	return false
end

function MemoryBuild.collide(self: any, _other: any): boolean
	return not self.block.privileged
end

function MemoryBuild.displayable(self: any): boolean
	return self.block:accessible()
end

function MemoryBuild.readable(self: any, exec: any): boolean
	return self:isValid() and (exec.privileged or (self.team == exec.team and not self.block.privileged))
end

function MemoryBuild.readLVar(self: any, position: any, output: any)
	local address = position:numi()
	--Return null when out of bounds. (instead of 0)
	if address < 0 or address >= self.memoryLength then
		output:setobj(nil)
		return
	end

	local value = self.objectMemory[address + 1]
	if rawequal(value, sentinel) then
		output:setnum(self.numberMemory[address + 1])
	else
		output:setobj(value)
	end
end

function MemoryBuild.writable(self: any, exec: any): boolean
	return self:readable(exec)
end

function MemoryBuild.writeLVar(self: any, position: any, value: any)
	local address = position:numi()
	if address < 0 or address >= self.memoryLength then
		return
	end

	if value.isobj then
		self.objectMemory[address + 1] = value.objval
	else
		self.objectMemory[address + 1] = sentinel
		self.numberMemory[address + 1] = value.numval
	end
end

function MemoryBuild.sense(self: any, sensor: any): number
	if sensor == LAccess.memoryCapacity then
		return self.block.memoryCapacity
	end
	return Building.sense(self, sensor)
end

function MemoryBuild.damage(self: any, amount: number)
	if self.block.privileged then
		return
	end
	Building.damage(self, amount)
end

function MemoryBuild.version(_self: any): number
	return 1
end

function MemoryBuild.write(self: any, write: any)
	Building.write(self, write)

	write:i(self.memoryLength)
	for i = 1, self.memoryLength do
		local value = self.objectMemory[i]
		if rawequal(value, sentinel) then
			-- What TypeIO.writeObject writes for a Double.
			write:b(DOUBLE_TYPE)
			write:d(self.numberMemory[i])
		elseif value == nil then
			write:b(NULL_TYPE)
		else
			typeIO().writeObject(write, value)
		end
	end
end

function MemoryBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)

	local amount = read:i()

	if revision == 0 then
		for i = 1, amount do
			local val = read:d()
			if i <= self.memoryLength then
				self.objectMemory[i] = sentinel
				self.numberMemory[i] = val
			end
		end
		return
	end

	--read all data, but ignore anything not fitting inside this memory building
	for i = 1, amount do
		local type = read:b()
		if type == DOUBLE_TYPE then
			--same logic as readObject, but prevents boxing
			local value = read:d()
			if i <= self.memoryLength then
				self.objectMemory[i] = sentinel
				self.numberMemory[i] = value
			end
		else
			local value = if type == NULL_TYPE then nil else typeIO().readObject(read, true, nil, false, true, type)
			if i <= self.memoryLength then
				self.objectMemory[i] = value
			end
		end
	end
end

function MemoryBuild.afterReadAll(self: any)
	Building.afterReadAll(self)
	--unbox any memory contents which require it
	for i = 1, self.memoryLength do
		--skips sentinel objects
		local value = self.objectMemory[i]
		if type(value) == "table" and type(value.unbox) == "function" then -- a TypeIO.Boxed
			self.objectMemory[i] = value:unbox()
		end
	end
end

-- Whether x is a MemoryBlock: its class, or a superclass of its class, is MemoryBlock.
function MemoryBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MemoryBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MemoryBlock
