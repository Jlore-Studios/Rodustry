--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/ArmoredConduit.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and blends; no building.

-- A conduit that never leaks and takes liquid only head-on: from a block that
-- outputs liquid facing it, from what it faces, or through a liquid junction.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ArmoredConduitBuild, upstream's inner class, comes with the
--     buildings; its acceptLiquid side rule comes with it.
--   - Edges: blends through lookingAt, and blendsArmored past the spots facing
--     each other, as Autotiler's does.
local Conduit = require("./Conduit")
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
