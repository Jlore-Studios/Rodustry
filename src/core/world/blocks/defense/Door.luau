--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/Door.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering and the cursor.

-- A wall a tap opens or shuts: solid only while shut (checkSolid), and chained to its neighbouring
-- doors, so one tap moves them all.
--
-- The translation: Boolean.class, the config key, is Block.BOOLEAN (Block's header). The statics rect
-- (upstream's, unused in the class) and doorQueue are module fields, as statics are.
-- Partial (port/status.json), each missing path erroring "not yet ported": rendering (the building's
-- draw; the open region stays nil, as every block's regions do) and UI (getCursor). The sound is nil, as every sound is.
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Fx = require("../../../content/Fx")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
local Queue = require("../../../arc/struct/Queue")
local Rect = require("../../../arc/math/geom/Rect")
local Seq = require("../../../arc/struct/Seq")
local Vars = require("../../../Vars")
local Wall = require("./Wall")

local Door = setmetatable({}, Wall)
Door.__index = Door

export type Door = any

Door.rect = Rect.new()
Door.doorQueue = Queue.new()

local function notPorted(what: string): never
	error(`Door: not yet ported ({what})`, 3)
end

-- Units is the bullets lane's, and required on first use.
local function units(): any
	return (require :: any)("../../../entities/Units")
end

-- Upstream's inner class DoorBuild, whose methods are below the block.
local DoorBuild: any = setmetatable({}, Building)
DoorBuild.__index = DoorBuild
Door.DoorBuild = DoorBuild
Door.buildClass = DoorBuild

function Door.construct(self: Door, name: string)
	Wall.construct(self, name)
	self.timerToggle = self.timers
	self.timers += 1
	self.openfx = Fx.dooropen
	self.closefx = Fx.doorclose
	self.doorSound = nil -- Sounds.door (sounds aren't ported)
	self.chainEffect = false
	self.openRegion = nil

	self.solid = false
	self.solidifes = true
	self.consumesTap = true

	self:config(Block.BOOLEAN, function(base: any, open: boolean)
		local world: any = Vars.world
		if not world:isGenerating() then
			if self.doorSound ~= nil then
				self.doorSound:at(base)
			end
			base:effect()
		end

		local doorQueue = Door.doorQueue
		doorQueue:clear()
		doorQueue:add(base)

		for _, entity in if base.chained:isEmpty() then doorQueue else base.chained do
			--skip doors with things in them
			if (units().anyEntities(entity.tile) and not open) or entity.open == open then
				continue
			end

			if self.chainEffect then
				entity:effect()
			end
			entity.open = open
			entity:recache()
			if not world:isGenerating() then
				(Vars :: any).pathfinder:updateTile(entity.tile)
			end
		end
	end)
end

function Door.new(name: string): Door
	local self = setmetatable({}, Door)
	Door.construct(self, name)
	return self
end

function Door.getPlanRegion(self: Door, plan: any, _list: any): any
	return if plan.config == true then self.openRegion else self.region
end

-- Upstream's inner class DoorBuild, a Building's and not a WallBuild's subclass.
function DoorBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.open = false
	self.chained = Seq.new()
end

function DoorBuild.onProximityAdded(self: any)
	Building.onProximityAdded(self)
	self:updateChained()
end

function DoorBuild.onProximityRemoved(self: any)
	Building.onProximityRemoved(self)

	for _, b in self.proximity do
		if Building.instanceOf(b, DoorBuild) then
			b:updateChained()
		end
	end
end

function DoorBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.enabled then
		return if self.open then 1 else 0
	end
	return Building.sense(self, sensor)
end

function DoorBuild.control(self: any, type_: any, p1: number, _p2: number, _p3: number, _p4: number)
	if type_ == LAccess.enabled then
		local shouldOpen = not Mathf.zero(p1)

		if
			(Vars :: any).net:client()
			or self.open == shouldOpen
			or (units().anyEntities(self.tile) and not shouldOpen)
			or not self:origin():timer(self.block.timerToggle, 80)
		then
			return
		end

		self:configureAny(shouldOpen)
	end
end

function DoorBuild.origin(self: any): any
	return if self.chained:isEmpty() then self else self.chained:first()
end

function DoorBuild.effect(self: any)
	local block = self.block
	local fx = if self.open then block.closefx else block.openfx
	fx:at(self, block.size)
end

function DoorBuild.updateChained(self: any)
	local doorQueue = Door.doorQueue
	self.chained = Seq.new()
	doorQueue:clear()
	doorQueue:add(self)

	while not doorQueue:isEmpty() do
		local next_ = doorQueue:removeLast()
		self.chained:add(next_)

		for _, b in next_.proximity do
			if Building.instanceOf(b, DoorBuild) and b.chained ~= self.chained then
				b.chained = self.chained
				doorQueue:addFirst(b)
			end
		end
	end
end

function DoorBuild.draw(self: any)
	Draw.rect(if self.open then self.block.openRegion else self.block.region, self.x, self.y)
end

function DoorBuild.getCursor(_self: any): any
	return notPorted("UI")
end

function DoorBuild.checkSolid(self: any): boolean
	return not self.open
end

function DoorBuild.tapped(self: any)
	if (units().anyEntities(self.tile) and self.open) or not self:origin():timer(self.block.timerToggle, 60) then
		return
	end

	self:configure(not self.open)
end

function DoorBuild.config(self: any): any
	return self.open
end

function DoorBuild.write(self: any, write: any)
	Building.write(self, write)
	write:bool(self.open)
end

function DoorBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.open = read:bool()
end

-- Whether x is a Door: its class, or a superclass of its class, is Door.
function Door.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Door then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Door
