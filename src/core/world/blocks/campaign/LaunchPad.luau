--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/campaign/LaunchPad.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, outputsItems, icons, setStats and the bar slots; no building or drawing.

-- A pad that launches a full hold of items to the sector's chosen
-- destination: it takes items until its hold is full, waits out its
-- launchTime, then sends them off in a pod. Taking several item kinds at
-- once takes acceptMultipleItems.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LaunchPadBuild, upstream's inner class, comes with the
--     buildings, and with it the taking, the launching and its saved
--     counter; LaunchPayloadComp, the pod the items fly off in, is an
--     entity component and comes with the entities (M9).
--   - The launch sound is nil, as every block's sounds are, and the
--     light, pod and preview regions stay nil. setBars still stores the
--     items and progress bar slots, which error when opened.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Color = require("../../../arc/graphics/Color")
local EnumSet = require("../../../arc/struct/EnumSet")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local f32 = Num.f32

local LaunchPad = setmetatable({}, Block)
LaunchPad.__index = LaunchPad

export type LaunchPad = any

local function notPorted(what: string): never
	error(`LaunchPad: not yet ported ({what})`, 3)
end

function LaunchPad.construct(self: LaunchPad, name: string)
	Block.construct(self, name)
	-- Time between launches.
	self.launchTime = 1
	self.launchSoundPitchRand = f32(0.1)
	self.launchSound = nil -- Sounds.padLaunch (sounds aren't ported)

	self.lightRegion = nil
	self.podRegion = nil
	self.previewRegion = nil
	self.lightColor = Color.valueOf("eab678")
	self.acceptMultipleItems = false

	self.lightStep = 1
	self.lightSteps = 3

	self.liquidPad = 2
	self.drawLiquid = nil
	self.bottomColor = Pal.darkerMetal

	self.hasItems = true
	self.solid = true
	self.update = true
	self.configurable = true
	self.flags = EnumSet.of(BlockFlag.launchPad)
end

function LaunchPad.new(name: string): LaunchPad
	local self = setmetatable({}, LaunchPad)
	LaunchPad.construct(self, name)
	return self
end

function LaunchPad.setStats(self: LaunchPad)
	Block.setStats(self)

	self.stats:add(Stat.launchTime, f32(self.launchTime / 60), StatUnit.seconds)
end

function LaunchPad.setBars(self: LaunchPad)
	Block.setBars(self)

	self:addBar("items", function(_entity: any): any
		return notPorted("UI")
	end)
	self:addBar("progress", function(_build: any): any
		return notPorted("UI")
	end)
end

function LaunchPad.outputsItems(_self: LaunchPad): boolean
	return false
end

function LaunchPad.icons(self: LaunchPad): { any }
	return { self.previewRegion }
end

-- Whether x is a LaunchPad: its class, or a superclass of its class, is LaunchPad.
function LaunchPad.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LaunchPad then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LaunchPad
