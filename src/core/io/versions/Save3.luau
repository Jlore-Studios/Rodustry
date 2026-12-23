--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/io/versions/Save3.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Adds the plans of each team's destroyed blocks.
local BlockPlan = require("../../game/Teams").BlockPlan
local LegacySaveVersion = require("./LegacySaveVersion")
local Team = require("../../game/Team")
local Vars = require("../../Vars")

local Save3 = setmetatable({}, LegacySaveVersion)
Save3.__index = Save3

export type Save3 = any

function Save3.new(): Save3
	local self = setmetatable({}, Save3)
	LegacySaveVersion.construct(self, 3)
	return self
end

function Save3.readEntities(self: Save3, stream: any, _saveState: any)
	local teamc = stream:readInt()
	for _ = 1, teamc do
		local team = Team.get(stream:readInt())
		local data = team:data()
		local blocks = stream:readInt()
		for _ = 1, blocks do
			local x, y, rotation, block = stream:readShort(), stream:readShort(), stream:readShort(), stream:readShort()
			data.plans:addLast(BlockPlan.new(x, y, rotation, Vars.content:block(block), stream:readInt()))
		end
	end

	self:readLegacyEntities(stream)
end

return Save3
