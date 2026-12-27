--!strict
-- Rodustry: original file (GPL-3.0).
-- Units that this client has never shown. One that draws itself is some 17 sprites, and each is a new part for Roblox: a crowd of 280 that is there from one
-- picture to the next, as a sandbox or an enemy's base sends it, had 4,900 parts made in one frame, which then took 160 to 290 ms, and the seconds until
-- its sheets (Strides, Bodies) were painted were slow.
--
-- So if more than MOST are new in one picture, each of them is there at once as its icon with the cell in its team's color on it (Pictures.stand), until the sheets of its type
-- are. Its legs stand meanwhile and its weapons don't turn, but it is where it is and nobody is missing. Where no sheet will come, as for one that flies, GROWS
-- of them in each picture begin to draw themselves, and so does whoever stood in for LAST ticks.
--
-- Few at a time are drawn as ever, and so are a player's, a boss, one with a status that is drawn, and all in the first picture of a world,
-- while nobody plays yet. Whoever drew itself once never goes back to its icon.
local Time = require("../core/arc/util/Time") :: any
local Vars = require("../core/Vars") :: any

local Arrivals = {}

-- So many new ones in a picture draw themselves, or nil: any number does. A host's to say. It can change while the game runs.
Arrivals.MOST = nil :: number?
Arrivals.GROWS = 8
Arrivals.LAST = 360
-- So many in a picture change over from their icon to their sheets, once those are there: each is new sprites, and a sheet is there for all of its type at once.
Arrivals.CHANGES = 32

-- true for one that was drawn as it is, and for one that stands in when it began to.
local known: { [any]: boolean | number } = setmetatable({}, { __mode = "k" }) :: any
local world: { tiles: any } = setmetatable({}, { __mode = "v" }) :: any
local grows, changes = 0, 0
-- How many stood in, in the last picture and so far in this one.
local stood, standing = 0, 0

-- Before a picture's units. Returns how many new ones may draw themselves, or nil if all may.
function Arrivals.begin(): number?
	local tiles = if Vars.world ~= nil then Vars.world.tiles else nil
	local first = world.tiles ~= tiles
	world.tiles, grows, changes = tiles, Arrivals.GROWS, Arrivals.CHANGES
	stood, standing = standing, 0
	return if first then nil else Arrivals.MOST
end

-- Whether a unit was drawn as it is before: false for one that stands in, nil for one that is new.
function Arrivals.of(unit: any): boolean?
	local since = known[unit]
	return if since == nil then nil else since == true
end

-- One that is drawn as it is.
function Arrivals.note(unit: any)
	if known[unit] ~= true then
		known[unit] = true
	end
end

-- Whether a unit that stands in may change over to its sheets in this picture.
function Arrivals.changes(): boolean
	return changes > 0 or Arrivals.MOST == nil
end

-- One did.
function Arrivals.changed()
	changes -= 1
end

-- Whether it has to be asked of each unit whether it stood in, in the last picture.
function Arrivals.some(): boolean
	return stood > 0
end

-- Whether a unit stands in for itself in this picture. waits: whether its sheets are still to come.
function Arrivals.stands(unit: any, waits: boolean): boolean
	local since = known[unit]
	if type(since) ~= "number" then
		since = Time.globalTime
		known[unit] = since
	end
	if Arrivals.MOST == nil then
		return false
	end
	if grows > 0 and (not waits or Time.globalTime - (since :: number) > Arrivals.LAST) then
		grows -= 1
		return false
	end
	standing += 1
	return true
end

return Arrivals
