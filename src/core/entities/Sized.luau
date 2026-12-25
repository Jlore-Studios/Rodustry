--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/Sized.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the interface's method as a function of any Sized.

-- A Position with a size. A unit or a bullet has a hitSize field, whose getter Java calls hitSize(), and a building has
-- only the method. A Luau table can't hold both under one name, so code that takes any Sized asks here:
-- x.hitSize() is Sized.hitSize(x).
local Sized = {}

@native
function Sized.hitSize(x: any): number
	local size = x.hitSize
	if type(size) == "number" then
		return size
	end
	return size(x)
end

return Sized
