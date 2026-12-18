--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/Door.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, the config registration and the plan region; no building or drawing.

-- A wall a tap opens or shuts: solid only while shut (checkSolid), and chained to its neighbouring
-- doors, so one tap moves them all.
--
-- The translation: Boolean.class, the config key, is Block.BOOLEAN (Block's header). The statics rect
-- (upstream's, unused in the class) and doorQueue are module fields, as statics are.
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: DoorBuild comes with the buildings. The boolean config handler the constructor
--     registers moves chained doors in the world, so it errors until then. The open region stays nil,
--     as every block's regions do.
local Block = require("../../Block")
local Fx = require("../../../content/Fx")
local Queue = require("../../../arc/struct/Queue")
local Rect = require("../../../arc/math/geom/Rect")
local Wall = require("./Wall")

local Door = setmetatable({}, Wall)
Door.__index = Door

export type Door = any

Door.rect = Rect.new()
Door.doorQueue = Queue.new()

local function notPorted(what: string): never
	error(`Door: not yet ported ({what})`, 3)
end

function Door.construct(self: Door, name: string)
	Wall.construct(self, name)
	self.timerToggle = self.timers
	self.timers += 1
	self.openfx = Fx.dooropen
	self.closefx = Fx.doorclose
	self.doorSound = nil -- Sounds.door (sounds aren't ported)
	self.chainEffect = false
	self.openRegion = nil

	self.solid = false
	self.solidifes = true
	self.consumesTap = true

	-- Upstream's handler walks the base's chained doors, sounds and recaches: the buildings and the
	-- world it reads aren't ported, so it errors rather than half-opening a door.
	self:config(Block.BOOLEAN, function(_base: any, _open: any)
		notPorted("buildings")
	end)
end

function Door.new(name: string): Door
	local self = setmetatable({}, Door)
	Door.construct(self, name)
	return self
end

function Door.getPlanRegion(self: Door, plan: any, _list: any): any
	return if plan.config == true then self.openRegion else self.region
end

-- Whether x is a Door: its class, or a superclass of its class, is Door.
function Door.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Door then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Door
