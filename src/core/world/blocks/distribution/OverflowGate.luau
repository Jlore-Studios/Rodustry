--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/OverflowGate.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none.

-- The conveyors' overflow gate: items pass straight instantly while ahead takes
-- them, else to the sides; inverted (an underflow gate) the sides come first. It
-- holds nothing and never updates.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local BuildingComp: any = require("../../../entities/comp/BuildingComp")
local DirectionalItemBuffer = require("../../DirectionalItemBuffer")
local Idle = require("../../../entities/Idle")
local Integer = require("../../../java/Integer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")

local f32 = Num.f32

local OverflowGate = setmetatable({}, Block)
OverflowGate.__index = OverflowGate

export type OverflowGate = any

function OverflowGate.construct(self: OverflowGate, name: string)
	Block.construct(self, name)
	self.speed = f32(1)
	self.invert = false

	self.hasItems = true
	self.underBullets = true
	self.update = false
	self.destructible = true
	self.group = BlockGroup.transportation
	self.instantTransfer = true
	self.unloadable = false
	self.canOverdrive = false
	self.itemCapacity = 0
	self.drawCached = true
	self.drawDynamic = false
end

function OverflowGate.new(name: string): OverflowGate
	local self = setmetatable({}, OverflowGate)
	OverflowGate.construct(self, name)
	return self
end

function OverflowGate.outputsItems(_self: OverflowGate): boolean
	return true
end

-- Java's OverflowGate.OverflowGateBuild.
local OverflowGateBuild = setmetatable({}, Building)
OverflowGateBuild.__index = OverflowGateBuild
OverflowGate.OverflowGateBuild = OverflowGateBuild
OverflowGate.buildClass = OverflowGateBuild

local ASK = { 2, 3, 1 }

local takesItem = BuildingComp.takesItem

-- relativeToEdge(source.tile), which is asked for once for each item that an unloader has. The gate itself keeps the last answer
-- (askedOf and what follows): in a table by gate the source, which leads back to the gate, would hold it for ever.
local function facing(self: any, source: any): number
	local from, tile, block = source.tile, self.tile, source.block
	if self.askedOf == source and self.askedFrom == from and self.askedAt == tile and self.askedBlock == block then
		return self.askedSide
	end
	local side = self:relativeToEdge(from)
	self.askedOf, self.askedFrom, self.askedAt, self.askedBlock, self.askedSide = source, from, tile, block, side
	return side
end

-- Those beside it, by direction, as BuildingComp keeps a building's neighbors: the building of its own team there, or false, and what
-- itemsWanted says of it.
local function sidesOf(self: any): { any }
	local sides: { any } = {}
	for turn = 0, 3 do
		local other = self:nearby(turn)
		local filter, most = false :: any, false
		-- one that went over to another team since is in proximity still
		if other == nil or other.team ~= self.team or not self.proximity:contains(other) then
			other = false
		else
			filter, most = BuildingComp.itemsWanted(other)
			if filter == nil then
				-- it takes nothing, ever
				other, filter = false, false
			end
		end
		sides[turn * 3 + 1], sides[turn * 3 + 2], sides[turn * 3 + 3] = other, filter, most
	end
	return BuildingComp.keepNear(self, "sides", sides)
end

-- Not in upstream, for one that offers it many items (UnloadFlow): by the item's slot, which of them it could ever take from `source`, or false
-- if any. It holds until whoever follows the gate is told (Idle.follow).
function OverflowGateBuild.passes(self: any, source: any): { boolean } | false
	local from, near = facing(self, source), self.near
	local sides: { any } = near and near.sides or sidesOf(self)
	local instant = source.block.instantTransfer
	local key = `passes {from} {instant}`
	local known = self.near[key]
	if known ~= nil then
		return known[1]
	end
	local passes: { boolean } | false = {}
	for turn = 1, 3 do
		local at = (from + turn) % 4 * 3 + 1
		local to, filter = sides[at], sides[at + 1]
		if from == -1 or not to or (instant and to.block.instantTransfer) then
			continue
		elseif not filter then
			passes = false
			break
		end
		for slot, takes in filter do
			(passes :: { boolean })[slot] = takes or (passes :: { boolean })[slot] or false
		end
	end
	return BuildingComp.keepNear(self, key, { passes })[1]
end

-- The one in that direction, if it takes the item, or nil.
local function open(self: any, sides: { any }, turn: number, instant: boolean, item: any, slot: number): any
	local at = turn % 4 * 3 + 1
	local to, filter = sides[at], sides[at + 1]
	return if to
			and not (instant and to.block.instantTransfer)
			and takesItem(self, to, filter, sides[at + 2], item, slot)
		then to
		else nil
end

function OverflowGateBuild.acceptItem(self: any, source: any, item: any): boolean
	-- What getTileTarget leads to always takes the item, and is its team's. It finds nobody if neither ahead nor a side does.
	local from = facing(self, source)
	if from == -1 then
		return false
	end
	local near = self.near
	local sides: { any } = near and near.sides or sidesOf(self)
	local slot = item.id + 1
	local instant = source.block.instantTransfer
	for turn = 1, 3 do
		-- ahead is (from + 2) % 4, and most often what takes it
		local at = (from + ASK[turn]) % 4 * 3 + 1
		local to, filter = sides[at], sides[at + 1]
		if
			to
			and not (filter and not filter[slot])
			and not (instant and to.block.instantTransfer)
			and takesItem(self, to, filter, sides[at + 2], item, slot)
		then
			return true
		end
	end
	return false
end
-- It takes what one of those around it does.
Idle.accepting(OverflowGateBuild, function(self: any, source: any, who: any, depth: number): boolean
	if depth >= 3 then
		return false
	end
	Idle.follow(self, who)
	local instant = source.block.instantTransfer
	for _, other in self.proximity.items do
		if
			other ~= source
			-- never three in a row
			and not (instant and other.block.instantTransfer)
			and not Idle.watchAccept(other, self, who, depth + 1)
		then
			return false
		end
	end
	return true
end)

function OverflowGateBuild.handleItem(self: any, source: any, item: any)
	local target = self:getTileTarget(item, source, true)

	if target ~= nil then
		target:handleItem(self, item)
	end
end

function OverflowGateBuild.getTileTarget(self: any, item: any, src: any, flip: boolean): any?
	local from = facing(self, src)
	if from == -1 then
		return nil
	end
	local near = self.near
	local sides: { any } = near and near.sides or sidesOf(self)
	local slot, fromInst = item.id + 1, src.block.instantTransfer
	local to = open(self, sides, from + 2, fromInst, item, slot)
	local canForward = to ~= nil
	local inv = self.block.invert == self.enabled

	if not canForward or inv then
		local a, b =
			open(self, sides, from + 3, fromInst, item, slot), open(self, sides, from + 1, fromInst, item, slot)
		local ac, bc = a ~= nil, b ~= nil

		if not ac and not bc then
			return if inv and canForward then to else nil
		end

		if ac and not bc then
			to = a
		elseif bc and not ac then
			to = b
		else
			to = if Integer.band(self.rotation, Integer.shl(1, from)) == 0 then a else b
			if flip then
				self.rotation = Integer.bxor(self.rotation, Integer.shl(1, from))
			end
		end
	end

	return to
end

function OverflowGateBuild.version(_self: any): number
	return 4
end

function OverflowGateBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)

	if revision == 1 then
		DirectionalItemBuffer.new(25):read(read)
	elseif revision == 3 then
		read:i()
	end

	self.items:clear()
end

-- Whether x is an OverflowGate: its class, or a superclass of its class, is OverflowGate.
function OverflowGate.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == OverflowGate then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return OverflowGate
