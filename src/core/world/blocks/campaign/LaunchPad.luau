--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/campaign/LaunchPad.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but rendering and the UI; the pod's comp and entity are LaunchPad's fields.

-- A pad that launches a full hold of items to the sector's chosen
-- destination: it takes items until its hold is full, waits out its
-- launchTime, then sends them off in a pod. Taking several item kinds at
-- once takes acceptMultipleItems.
--
-- Not yet ported, each path erroring so (port/status.json):
--   - Rendering: draw, the pod's draw and the regions. The launch sound is nil, as every block's is. UI: the bars' contents, getCursor, display, buildConfiguration.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Building = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local DrawComp = require("../../../entities/comp/DrawComp")
local Effect = require("../../../entities/Effect")
local EntityProcess = require("../../../entities/EntityProcess")
local EnumSet = require("../../../arc/struct/EnumSet")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local Fx = require("../../../content/Fx")
local Interp = require("../../../arc/math/Interp")
local Interval = require("../../../arc/util/Interval")
local ItemSeq = require("../../../type/ItemSeq")
local ItemStack = require("../../../type/ItemStack")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TeamComp = require("../../../entities/comp/TeamComp")
local TimedComp = require("../../../entities/comp/TimedComp")
local Vars = require("../../../Vars")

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

local LaunchPadBuild = setmetatable({}, Building)
LaunchPadBuild.__index = LaunchPadBuild
LaunchPad.LaunchPadBuild = LaunchPadBuild
LaunchPad.buildClass = LaunchPadBuild

export type LaunchPadBuild = any

function LaunchPadBuild.construct(self: LaunchPadBuild, block: any)
	Building.construct(self, block)
	self.launchCounter = 0
end

function LaunchPadBuild.getCursor(_self: LaunchPadBuild): any
	return notPorted("UI")
end

function LaunchPadBuild.shouldConsume(self: LaunchPadBuild): boolean
	--TODO add launch costs, maybe legacy version
	return self.launchCounter < self.block.launchTime
end

function LaunchPadBuild.sense(self: LaunchPadBuild, sensor: any): number
	if sensor == LAccess.progress then
		return Mathf.clamp(f32(self.launchCounter / self.block.launchTime))
	end
	return Building.sense(self, sensor)
end

function LaunchPadBuild.draw(_self: LaunchPadBuild)
	notPorted("rendering")
end

function LaunchPadBuild.acceptItem(self: LaunchPadBuild, _source: any, item: any): boolean
	local items = self.items
	return items:total() < self.block.itemCapacity
		and (self.block.acceptMultipleItems or items:total() == 0 or items:first() == item)
end

function LaunchPadBuild.updateTile(self: LaunchPadBuild)
	local block = self.block

	--increment launchCounter then launch when full and base conditions are met
	self.launchCounter = f32(self.launchCounter + self:edelta())
	if self.launchCounter >= block.launchTime and self.items:total() >= block.itemCapacity then
		--if there are item requirements, use those.
		self:consume()
		-- launchSound.at(...): sounds aren't ported, but its pitch is drawn from the game's random numbers.
		Mathf.range(block.launchSoundPitchRand)
		local entity = LaunchPad.LaunchPayload.create()
		self.items:each(function(item: any, amount: number)
			entity.stacks:add(ItemStack.new(item, amount))
		end)
		entity:set(self)
		entity.lifetime = 120
		entity.team = self.team
		entity:add()
		Fx.launchPod:at(self)
		self.items:clear()
		Effect.shake(3, 3, self)
		self.launchCounter = 0
	end
end

function LaunchPadBuild.display(_self: LaunchPadBuild, _table: any)
	notPorted("UI")
end

function LaunchPadBuild.shouldShowConfigure(_self: LaunchPadBuild, _player: any): boolean
	return Vars.state:isCampaign()
end

function LaunchPadBuild.buildConfiguration(self: LaunchPadBuild, _table: any)
	if not Vars.state:isCampaign() or Vars.net:client() then
		self:deselect()
		return
	end
	notPorted("UI")
end

function LaunchPadBuild.version(_self: LaunchPadBuild): number
	return 1
end

function LaunchPadBuild.write(self: LaunchPadBuild, write: any)
	Building.write(self, write)
	write:f(self.launchCounter)
end

function LaunchPadBuild.read(self: LaunchPadBuild, read: any, revision: number)
	Building.read(self, read, revision)
	if revision >= 1 then
		self.launchCounter = read:f()
	end
end

-- LaunchPayloadComp: the pod, which takes its items to the sector's destination once it is out of sight.
local LaunchPayloadComp = {}
LaunchPad.LaunchPayloadComp = LaunchPayloadComp

LaunchPayloadComp.fields = {}

LaunchPayloadComp.component = {
	name = "LaunchPayloadComp",
	depends = { DrawComp, TimedComp, TeamComp } :: { any },
	base = true,
	fresh = {
		{
			name = "stacks",
			make = function(): any
				return Seq.new()
			end,
		},
		{
			name = "in",
			make = function(): any
				return Interval.new()
			end,
		},
	},
}

function LaunchPayloadComp.draw(_entity: any)
	notPorted("rendering")
end

function LaunchPayloadComp.cx(entity: any): number
	return f32(
		entity.x + f32(entity:finInterp(Interp.pow2In) * f32(12 + Mathf.randomSeedRange(Num.int32(entity.id + 3), 4)))
	)
end

function LaunchPayloadComp.cy(entity: any): number
	return f32(
		entity.y + f32(entity:finInterp(Interp.pow5In) * f32(100 + Mathf.randomSeedRange(Num.int32(entity.id + 2), 30)))
	)
end

function LaunchPayloadComp.update(entity: any)
	local r = 3
	if entity["in"]:get(f32(4 - f32(entity:fin() * 2))) then
		Fx.rocketSmoke:at(f32(entity:cx() + Mathf.range(r)), f32(entity:cy() + Mathf.range(r)), entity:fin())
	end
end

function LaunchPayloadComp.remove(entity: any)
	local state = Vars.state
	if not state:isCampaign() or Vars.net:client() then
		return
	end

	local destsec = state.rules.sector.info.destination

	--actually launch the items upon removal
	if entity.team == state.rules.defaultTeam and destsec ~= nil and destsec ~= state.rules.sector then
		local dest = ItemSeq.new()

		for _, stack in entity.stacks do
			dest:add(stack)

			--update export statistics
			state.rules.sector.info:handleItemExport(stack)
			Events.fire(EventType.LaunchItemEvent.new(stack))
		end

		if state:getPlanet().campaignRules.legacyLaunchPads then
			destsec:addItems(dest)
		end
	end
end

-- mindustry.gen.LaunchPayload.
LaunchPad.LaunchPayload = EntityProcess.define({
	name = "LaunchPayload",
	value = { LaunchPayloadComp },
	classId = 15,
})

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
