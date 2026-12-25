--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/async/AvoidanceProcess.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: end() is end_(); each int[] of the world's size is a buffer of i32.

-- Marks the tiles ground units stand on, so that others' flow fields go around them. A tile holds the largest
-- Integer.MAX_VALUE - id of the units on it, or 0.
--
-- getAvoidance() returns nil or a buffer of i32, one for each tile at x + y * width.
local AsyncProcess = require("./AsyncProcess")
local IntSeq = require("../arc/struct/IntSeq")
local Mathf = require("../arc/math/Mathf")
local PhysicsProcess = require("./PhysicsProcess")
local Point2 = require("../arc/math/geom/Point2")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local MAX_VALUE = 2147483647
-- Vars.tilesize
local tilesize = 8

local AvoidanceProcess = {}
AvoidanceProcess.__index = AvoidanceProcess

-- cached world size
local wwidth, wheight = 0, 0

type Fields = {
	buffer1: buffer?,
	buffer2: buffer?,
	swap: boolean,
	requests: IntSeq.IntSeq,
	avoidance: buffer?,
	modified: boolean,
	active: boolean,
}

export type AvoidanceProcess = typeof(setmetatable({} :: Fields, AvoidanceProcess))

AvoidanceProcess.end_ = AsyncProcess.end_

-- Float.floatToRawIntBits and Float.intBitsToFloat.
local scratch = buffer.create(4)

local function toBits(value: number): number
	buffer.writef32(scratch, 0, value)
	return buffer.readi32(scratch, 0)
end

local function fromBits(bits: number): number
	buffer.writei32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

local varsModule: any = nil
local function vars(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule
end

function AvoidanceProcess.new(): AvoidanceProcess
	return setmetatable(
		{
			buffer1 = nil,
			buffer2 = nil,
			swap = false,
			requests = IntSeq.new(),
			avoidance = nil,
			modified = false,
			active = false,
		} :: Fields,
		AvoidanceProcess
	)
end

function AvoidanceProcess.getAvoidance(self: AvoidanceProcess): buffer?
	if not self.active then
		-- lazily initialize and begin processing after this first request
		self.buffer1 = buffer.create(wwidth * wheight * 4)
		self.buffer2 = buffer.create(wwidth * wheight * 4)
		self.active = true
	end
	return self.avoidance
end

function AvoidanceProcess.init(_self: AvoidanceProcess)
	local world = vars().world
	wwidth = world:width()
	wheight = world:height()
end

function AvoidanceProcess.reset(self: AvoidanceProcess)
	self.buffer1 = nil
	self.buffer2 = nil
	self.avoidance = nil
	self.swap = false
	self.modified = false
	self.active = false
	self.requests:clear()
end

function AvoidanceProcess.begin(self: AvoidanceProcess)
	if not self.active then
		return
	end

	local Vars = vars()
	local requests = self.requests
	requests:clear()
	self.avoidance = if not self.swap then self.buffer1 else self.buffer2

	for _, team in Vars.state.teams.present do
		-- only do avoidance if it's relevant to the team
		if team.team:isAI() and not team.team:rules().rtsAi then
			for _, unit in team.units do
				if unit:collisionLayer() == PhysicsProcess.layerGround then
					-- scaling is oversized 2x because units need to avoid things that are at their origin tile
					local scaling = 2
					local radius = f32(f32(f32(unit.hitSize * Vars.unitCollisionRadiusScale) / tilesize) * scaling)
					requests:add(Point2.pack(unit:tileX(), unit:tileY()))
					requests:add(toBits(radius))
					requests:add(unit.id)
				end
			end
		end
	end
end

-- By a unit's radius in tiles: the tiles around it, dx and dy after each other. Units have some thirty sizes.
local discs: { [number]: { number } } = {}

local function discOf(rad: number): { number }
	local disc = {}
	local rad2 = f32(rad * rad)
	local r = Mathf.clampInt(1, Mathf.ceil(rad), 20)
	for dx = -r, r do
		for dy = -r, r do
			if dx * dx + dy * dy <= rad2 then
				table.insert(disc, dx)
				table.insert(disc, dy)
			end
		end
	end
	discs[rad] = disc
	return disc
end

function AvoidanceProcess.process(self: AvoidanceProcess)
	-- double buffering; one buffer is always valid (not being updated)
	local target = if self.swap then self.buffer1 else self.buffer2
	self.swap = not self.swap

	if target == nil then
		return
	end

	-- technically, this is wrong, and will lead to flickering avoidance when all units are gone, but this doesn't matter
	-- because it's not being queried either way
	if self.modified then
		buffer.fill(target, 0, 0)
	end

	local requests = self.requests
	self.modified = requests.size > 0

	local total = requests.size
	local items = requests.items
	for i = 0, total - 1, 3 do
		local point, id = items[i + 1], items[i + 3]
		local rx, ry = Point2.x(point), Point2.y(point)
		local rad = fromBits(items[i + 2])
		local mark = MAX_VALUE - id
		local disc = discs[rad] or discOf(rad)
		for k = 1, #disc, 2 do
			local x, y = disc[k] + rx, disc[k + 1] + ry
			if x >= 0 and y >= 0 and x < wwidth and y < wheight then
				local at = (x + y * wwidth) * 4
				if mark > buffer.readi32(target, at) then
					buffer.writei32(target, at, mark)
				end
			end
		end
	end
end

function AvoidanceProcess.shouldProcess(self: AvoidanceProcess): boolean
	return self.active
end

return AvoidanceProcess
