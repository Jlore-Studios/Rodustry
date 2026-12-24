--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/ArmoredConduit.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: a constructor function and instanceOf.

-- A conduit that never leaks and takes liquid only head-on: from a block that
-- outputs liquid facing it, from what it faces, or through a liquid junction.
local Conduit = require("./Conduit")
local DirectionLiquidBridge = require("../distribution/DirectionLiquidBridge")
local Idle = require("../../../entities/Idle")
local LiquidJunction = require("./LiquidJunction")

local ArmoredConduit = setmetatable({}, Conduit)
ArmoredConduit.__index = ArmoredConduit

export type ArmoredConduit = any

function ArmoredConduit.construct(self: ArmoredConduit, name: string)
	Conduit.construct(self, name)
	self.leaks = false
end

function ArmoredConduit.new(name: string): ArmoredConduit
	local self = setmetatable({}, ArmoredConduit)
	ArmoredConduit.construct(self, name)
	return self
end

function ArmoredConduit.blends(
	self: ArmoredConduit,
	tile: any,
	rotation: number,
	otherx: number,
	othery: number,
	otherrot: number,
	otherblock: any
): boolean
	return (otherblock.outputsLiquid and self:blendsArmored(tile, rotation, otherx, othery, otherrot, otherblock))
		or (self:lookingAt(tile, rotation, otherx, othery, otherblock) and otherblock.hasLiquids)
		or LiquidJunction.instanceOf(otherblock)
end

-- Java's ArmoredConduit.ArmoredConduitBuild.
local ArmoredConduitBuild: any = setmetatable({}, Conduit.ConduitBuild)
ArmoredConduitBuild.__index = ArmoredConduitBuild
ArmoredConduit.ArmoredConduitBuild = ArmoredConduitBuild
ArmoredConduit.buildClass = ArmoredConduitBuild

function ArmoredConduitBuild.acceptLiquid(self: any, source: any, liquid: any): boolean
	--TODO the proximity check is a super hacky solution for block-to-conduit through a junction...
	local tile = self.tile
	return Conduit.ConduitBuild.acceptLiquid(self, source, liquid)
		and (
			tile == nil
			or Conduit.instanceOf(source.block)
			or DirectionLiquidBridge.instanceOf(source.block)
			or LiquidJunction.instanceOf(source.block)
			or source.tile:absoluteRelativeTo(tile.x, tile.y) == self.rotation
			or not source.proximity:contains(self)
		)
end
-- What its source is beside, which that tells of.
Idle.acceptingLiquid(ArmoredConduitBuild.acceptLiquid, Conduit.ConduitBuild.saysLiquid)

-- Whether x is an ArmoredConduit: its class, or a superclass of its class, is ArmoredConduit.
function ArmoredConduit.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ArmoredConduit then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ArmoredConduit
