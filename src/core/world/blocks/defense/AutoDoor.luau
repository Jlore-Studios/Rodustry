--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/AutoDoor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering.

-- A wall that opens on its own when a grounded unit of its team comes near, and shuts when none is.
--
-- The translation: the statics rect (upstream's, unused in the class), units and groundCheck are
-- module fields, as statics are.
-- Partial (port/status.json), each missing path erroring "not yet ported": rendering (the building's
-- draw; the open region stays nil, as every block's regions do). The sound is nil, as every sound is.
local Building: any = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Fx = require("../../../content/Fx")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Rect = require("../../../arc/math/geom/Rect")
local Seq = require("../../../arc/struct/Seq")
local Vars = require("../../../Vars")
local Wall = require("./Wall")

local f32 = Num.f32

local AutoDoor = setmetatable({}, Wall)
AutoDoor.__index = AutoDoor

export type AutoDoor = any

AutoDoor.rect = Rect.new()
AutoDoor.units = Seq.new()
AutoDoor.groundCheck = function(u: any): boolean
	return u:isGrounded() and not u.type.allowLegStep
end

-- Upstream's inner class AutoDoorBuild, whose methods are below the block.
local AutoDoorBuild: any = setmetatable({}, Building)
AutoDoorBuild.__index = AutoDoorBuild
AutoDoor.AutoDoorBuild = AutoDoorBuild
AutoDoor.buildClass = AutoDoorBuild

function AutoDoor.construct(self: AutoDoor, name: string)
	Wall.construct(self, name)
	self.timerToggle = self.timers
	self.timers += 1

	self.checkInterval = 20
	self.openfx = Fx.dooropen
	self.closefx = Fx.doorclose
	self.doorSound = nil -- Sounds.door (sounds aren't ported)
	self.openRegion = nil
	self.triggerMargin = 12

	self.solid = false
	self.solidifes = true
	self.update = true
	self.teamPassable = true

	self.noUpdateDisabled = true
	self.drawDisabled = true
end

function AutoDoor.new(name: string): AutoDoor
	local self = setmetatable({}, AutoDoor)
	AutoDoor.construct(self, name)
	return self
end

-- Upstream's server remote (Call.autoDoorToggle): the tile's AutoDoorBuild takes the new open state. Sending it is
-- src/net's.
function AutoDoor.autoDoorToggle(tile: any, open: boolean)
	if tile == nil or not Building.instanceOf(tile.build, AutoDoorBuild) then
		return
	end
	tile.build:setOpen(open)
end

-- Upstream's inner class AutoDoorBuild, a Building's and not a WallBuild's subclass.
function AutoDoorBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.open = false
	--make sure it is staggered
	self.timerField:reset(block.timerToggle, Mathf.random(block.checkInterval))
end

function AutoDoorBuild.updateTile(self: any)
	local block = self.block
	if self:timer(block.timerToggle, block.checkInterval) and not (Vars :: any).net:client() then
		local units, rect = AutoDoor.units, AutoDoor.rect
		units:clear()
		self.team:data():tree():intersect(
			rect:setSize(f32(f32(block.size * Vars.tilesize) + f32(block.triggerMargin * 2))):setCenter(self.x, self.y),
			units
		)
		local shouldOpen = units:containsBoolf(AutoDoor.groundCheck)

		if self.open ~= shouldOpen then
			AutoDoor.autoDoorToggle(self.tile, shouldOpen)
		end
	end
end

function AutoDoorBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.enabled then
		return if self.open then 1 else 0
	end
	return Building.sense(self, sensor)
end

function AutoDoorBuild.setOpen(self: any, open: boolean)
	local block = self.block
	self.open = open
	local pathfinder = (Vars :: any).pathfinder
	pathfinder:updateTile(self.tile)
	if self.wasVisible then
		local fx = if not open then block.closefx else block.openfx
		fx:at(self, block.size)
		if block.doorSound ~= nil then
			block.doorSound:at(self)
		end
	end
	self:recache()
end

function AutoDoorBuild.draw(self: any)
	Draw.rect(if self.open then self.block.openRegion else self.block.region, self.x, self.y)
end

function AutoDoorBuild.checkSolid(self: any): boolean
	return not self.open
end

function AutoDoorBuild.write(self: any, write: any)
	Building.write(self, write)
	write:bool(self.open)
end

function AutoDoorBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.open = read:bool()
end

-- Whether x is an AutoDoor: its class, or a superclass of its class, is AutoDoor.
function AutoDoor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == AutoDoor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return AutoDoor
