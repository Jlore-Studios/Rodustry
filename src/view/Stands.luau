--!strict
-- Rodustry: original file (GPL-3.0).
-- What buildings drew, kept from one frame to the next, as Pictures has it for units. A building doesn't move, so what it draws is the
-- same until something changes that its drawing reads. BlockRenderer.drawBlocks asks before it has a building draw itself:
--
--   stands:again(list, build)    whether the list has what it drew last once more. If not, it draws itself, and then:
--   stands:take(list)            what it drew is a picture from now on, if it was made of the same twice
--
-- What a building's drawing reads is its *stamp*: a list of values that a Way writes for its kind of block, each held to what was there. It lies in
-- the building's field `pictured` with the pictures, so that nothing of a world is held by a module. A kind of block without a Way
-- draws itself as ever. There is one for:
--
--   turrets          (DrawTurret) its place, its turn, recoil, heat, liquid, and what its parts go by. Parts that go by the clock aren't kept
--   power nodes      where its lasers go. Their color, which pulses, is given to them each time
--
-- Nothing is kept under light, since drawing tells the lights where they are.
--
-- tests/view/Stands.spec.luau draws every block of the content both ways. Whatever a kind's drawing comes to read has to be in its Way,
-- or that spec fails.
local Block = require("../core/world/Block") :: any
local Core = require("../core/arc/Core") :: any
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local DrawPart = require("../core/entities/part/DrawPart") :: any
local DrawTurret = require("../core/world/draw/DrawTurret") :: any
local Lod = require("../core/graphics/Lod") :: any
local Pictures = require("./Pictures") :: any
local PowerNode = require("../core/world/blocks/power/PowerNode") :: any
local RegionPart = require("../core/entities/part/RegionPart") :: any
local Renderer = require("../core/core/Renderer") :: any
local Team = require("../core/game/Team") :: any
local Time = require("../core/arc/util/Time") :: any
local Turret = require("../core/world/blocks/defense/turrets/Turret") :: any
local Vars = require("../core/Vars") :: any

local writef32, readu8 = buffer.writef32, buffer.readu8

local Stands = {}
Stands.__index = Stands

type Kept = {
	by: any,
	epoch: number,
	-- What it was made of, and how many of those there are.
	stamp: { any },
	count: number,
	pictures: { any }?,
}

-- How a kind of block is kept: write puts what its drawing reads into the stamp, and says whether all of it was there. dye is for a color
-- that changes in each frame, which it sets as the drawing would.
type Way = { write: (kept: Kept, build: any) -> boolean, dye: ((build: any) -> ())? }

-- For a kind that isn't kept.
local NONE: Way = {
	write = function(): boolean
		return false
	end,
}

export type Stands = typeof(setmetatable(
	{} :: {
		atlas: any,
		scale: number,
		epoch: number,
		ways: { [any]: Way },
		-- The building that draws itself now to be kept, and how many requests the list had before.
		build: any,
		requests: number,
	},
	Stands
))

-- DrawList's: a record's bytes, where a sprite has its color, and where a quad has those of its corners.
local STRIDE, COLOR, CORNER = 92, 12, 20

function Stands.new(): Stands
	return setmetatable({ atlas = nil, scale = 0, epoch = 0, ways = {}, build = nil, requests = 0 } :: any, Stands)
end

local function turretWay(kept: Kept, build: any): boolean
	local block, stamp = build.block, kept.stamp
	local drawer, recoil = block.drawer, build.recoilOffset
	local turn, heat = build.rotationField, build.heat
	local same = stamp[1] == build.x
		and stamp[2] == build.y
		and stamp[3] == turn
		and stamp[4] == recoil.x
		and stamp[5] == recoil.y
		and stamp[6] == heat
	if not same then
		stamp[1], stamp[2], stamp[3], stamp[4], stamp[5], stamp[6] = build.x, build.y, turn, recoil.x, recoil.y, heat
	end
	local n = 6
	if drawer.liquid ~= nil and drawer.liquid:found() then
		local liquid = drawer.liquidDraw or build.liquids:current()
		local amount = build.liquids:get(liquid)
		if stamp[7] ~= liquid or stamp[8] ~= amount then
			stamp[7], stamp[8], same = liquid, amount, false
		end
		n = 8
	end
	if drawer.parts.size > 0 or drawer.ammoParts.size > 0 then
		local warmup, progress, back, charge = build:warmup(), build:progress(), build.curRecoil, build.charge
		local ammo = if drawer.ammoParts.size > 0 then build:getAmmoContent() or false else false
		if
			stamp[n + 1] ~= warmup
			or stamp[n + 2] ~= progress
			or stamp[n + 3] ~= back
			or stamp[n + 4] ~= charge
			or stamp[n + 5] ~= ammo
		then
			stamp[n + 1], stamp[n + 2], stamp[n + 3], stamp[n + 4] = warmup, progress, back, charge
			stamp[n + 5], same = ammo, false
		end
		n += 5
		local backs = build.curRecoils
		if backs ~= nil then
			for i = 1, #backs do
				if stamp[n + i] ~= backs[i] then
					stamp[n + i], same = backs[i], false
				end
			end
			n += #backs
		end
	end
	if kept.count ~= n then
		kept.count, same = n, false
	end
	return same
end

