--!strict
-- Rodustry: original file (GPL-3.0).
-- The lasers of power nodes, kept from one picture to the next, as Pictures has it for units. A large base has over 100 in view, and
-- upstream works out each in every frame: whether its link still holds, where its ends are, three sprites and a light. But nodes stand,
-- and their lasers with them. What changes is their color, which pulses a little. PowerNodeBuild.draw asks before it draws them:
--
--   lasers:again(list, build)    whether the list has them once more. If not, the node draws them, and then:
--   lasers:take(list)            what it drew is a picture from now on, if it was the same twice
--
-- What a node's lasers go by is its *stamp*, which again() holds to what is there: where the node and what it leads to are, by their
-- numbers and teams, and how clear lasers are now. It lies in the node's field `lasers` with the picture, so that nothing of a world is held
-- by a module, and has numbers only, so that no building keeps another.
--
-- Their color goes by how much of its power a network has, and pulses. Each node looks at it in every other picture, and gives it to its
-- sprites once some part of it is STEP of 255 off: less can't be seen, and most of what lasers cost was telling Roblox of it.
--
-- tests/view/Lasers.spec.luau draws nodes both ways.
local Core = require("../core/arc/Core") :: any
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local Lod = require("../core/graphics/Lod") :: any
local Pictures = require("./Pictures") :: any
local PowerNode = require("../core/world/blocks/power/PowerNode") :: any
local Renderer = require("../core/core/Renderer") :: any
local Vars = require("../core/Vars") :: any

local readu8, writeu8, writef32 = buffer.readu8, buffer.writeu8, buffer.writef32

local Lasers = {}
Lasers.__index = Lasers

-- How far a color may be off, of 255.
local STEP = 6
-- DrawList's: a record's bytes, where a sprite has its color, and where a quad has those of its corners.
local STRIDE, COLOR, CORNER = 92, 12, 20
-- What a stamp has of the node, and of each link.
local OWN, EACH = 7, 5

type Kept = {
	by: any,
	epoch: number,
	stamp: { number },
	-- How many numbers of the stamp count.
	count: number,
	pictures: { any }?,
	-- What lights it gave the renderer, if there is light (LightRenderer.lights).
	lights: { any },
	-- The color that its pictures have.
	red: number,
	green: number,
	blue: number,
}

export type Lasers = typeof(setmetatable(
	{} :: {
		atlas: any,
		scale: number,
		epoch: number,
		-- The node that draws itself now to be kept, and how many requests and lights there were before.
		build: any,
		requests: number,
		lit: number,
		picture: number,
		last: number,
	},
	Lasers
))

function Lasers.new(): Lasers
	return setmetatable(
		{ atlas = nil, scale = 0, epoch = 0, build = nil, requests = 0, lit = 0, picture = 0, last = -1 } :: any,
		Lasers
	)
end

-- Writes what a node's lasers go by into its stamp. Whether all of it was there.
local function stamped(kept: Kept, build: any, lit: boolean): boolean
	local stamp, world, links = kept.stamp, Vars.world, build.power.links
	local x, y, team, opacity = build.x, build.y, build.team.id, Renderer.laserOpacity
	local near, far, light = Lod.alpha1, Lod.alpha2, if lit then 1 else 0
	local same = stamp[1] == x
		and stamp[2] == y
		and stamp[3] == team
		and stamp[4] == opacity
		and stamp[5] == near
		and stamp[6] == far
		and stamp[7] == light
	if not same then
		stamp[1], stamp[2], stamp[3], stamp[4], stamp[5], stamp[6], stamp[7] = x, y, team, opacity, near, far, light
	end
	local n, items = OWN, links.items
	for i = 1, links.size do
		local pos = items[i]
		local link = world:build(pos)
		local id, linkX, linkY, linkTeam = -1, 0, 0, -1
		if link ~= nil then
			id, linkX, linkY, linkTeam = link.id, link.x, link.y, link.team.id
		end
		if
			stamp[n + 1] ~= pos
			or stamp[n + 2] ~= id
			or stamp[n + 3] ~= linkX
			or stamp[n + 4] ~= linkY
			or stamp[n + 5] ~= linkTeam
		then
			stamp[n + 1], stamp[n + 2], stamp[n + 3], stamp[n + 4], stamp[n + 5] = pos, id, linkX, linkY, linkTeam
			same = false
		end
		n += EACH
	end
	if kept.count ~= n then
		kept.count, same = n, false
	end
	return same
