--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/HexMesher.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface's default methods, for its classes to copy.

-- Defines color and height for a planet mesh.
local HexMesher = {}

function HexMesher.getHeight(_self: any, _position: any): number
	return 0
end

function HexMesher.getColor(_self: any, _position: any, _out: any) end

function HexMesher.getEmissiveColor(_self: any, _position: any, _out: any) end

function HexMesher.isEmissive(_self: any): boolean
	return false
end

function HexMesher.skip(_self: any, _position: any): boolean
	return false
end

return table.freeze(HexMesher)
