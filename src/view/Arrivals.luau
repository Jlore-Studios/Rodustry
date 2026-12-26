--!strict
-- Rodustry: original file (GPL-3.0).
-- How many units a picture takes in that this client has never shown. One that draws itself is some 17 sprites, and each is a new part for Roblox:
-- a crowd of 280 that is there from one picture to the next, as a sandbox or an enemy's base sends it, had 4,900 parts made in one frame, which then took
-- 160 to 290 ms. So a picture takes MOST of them, whole ones, and the rest come with the next ones: the last stands about when that frame was over.
--
-- Whoever was shown once is never held back, wherever it goes and however it is drawn. Nor is one that a sheet has (Pictures.join), which is a sprite or two,
-- a player's, or any in the first picture of a world, while nobody plays yet.
local Vars = require("../core/Vars") :: any

local Arrivals = {}

-- So many in a picture, or nil for all: a host's to say. It can change while the game runs.
Arrivals.MOST = nil :: number?

local known: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local world: { tiles: any } = setmetatable({}, { __mode = "v" }) :: any
local left = 0

-- Before a picture's units.
function Arrivals.begin()
	local tiles = if Vars.world ~= nil then Vars.world.tiles else nil
	left = if world.tiles ~= tiles then math.huge else Arrivals.MOST or math.huge
	world.tiles = tiles
end

-- One that is shown, which costs next to nothing.
function Arrivals.note(unit: any)
	if not known[unit] then
		known[unit] = true
	end
end

-- Whether one in view that draws itself is in this picture.
function Arrivals.takes(unit: any): boolean
	if known[unit] then
		return true
	elseif left <= 0 and not unit:isPlayer() then
		return false
	end
	left -= 1
	known[unit] = true
	return true
end

return Arrivals
