--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/campaign/LaunchPad.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the pod's comp and entity are LaunchPad's fields; the campaign can be the player's own on a server (OwnedCampaign).

-- A pad that launches a full hold of items to the sector's chosen
-- destination: it takes items until its hold is full, waits out its
-- launchTime, then sends them off in a pod. Taking several item kinds at
-- once takes acceptMultipleItems.
local Bar = require("../../../ui/Bar")
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Building = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local DrawComp = require("../../../entities/comp/DrawComp")
local Drawf = require("../../../graphics/Drawf")
local Effect = require("../../../entities/Effect")
local EntityProcess = require("../../../entities/EntityProcess")
local EnumSet = require("../../../arc/struct/EnumSet")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Fx = require("../../../content/Fx")
local Graphics = require("../../../arc/Graphics")
local Geometry = require("../../../arc/math/geom/Geometry")
local Icon = require("../../../gen/Icon")
local Interp = require("../../../arc/math/Interp")
local Interval = require("../../../arc/util/Interval")
local ItemSeq = require("../../../type/ItemSeq")
local ItemStack = require("../../../type/ItemStack")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local LiquidBlock = require("../liquid/LiquidBlock")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local OwnedCampaign = require("../../../net/OwnedCampaign")
local Pal = require("../../../graphics/Pal")
local Seq = require("../../../arc/struct/Seq")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Styles = require("../../../ui/Styles")
local TeamComp = require("../../../entities/comp/TeamComp")
local TimedComp = require("../../../entities/comp/TimedComp")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32
local SystemCursor = Graphics.Cursor.SystemCursor

local LaunchPad = setmetatable({}, Block)
LaunchPad.__index = LaunchPad

export type LaunchPad = any