end

local bits = buffer.create(4)

local function far(a: number, b: number): boolean
	return a - b >= STEP or b - a >= STEP
end

-- Gives a node's pictures the color that it would draw them in now, if they are off. Each sprite keeps its alpha, which is of the stamp.
local function dye(kept: Kept, build: any, list: any)
	build.block:setupColor(build.power.graph:getSatisfaction())
	writef32(bits, 0, list.colorPacked)
	Draw.reset()
	local red, green, blue = readu8(bits, 0), readu8(bits, 1), readu8(bits, 2)
	if not (far(red, kept.red) or far(green, kept.green) or far(blue, kept.blue)) then
		return
	end
	kept.red, kept.green, kept.blue = red, green, blue
	for _, picture in kept.pictures :: { any } do
		local data = picture.data
		for at = 0, (picture.count - 1) * STRIDE, STRIDE do
			local first, last = at + COLOR, at + COLOR
			if readu8(data, at) == picture.QUAD then
				first, last = at + CORNER, at + CORNER * 4
			end
			for to = first, last, CORNER do
				writeu8(data, to, red)
				writeu8(data, to + 1, green)
				writeu8(data, to + 2, blue)
			end
		end
		picture.tone += 1
	end
end

function Lasers.again(self: Lasers, list: any, build: any): boolean
	self.build = nil
	local block = build.block
	if
		not list.sort
		or list.flushing
		or block.drawLaser ~= PowerNode.drawLaser
		or block.setupColor ~= PowerNode.setupColor
	then
		build.lasers = nil
		return false
	end
	if self.atlas ~= Core.atlas or self.scale ~= Draw.sclField then
		-- Other sprites: nothing that was kept is right.
		self.atlas, self.scale = Core.atlas, Draw.sclField
		self.epoch += 1
	end
	local kept: Kept = build.lasers
	if kept == nil or kept.by ~= self then
		kept = {
			by = self,
			epoch = 0,
			stamp = {},
			count = 0,
			pictures = nil,
			lights = {},
			red = 0,
			green = 0,
			blue = 0,
		}
		build.lasers = kept
	end
	local lights = Vars.renderer.lights
	local lit = lights ~= nil and lights:enabled()
	local same = stamped(kept, build, lit) and kept.epoch == self.epoch
	if not same then
		kept.epoch, kept.pictures = self.epoch, nil
		return false
	end
	local pictures = kept.pictures
	if pictures == nil then
		self.build, self.requests = build, list.numRequests
		self.lit = if lit then lights.lights.size else 0
		return false
	end
	local frame = Core.graphics:getFrameId()
	if frame ~= self.last then
		self.last = frame
		self.picture += 1
	end
	if #pictures > 0 and (self.picture + build.id) % 2 == 0 then
		dye(kept, build, list)
	end
	for _, picture in pictures do
		list:again(picture, build.x, build.y, 0)
	end
	if lit then
		for _, light in kept.lights do
			lights:add(light)
		end
	end
	return true
end

function Lasers.take(self: Lasers, list: any)
	local build = self.build
	if build == nil then
		return
	end
	self.build = nil
	local pictures = Pictures.gather(list, self.requests + 1, list.numRequests, build.x, build.y, 0)
	if pictures == nil then
		return
	end
	local kept: Kept = build.lasers
	for _, picture in pictures do
		-- What stands still costs Roblox nothing, so its sprites are parts of their own.
		picture.loose = true
		local at = if picture:kind(0) == picture.QUAD then CORNER else COLOR
		kept.red, kept.green, kept.blue =
			readu8(picture.data, at), readu8(picture.data, at + 1), readu8(picture.data, at + 2)
	end
	kept.pictures = pictures
	table.clear(kept.lights)
	if kept.stamp[7] == 1 then
		local lights = Vars.renderer.lights.lights
		for i = self.lit + 1, lights.size do
			table.insert(kept.lights, lights.items[i])
		end
	end
end

return Lasers
