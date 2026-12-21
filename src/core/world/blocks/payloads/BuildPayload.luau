--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/payloads/BuildPayload.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the payload reads and its save bytes; no place, update or drawing.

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
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building a block makes: Block's buildType errors until the
--     buildings land, and with it new(block, team).
--   - set, update past its guard and destroyed past the dead flag: the
--     building methods they call (set, updatePayload, onDestroyed) aren't in
--     the Building assembly yet. place delegates to Tile.setBlock, which
--     errors until Vars.world. Drawing: draw and drawShadow.
local Payload = require("./Payload")
local Vars = require("../../../Vars")

local BuildPayload = {}
BuildPayload.__index = BuildPayload

export type BuildPayload = any

local function notPorted(what: string): never
	error(`BuildPayload: not yet ported ({what})`, 3)
end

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

function BuildPayload.update(self: BuildPayload, unitHolder: any?, _buildingHolder: any?)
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
	notPorted("Building")
end

function BuildPayload.destroyed(self: BuildPayload)
	self.build.dead = true
	notPorted("Building")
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

function BuildPayload.set(_self: BuildPayload, _x: number, _y: number, _rotation: number)
	notPorted("Building")
end

function BuildPayload.drawShadow(_self: BuildPayload, _alpha: number)
	notPorted("rendering")
end

function BuildPayload.draw(_self: BuildPayload)
	notPorted("rendering")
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