function LaunchPad.construct(self: LaunchPad, name: string)
	Block.construct(self, name)
	-- Time between launches.
	self.launchTime = 1
	self.launchSoundPitchRand = f32(0.1)
	self.launchSound = Sounds.padLaunch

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

	self:addBar("items", function(entity: any): any
		return Bar.new(function(): string
			return Core.bundle:format("bar.items", { entity.items:total() })
		end, function(): any
			return Pal.items
		end, function(): number
			return f32(entity.items:total() / self.itemCapacity)
		end)
	end)
	self:addBar("progress", function(build: any): any
		return Bar.new(function(): string
			return Core.bundle:get("bar.launchcooldown")
		end, function(): any
			return Pal.ammo
		end, function(): number
			return Mathf.clamp(f32(build.launchCounter / self.launchTime))
		end)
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

function LaunchPadBuild.getCursor(self: LaunchPadBuild): any
	return if not Vars.state:isCampaign() or OwnedCampaign.isGuest()
		then SystemCursor.arrow
		else (Building :: any).getCursor(self)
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

function LaunchPadBuild.draw(self: LaunchPadBuild)
	local block, x, y = self.block, self.x, self.y
	local liquidPad = block.liquidPad
	if block.hasLiquids and block.drawLiquid ~= nil then
		Draw.color(block.bottomColor)
		Fill.square(x, y, block.size * Vars.tilesize / 2 - liquidPad)
		Draw.color()
		LiquidBlock.drawTiledFrames(
			block.size,
			x,
			y,
			liquidPad,
			liquidPad,
			liquidPad,
			liquidPad,
			block.drawLiquid,
			f32(self.liquids:get(block.drawLiquid) / block.liquidCapacity)
		)
	end

	(Building :: any).draw(self)

	if block.lightRegion:found() then
		Draw.color(block.lightColor)
		local progress =
			Num.min(f32(self.items:total() / block.itemCapacity), f32(self.launchCounter / block.launchTime))

		for i = 0, 3 do
			for j = 0, block.lightSteps - 1 do
				local alpha = Mathf.curve(progress, f32(j / block.lightSteps), f32((j + 1) / block.lightSteps))
				local offset = -(j - 1) * block.lightStep

				Draw.color(Pal.metalGrayDark, block.lightColor, alpha)
				Draw.rect(
					block.lightRegion,
					x + Geometry.d8edge(i).x * offset,
					y + Geometry.d8edge(i).y * offset,
					i * 90
				)
			end
		end

		Draw.reset()
	end

	Drawf.shadow(x, y, block.size * Vars.tilesize)
	Draw.rect(block.podRegion, x, y)

	Draw.reset()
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
		block.launchSound:at(self.x, self.y, f32(1 + Mathf.range(block.launchSoundPitchRand)))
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

function LaunchPadBuild.display(self: LaunchPadBuild, into: any)
	(Building :: any).display(self, into)

	local state = Vars.state
	if not state:isCampaign() or OwnedCampaign.isGuest() or self.team ~= (Vars.player :: any).team then
		return
	end

	into:row()
	into:label(function(): string
		local dest = if state.rules.sector == nil then nil else state.rules.sector.info.destination

		local bundle: any = Core.bundle
		return bundle:format("launch.destination", {
			if dest == nil or not dest:hasBase() then bundle:get("sectors.nonelaunch") else "[accent]" .. dest:name(),
		})
	end)
		:pad(4)
		:wrap()
		:width(200)
		:left()
end

function LaunchPadBuild.shouldShowConfigure(_self: LaunchPadBuild, _player: any): boolean
	return Vars.state:isCampaign()
end

function LaunchPadBuild.buildConfiguration(self: LaunchPadBuild, into: any)
	local state = Vars.state
	if not state:isCampaign() or OwnedCampaign.isGuest() then
		self:deselect()
		return
	end

	into:button(Icon.upOpen, Styles.cleari, function()
		(Vars.ui :: any).planet:showSelect(state.rules.sector, function(other: any)
			if state:isCampaign() and other.planet == state.rules.sector.planet then
				if OwnedCampaign.ask ~= nil then
					OwnedCampaign.ask({ type = "launchPadDestination", build = self, sector = other })
				end
				local prev = state.rules.sector.info.destination
				state.rules.sector.info.destination = other
				if prev ~= nil then
					prev.info:refreshImportRates(state:getPlanet())
				end
			end
		end)
		self:deselect()
	end):size(40)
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

function LaunchPayloadComp.draw(entity: any)
	local alpha = entity:foutInterp(Interp.pow5Out)
	local scale = (1 - alpha) * 1.3 + 1
	local cx, cy = entity:cx(), entity:cy()
	local rotation = f32(entity:fin() * f32(130 + Mathf.randomSeedRange(entity.id, 50)))

	Draw.z(Layer.effect + 0.001)

	Draw.color(Pal.engine)

	local rad = 0.2 + entity:fslope()

	Fill.light(
		cx,
		cy,
		10,
		25 * (rad + scale - 1),
		Tmp.c2:set(Pal.engine):aFloat(alpha),
		Tmp.c1:set(Pal.engine):aFloat(0)
	)

	Draw.alpha(alpha)
	for i = 0, 3 do
		Drawf.tri(cx, cy, 6, 40 * (rad + scale - 1), f32(i * 90 + rotation))
	end

	Draw.color()

	Draw.z(Layer.weather - 1)

	local on = entity:blockOn()
	local region = if LaunchPad.instanceOf(on) then on.podRegion else Core.atlas:find("launchpod")
	scale *= region:scl()
	local rw, rh = region.width * scale, region.height * scale

	Draw.alpha(alpha)
	Draw.rect(region, cx, cy, rw, rh, rotation)

	Tmp.v1:trns(225, entity:finInterp(Interp.pow3In) * 250)

	Draw.z(Layer.flyingUnit + 1)
	Draw.color(0, 0, 0, f32(f32(0.22) * alpha))
	Draw.rect(region, cx + Tmp.v1.x, cy + Tmp.v1.y, rw, rh, rotation)

	Draw.reset()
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
