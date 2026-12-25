--!strict
-- Rodustry: original file (GPL-3.0).
-- How many of each kind a player sees in a box that move or pass: bullets, units, puddles, fires and weather. Each side counts its own.
-- No two sides have the same ones at one moment, so Mirror.luau adds up several counts.
local Fire = require("../../src/core/entities/Fire") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Puddle = require("../../src/core/entities/Puddle") :: any
local Team = require("../../src/core/game/Team") :: any

-- box: left, bottom, right and top, in world units. Adds to what there is. team: the number of the player's, which the server doesn't tell of
-- units in its fog.
return function(box: { number }, out: { [string]: number }, team: number)
	local viewer = Team.get(team)
	local function add(kind: string, entity: any)
		if entity.x >= box[1] and entity.x <= box[3] and entity.y >= box[2] and entity.y <= box[4] then
			out[kind] = (out[kind] or 0) + 1
		end
	end
	for _, bullet in Groups.bullet do
		add(`bullet {bullet.type.id}`, bullet)
	end
	for _, unit in Groups.unit do
		if not unit:inFogTo(viewer) then
			add(`unit {unit.type.name}`, unit)
		end
	end
	for _, entity in Groups.all do
		local class = getmetatable(entity)
		if class == Puddle then
			add("puddle", entity)
		elseif class == Fire then
			add("fire", entity)
		end
	end
end
