--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/units/BuildPlan.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: one constructor for upstream's four; pointConfig is one function.

-- A block to place or remove: a player's or a unit's build queue holds them, and so does a schematic's preview.
--
-- The translation:
--   - The constructors are new(x, y, rotation, block, config?) for a place plan, new(x, y) for a remove plan (its block
--     is the one in the world) and new() for an empty one.
--   - pointConfig(block, config, cons), Java's static, and plan:pointConfig(cons) are one function, told apart by how
--     many arguments it gets. A Point2[] is a Luau array of Point2s; a transformed one is a new array, as Java's is.
local Idle = require("../Idle")
local JavaArray = require("../../java/JavaArray")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Point2 = require("../../arc/math/geom/Point2")
local Position = require("../../arc/math/geom/Position")

local f32 = Num.f32

local BuildPlan = {}
BuildPlan.__index = BuildPlan

export type BuildPlan = any

BuildPlan.angleTo = Position.angleTo
BuildPlan.dst2 = Position.dst2
BuildPlan.dst = Position.dst
BuildPlan.within = Position.within

local varsModule: any = nil
-- Vars, Build, Blocks and Team, on first use: the content and the world load modules that use plans.
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../../Vars")
	end
	return varsModule
end

function BuildPlan.construct(self: BuildPlan, x: number?, y: number?, rotation: number?, block: any, config: any)
	-- Position and rotation of this plan.
	self.x = 0
	self.y = 0
	self.rotation = 0
	-- Block being placed. If null, this is a breaking plan.
	self.block = nil
	-- Whether this is a break plan.
	self.breaking = false
	-- Config int. Not used unless hasConfig is true.
	self.config = nil

	-- Last progress.
	self.progress = 0
	-- Whether construction has started for this plan.
	self.initialized = false
	self.stuck = false
	self.cachedValid = false
	-- If true, this plan is in the world. If false, it is being rendered in a schematic.
	self.worldContext = true

	-- Visual scale. Used only for rendering.
	self.animScale = 0

	if x == nil then
		return
	end
	if rotation ~= nil then
		self:set(x, y, rotation, block)
		self.config = config
	else
		self.x = x
		self.y = y
		self.rotation = -1
		self.block = vars().world:tile(x, y):block()
		self.breaking = true
	end
end

function BuildPlan.new(x: number?, y: number?, rotation: number?, block: any, config: any): BuildPlan
	local self = setmetatable({}, BuildPlan)
	BuildPlan.construct(self, x, y, rotation, block, config)
	return self
end

local buildModule: any = nil

function BuildPlan.placeable(self: BuildPlan, team: any): boolean
	if buildModule == nil then
		buildModule = (require :: any)("../../world/Build")
	end
	return buildModule.validPlace(self.block, team, self.x, self.y, self.rotation)
end

function BuildPlan.isRotation(self: BuildPlan, team: any): boolean
	if self.breaking then
		return false
	end
	local tile = self:tile()
	if tile ~= nil and tile.build ~= nil then
		Idle.settled(tile.build)
	end
	return tile ~= nil
		and tile:team() == team
		and tile:block() == self.block
		and tile.build ~= nil
		and tile.build.rotation ~= self.rotation
end

function BuildPlan.isDerelictRepair(self: BuildPlan): boolean
	if self.breaking or not vars().state.rules.derelictRepair then
		return false
	end
	local tile = self:tile()
	return tile ~= nil
		and tile:team() == (require :: any)("../../game/Team").derelict
		and tile:block() == self.block
		and tile.build ~= nil
end

function BuildPlan.samePos(self: BuildPlan, other: BuildPlan): boolean
	return self.x == other.x and self.y == other.y
end

local function isPoint(x: any): boolean
	return type(x) == "table" and getmetatable(x) == Point2
end

-- pointConfig(block, config, cons) transforms the internal position of the config using the function, and returns the
-- result. plan:pointConfig(cons) transforms the plan's own.
function BuildPlan.pointConfig(a: any, b: any, c: ((any) -> ())?): any
	if c == nil then
		a.config = BuildPlan.pointConfig(a.block, a.config, b)
		return nil
	end
	local block, config, cons = a, b, c
	if isPoint(config) then
		config = config:cpy()
		cons(config)
	elseif
		type(config) == "table"
		and ((getmetatable(config) == nil and next(config) == nil) or JavaArray.kind(config) == "Point2")
	then
		local result = table.create(#config)
		for i, p in ipairs(config) do
			result[i] = p:cpy()
			cons(result[i])
		end
		config = JavaArray.of("Point2", result)
	elseif block ~= nil then
		config = block:pointConfig(config, cons)
	end
	return config
end

function BuildPlan.copy(self: BuildPlan): BuildPlan
	local copy = BuildPlan.new()
	copy.x = self.x
	copy.y = self.y
	copy.rotation = self.rotation
	copy.block = self.block
	copy.breaking = self.breaking
	copy.config = self.config
	copy.progress = self.progress
	copy.initialized = self.initialized
	copy.animScale = self.animScale
	return copy
end

function BuildPlan.bounds(self: BuildPlan, rect: any): any
	if self.breaking then
		return rect:set(-100, -100, 0, 0)
	else
		return self.block:bounds(self.x, self.y, rect)
	end
end

function BuildPlan.set(self: BuildPlan, x: number, y: number, rotation: number, block: any): BuildPlan
	self.x = x
	self.y = y
	if block ~= nil then
		self.rotation = block:planRotation(rotation)
	end
	self.block = block
	self.breaking = false
	return self
end

function BuildPlan.drawx(self: BuildPlan): number
	return f32(self.x * vars().tilesize + (if self.block == nil then 0 else self.block.offset))
end

function BuildPlan.drawy(self: BuildPlan): number
	return f32(self.y * vars().tilesize + (if self.block == nil then 0 else self.block.offset))
end

function BuildPlan.isDone(self: BuildPlan): boolean
	local tile = vars().world:tile(self.x, self.y)
	if tile == nil then
		return true
	end
	local tblock = tile:block()
	if self.breaking then
		return tblock == (require :: any)("../../content/Blocks").air or tblock == tile:floor()
	else
		if tile.build ~= nil then
			Idle.settled(tile.build)
		end
		return tblock == self.block and (tile.build == nil or tile.build.rotation == self.rotation)
	end
end

function BuildPlan.tile(self: BuildPlan): any?
	return vars().world:tile(self.x, self.y)
end

function BuildPlan.build(self: BuildPlan): any?
	return vars().world:build(self.x, self.y)
end

function BuildPlan.hitbox(self: BuildPlan, out: any)
	local tilesize = vars().tilesize
	local block = self.block
	if block ~= nil then
		out:setCentered(
			f32(self.x * tilesize + block.offset),
			f32(self.y * tilesize + block.offset),
			block.size * tilesize
		)
	else
		out:setCentered(self.x * tilesize, self.y * tilesize, tilesize)
	end
end

function BuildPlan.getX(self: BuildPlan): number
	return self:drawx()
end

function BuildPlan.getY(self: BuildPlan): number
	return self:drawy()
end

function BuildPlan.toString(self: BuildPlan): string
	return "BuildPlan{"
		.. `x={self.x}, y={self.y}, rotation={self.rotation}, block={Obj.toString(self.block)}`
		.. `, breaking={self.breaking}, progress={Num.floatToString(self.progress)}, initialized={self.initialized}`
		.. `, config={Obj.toString(self.config)}\}`
end

return BuildPlan