local function nodeWay(kept: Kept, build: any): boolean
	local block, stamp = build.block, kept.stamp
	local opacity, n, same = Renderer.laserOpacity, 5, true
	local shows = opacity > 0.000001 and not build:isPayload() and build.team ~= Team.derelict
	if
		stamp[1] ~= build.x
		or stamp[2] ~= build.y
		or stamp[3] ~= (if shows then opacity else 0)
		or stamp[4] ~= Lod.alpha1
		or stamp[5] ~= Lod.alpha2
	then
		stamp[1], stamp[2], stamp[3] = build.x, build.y, if shows then opacity else 0
		stamp[4], stamp[5], same = Lod.alpha1, Lod.alpha2, false
	end
	if shows then
		local links, world = build.power.links, Vars.world
		for i = 0, links.size - 1 do
			local link = world:build(links:get(i))
			if not block:linkValid(build, link) or (PowerNode.instanceOf(link.block) and link.id >= build.id) then
				continue
			end
			if stamp[n + 1] ~= link.x or stamp[n + 2] ~= link.y or stamp[n + 3] ~= link.block.size then
				stamp[n + 1], stamp[n + 2], stamp[n + 3], same = link.x, link.y, link.block.size, false
			end
			n += 3
		end
	end
	if kept.count ~= n then
		kept.count, same = n, false
	end
	return same
end

local function nodeDye(build: any)
	build.block:setupColor(build.power.graph:getSatisfaction())
end

-- Whether what a part goes by is the same at any time.
local function timeless(progress: any): boolean
	local params, was = DrawPart.PartParams.new():set(0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0, 0, 0), Time.time
	local first, same = progress(params), true
	for _, later in { 1.3, 7.7, 101.9, 1003.1 } do
		Time.time = was + later
		same = same and progress(params) == first
	end
	Time.time = was
	return same
end

local function plainParts(parts: any): boolean
	for _, part in parts do
		if
			getmetatable(part) ~= RegionPart
			or rawget(part, "draw") ~= nil
			or not (timeless(part.progress) and timeless(part.growProgress) and timeless(part.heatProgress))
			or not plainParts(part.children)
		then
			return false
		end
		for _, move in part.moves do
			if not timeless(move.progress) then
				return false
			end
		end
	end
	return true
end

local function wayOf(block: any, build: any): Way
	if block.drawBase ~= Block.drawBase then
		return NONE
	end
	if build.draw == PowerNode.PowerNodeBuild.draw then
		return if block.drawLaser == PowerNode.drawLaser and block.setupColor == PowerNode.setupColor
			then { write = nodeWay, dye = nodeDye }
			else NONE
	end
	local drawer = block.drawer
	if
		build.draw ~= Turret.TurretBuild.draw
		or build.drawrot ~= Turret.TurretBuild.drawrot
		or drawer == nil
		or getmetatable(drawer) ~= DrawTurret
		or rawget(drawer, "draw") ~= nil
		or not plainParts(drawer.parts)
	then
		return NONE
	end
	for _, parts in drawer.ammoParts:values() do
		if not plainParts(parts) then
			return NONE
		end
	end
	return { write = turretWay }
end

local bits = buffer.create(4)

-- Gives all of the pictures a color. Each keeps its alpha, which is of the stamp.
local function dye(pictures: { any }, color: number)
	writef32(bits, 0, color)
	local red, green, blue = readu8(bits, 0), readu8(bits, 1), readu8(bits, 2)
	for _, picture in pictures do
		local data = picture.data
		if
			picture.count == 0
			or (
				readu8(data, picture.dyed) == red
				and readu8(data, picture.dyed + 1) == green
				and readu8(data, picture.dyed + 2) == blue
			)
		then
			continue
		end
		for n = 0, picture.count - 1 do
			local at = n * STRIDE
			local first, last, step = at + COLOR, at + COLOR, CORNER
			if picture:kind(n) == picture.QUAD then
				first, last = at + CORNER, at + CORNER * 4
			end
			for to = first, last, step do
				buffer.writeu8(data, to, red)
				buffer.writeu8(data, to + 1, green)
				buffer.writeu8(data, to + 2, blue)
			end
		end
		picture.tone += 1
	end
end

function Stands.again(self: Stands, list: any, build: any): boolean
	self.build = nil
	local block = build.block
	local way = self.ways[block]
	if way == nil then
		way = wayOf(block, build)
		self.ways[block] = way
	end
	if way == NONE or not list.sort or list.flushing or Vars.state.rules.lighting or rawget(build, "draw") ~= nil then
		build.pictured = nil
		return false
	end
	if self.atlas ~= Core.atlas or self.scale ~= Draw.sclField then
		-- Other sprites: nothing that was kept is right.
		self.atlas, self.scale = Core.atlas, Draw.sclField
		self.epoch += 1
	end
	local kept: Kept = build.pictured
	if kept == nil or kept.by ~= self then
		kept = { by = self, epoch = 0, stamp = {}, count = 0, pictures = nil }
		build.pictured = kept
	end
	local same = way.write(kept, build) and kept.epoch == self.epoch
	if not same then
		kept.epoch, kept.pictures = self.epoch, nil
		return false
	end
	local pictures = kept.pictures
	if pictures == nil then
		self.build, self.requests = build, list.numRequests
		return false
	end
	if way.dye ~= nil and #pictures > 0 then
		way.dye(build)
		dye(pictures, list.colorPacked)
		Draw.reset()
	end
	for _, picture in pictures do
		list:again(picture, build.x, build.y, 0)
	end
	return true
end

function Stands.take(self: Stands, list: any)
	local build = self.build
	if build == nil then
		return
	end
	self.build = nil
	local pictures = Pictures.gather(list, self.requests + 1, list.numRequests, build.x, build.y, 0)
	if pictures == nil then
		return
	end
	for _, picture in pictures do
		-- What stands still costs Roblox nothing, so its sprites are parts of their own.
		picture.loose = true
		picture.dyed = if picture:kind(0) == picture.QUAD then CORNER else COLOR
	end
	build.pictured.pictures = pictures
end

return Stands
