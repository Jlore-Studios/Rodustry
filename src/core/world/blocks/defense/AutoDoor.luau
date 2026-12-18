--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/AutoDoor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data; no building or drawing.

-- A wall that opens on its own when a grounded unit of its team comes near, and shuts when none is.
--
-- The translation: the statics rect (upstream's, unused in the class), units and groundCheck are
-- module fields, as statics are.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: AutoDoorBuild comes with the buildings, and with it the toggling; autoDoorToggle,
--     upstream's server remote, sets a building's open, so it errors on a tile until then. The open
--     region stays nil, as every block's regions do.
local Fx = require("../../../content/Fx")
local Rect = require("../../../arc/math/geom/Rect")
local Seq = require("../../../arc/struct/Seq")
local Wall = require("./Wall")

local AutoDoor = setmetatable({}, Wall)
AutoDoor.__index = AutoDoor

export type AutoDoor = any

AutoDoor.rect = Rect.new()
AutoDoor.units = Seq.new()
AutoDoor.groundCheck = function(u: any): boolean
	return u:isGrounded() and not u.type.allowLegStep
end

local function notPorted(what: string): never
	error(`AutoDoor: not yet ported ({what})`, 3)
end

function AutoDoor.construct(self: AutoDoor, name: string)
	Wall.construct(self, name)
	self.timerToggle = self.timers
	self.timers += 1

	self.checkInterval = 20
	self.openfx = Fx.dooropen
	self.closefx = Fx.doorclose
	self.doorSound = nil -- Sounds.door (sounds aren't ported)
	self.openRegion = nil
	self.triggerMargin = 12

	self.solid = false
	self.solidifes = true
	self.update = true
	self.teamPassable = true

	self.noUpdateDisabled = true
	self.drawDisabled = true
end

function AutoDoor.new(name: string): AutoDoor
	local self = setmetatable({}, AutoDoor)
	AutoDoor.construct(self, name)
	return self
end

-- Upstream's @Remote server call: the tile's AutoDoorBuild takes the new open state.
function AutoDoor.autoDoorToggle(tile: any, _open: boolean)
	if tile == nil then
		return
	end
	notPorted("buildings")
end

-- Whether x is an AutoDoor: its class, or a superclass of its class, is AutoDoor.
function AutoDoor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == AutoDoor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return AutoDoor
