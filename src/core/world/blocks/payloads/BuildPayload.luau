--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/BuildPayload.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the overloads and the off-map tile, below.

-- A building carried as a payload: the building itself, off its tile, with this
-- payload's reads (its block, size, cost and build time) read off it.
--
-- The translation: BuildPayload(block, team) and BuildPayload(build) are one
-- new(a, b?), told apart by the second argument, which only the block form
-- has. The carried building sits on Vars.emptyTile, upstream's off-map tile,
-- made on first use here (upstream makes it on the content-init, at
-- Short.MAX_VALUE - 20 in both axes; Tile needs the content's air block, so a
-- payload made before the content loads errors from Tile, as Java's would off
-- the unset static). Payload's defaults it doesn't define are copied in below.
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Layer = require("../../../graphics/Layer")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Payload = require("./Payload")
local Position = require("../../../arc/math/geom/Position")
local Vars = require("../../../Vars")

local f32 = Num.f32

local BuildPayload = {}
BuildPayload.__index = BuildPayload

export type BuildPayload = any

-- Vars.emptyTile, made on first use (the header says why not at the content init).
local function emptyTile(): any
	if Vars.emptyTile == nil then
		local Tile = (require :: any)("../../Tile")
		Vars.emptyTile = Tile.new(32767 - 20, 32767 - 20)
	end
	return Vars.emptyTile
end

function BuildPayload.new(a: any, b: any?): BuildPayload
	local self = setmetatable({}, BuildPayload)
	if b ~= nil then
		self.build = a:newBuilding():create(a, b)
		self.build.tile = emptyTile()
	else
		self.build = a
	end
	return self
end

function BuildPayload.block(self: BuildPayload): any
	return self.build.block
end

function BuildPayload.place(self: BuildPayload, tile: any, rotation: number?)
	local build = self.build
	tile:setBlock(build.block, build.team, rotation or 0, function(): any
		return build
	end)
	build:dropped()
end

function BuildPayload.isDead(self: BuildPayload): boolean
	return self.build.dead
end

function BuildPayload.contentEquals(self: BuildPayload, other: any): boolean
	return BuildPayload.instanceOf(other) and other:block() == self.build.block
end

function BuildPayload.content(self: BuildPayload): any
	return self.build.block
end

function BuildPayload.update(self: BuildPayload, unitHolder: any?, buildingHolder: any?)
	local build = self.build
	if
		unitHolder ~= nil
		and (
			not build.block.updateInUnits
			or (not Vars.state.rules.unitPayloadUpdate and not build.block.alwaysUpdateInUnits)
		)
	then
		return
	end

	build.tile = emptyTile()
	build:updatePayload(unitHolder, buildingHolder)
end

function BuildPayload.destroyed(self: BuildPayload)
	local build = self.build
	build.dead = true
	build:onDestroyed()
	build:afterDestroyed()
end

function BuildPayload.requirements(self: BuildPayload): { any }
	return self.build.block.requirements
end

function BuildPayload.buildTime(self: BuildPayload): number
	return self.build.block.buildTime
end

function BuildPayload.x(self: BuildPayload): number
	return self.build.x
end

function BuildPayload.y(self: BuildPayload): number
	return self.build.y
end

function BuildPayload.size(self: BuildPayload): number
	return self.build.block.size * Vars.tilesize
end

function BuildPayload.remove(self: BuildPayload)
	self.build:remove()
end

function BuildPayload.write(self: BuildPayload, write: any)
	write:b(Payload.payloadBlock)
	write:s(self.build.block.id)
	write:b(self.build:version())
	self.build:writeAll(write)
end

function BuildPayload.set(self: BuildPayload, x: number, y: number, _rotation: number)
	self.build:set(x, y)
end

function BuildPayload.drawShadow(self: BuildPayload, alpha: number)
	local build = self.build
	Drawf.squareShadow(build.x, build.y, build.block.size * Vars.tilesize * 1.85, alpha)
end

function BuildPayload.draw(self: BuildPayload)
	local prevZ = Draw.z()
	Draw.z(f32(prevZ - f32(0.001)))
	self:drawShadow(1)
	Draw.z(prevZ)
	-- Rounded at each step: where two of these layers tie in Java, what is drawn first stays under.
	Draw.zTransform(function(z: number): number
		if z >= Layer.flyingUnitLow + 1 then
			return z
		end
		local near = f32(Mathf.clamp(f32(f32(z - prevZ) / 100), f32(-0.0009), f32(0.9)) + prevZ)
		return f32(f32(0.0011) + math.min(near, Layer.flyingUnitLow - 1))
	end)
	self.build.tile = emptyTile()
	self.build:payloadDraw()
	Draw.zTransform()
	Draw.z(prevZ)
end

function BuildPayload.icon(self: BuildPayload): any
	return self:block().fullIcon
end

-- Payload's defaults BuildPayload doesn't define.
BuildPayload.dump = Payload.dump
BuildPayload.fits = Payload.fits
BuildPayload.rotation = Payload.rotation
BuildPayload.getX = Payload.getX
BuildPayload.getY = Payload.getY

-- Position's defaults: a Payload is one, at its x() and y().
BuildPayload.angleTo = Position.angleTo
BuildPayload.dst2 = Position.dst2
BuildPayload.dst = Position.dst
BuildPayload.within = Position.within

-- Whether x is a BuildPayload: its class, or a superclass of its class, is BuildPayload.
function BuildPayload.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BuildPayload then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BuildPayload
