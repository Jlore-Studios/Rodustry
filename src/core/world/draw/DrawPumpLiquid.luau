--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawPumpLiquid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and the empty-draw path; load needs the atlas.

-- A pump's pumped liquid over its region. DrawBlock's header covers what is partial: draw returns for a
-- build with no liquid drop (a PumpBuild's, which comes with the buildings), as Java's instance check
-- leaves it, and errors on rendering past there.
local DrawBlock = require("./DrawBlock")

local DrawPumpLiquid = setmetatable({}, DrawBlock)
DrawPumpLiquid.__index = DrawPumpLiquid

export type DrawPumpLiquid = any

local function notPorted(what: string): never
	error(`DrawPumpLiquid: not yet ported ({what})`, 3)
end

function DrawPumpLiquid.construct(self: DrawPumpLiquid)
	DrawBlock.construct(self)
	self.liquid = nil
end

function DrawPumpLiquid.new(): DrawPumpLiquid
	local self = setmetatable({}, DrawPumpLiquid)
	DrawPumpLiquid.construct(self)
	return self
end

function DrawPumpLiquid.draw(_self: DrawPumpLiquid, build: any)
	if build.liquidDrop == nil then
		return
	end
	return notPorted("rendering")
end

function DrawPumpLiquid.load(_self: DrawPumpLiquid, _block: any)
	return notPorted("Core.atlas")
end

-- Whether x is a DrawPumpLiquid: its class, or a superclass of its class, is DrawPumpLiquid.
function DrawPumpLiquid.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawPumpLiquid then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawPumpLiquid
