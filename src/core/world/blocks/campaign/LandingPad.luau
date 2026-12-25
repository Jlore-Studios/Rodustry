--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/campaign/LandingPad.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the building's field config is configField; the campaign can be the player's own on a server (OwnedCampaign).

-- A pad that receives items other sectors launch to this one: configured
-- with an item, it calls a pod down whenever the sector's imports of that
-- item have a full hold ready, spending its coolant over the landing.
-- init adds the consumer that takes the coolant: upstream's anonymous
-- ConsumeLiquid subclass, here one instance carrying its overrides (an
-- efficiency that is 1 only with the whole amount aboard, since the
-- landing spends it all; its build errors as ConsumeLiquid's does, and
-- its display shows the whole amount, not a rate), and not updated,
-- since the building spends the liquid itself.
--
-- The translation: the statics waiting and lastUpdateId are module fields,
-- as statics are; lastUpdateId is a long, so it is two halves
-- (lastUpdateIdHi, lastUpdateIdLo). Item.class, the config key, is the
-- Item module (Block's header), and the handlers are upstream's reads of
-- the building, live on anything holding those fields, as Sorter's are.
local Bar = require("../../../ui/Bar")
local Block = require("../../Block")
local Building = require("../../../entities/Building")
local Call = require("../../../gen/Call")
local ConsumeLiquid = require("../../consumers/ConsumeLiquid")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Effect = require("../../../entities/Effect")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Fx = require("../../../content/Fx")
local Graphics = require("../../../arc/Graphics")
local Icon = require("../../../gen/Icon")
local Interp = require("../../../arc/math/Interp")
local Idle = require("../../../entities/Idle")
local Item = require("../../../type/Item")
local ItemSelection = require("../ItemSelection")
local Layer = require("../../../graphics/Layer")
local LiquidBlock = require("../liquid/LiquidBlock")
local Liquids = require("../../../content/Liquids")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local OwnedCampaign = require("../../../net/OwnedCampaign")
local ObjectMap = require("../../../arc/struct/ObjectMap")
local Pal = require("../../../graphics/Pal")
local Seq = require("../../../arc/struct/Seq")
local ReqImage = require("../../../ui/ReqImage")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Styles = require("../../../ui/Styles")
local Team = require("../../../game/Team")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local TypeIO = require("../../../io/TypeIO")
local Vars = require("../../../Vars")
local WorkFlow = require("../production/WorkFlow")

local f32 = Num.f32
local SystemCursor = Graphics.Cursor.SystemCursor

local LandingPad = setmetatable({}, Block)
LandingPad.__index = LandingPad

export type LandingPad = any

LandingPad.waiting = ObjectMap.new()
-- The pad that kept the timers in the last update: the first of all, which has to go on.
LandingPad.keeper = nil :: any
LandingPad.lastUpdateIdHi = 4294967295
LandingPad.lastUpdateIdLo = 4294967295

Events.onStatic(EventType.ResetEvent, function(_e: any)
	LandingPad.waiting:clear()
	LandingPad.keeper = nil
	LandingPad.lastUpdateIdHi = 4294967295
	LandingPad.lastUpdateIdLo = 4294967295
end)

function LandingPad.construct(self: LandingPad, name: string)
	Block.construct(self, name)
	self.podRegion = nil
	self.arrivalDuration = 150
	self.cooldownTime = 150
	self.consumeLiquidAmount = 100
	self.consumeLiquid = Liquids.water

	self.landEffect = Fx.podLandShockwave
	self.coolingEffect = Fx.none
	self.coolingEffectChance = f32(0.2)

	self.liquidPad = 2
	self.bottomColor = Pal.darkerMetal

	self.landSoundVolume = f32(0.75)
	--impact timing must be exactly equal to arrivalDuration
	self.landSound = Sounds.padLand

	self.hasItems = true
	self.hasLiquids = true
	self.solid = true
	self.update = true
	self.configurable = true
	self.acceptsItems = false
	self.canOverdrive = false --overdriving can't do anything meaningful besides decrease cooldown, which is very small anyway, so don't bother
	self.emitLight = true
	self.lightRadius = 90

	self:config(Item, function(build: any, item: any)
		if not build:accessible() or not item:isOnPlanet(Vars.state:getPlanet()) or not item:unlockedNow() then
			return
		end

		build.configField = item
	end)

	self:configClear(function(build: any)
		if not build:accessible() then
			return
		end

		build.configField = nil
	end)
end

function LandingPad.new(name: string): LandingPad
	local self = setmetatable({}, LandingPad)
	LandingPad.construct(self, name)
	return self
end

function LandingPad.init(self: LandingPad)
	local consumer = ConsumeLiquid.new(self.consumeLiquid, self.consumeLiquidAmount)
	consumer.build = function(_consumer: any, build: any, into: any)
		into:add(ReqImage.new(consumer.liquid.uiIcon, function(): boolean
			return build.liquids:get(consumer.liquid) >= consumer.amount
		end))
			:size(Vars.iconMed)
			:top()
			:left()
	end
	consumer.efficiency = function(_consumer: any, build: any): number
		return if build.liquids:get(self.consumeLiquid) >= consumer.amount then 1 else 0
	end
	consumer.display = function(_consumer: any, stats: any)
		stats:add(Stat.input, consumer.liquid, consumer.amount, false)
	end
	self:consume(consumer):updateBool(false)

	Block.init(self)
end

function LandingPad.setBars(self: LandingPad)
	Block.setBars(self)

	self:addLiquidBar(self.consumeLiquid)
	--TODO: does cooldown even need to exist?
	self:addBar("cooldown", function(entity: any): any
		return Bar.new("bar.cooldown", Pal.lightOrange, function(): number
			Idle.settled(entity)
			return entity.cooldown
		end)
	end)
end

function LandingPad.setStats(self: LandingPad)
	Block.setStats(self)

	self.stats:add(Stat.cooldownTime, f32(f32(self.cooldownTime + self.arrivalDuration) / 60), StatUnit.seconds)
end

function LandingPad.outputsItems(_self: LandingPad): boolean
	return true
end

-- LandingPadBuild. config is a field and a method upstream, so the field is configField. priority is drawn from the
-- game's random numbers as the building is made.
local LandingPadBuild = setmetatable({}, Building)
LandingPadBuild.__index = LandingPadBuild
LandingPad.LandingPadBuild = LandingPadBuild
LandingPad.buildClass = LandingPadBuild

export type LandingPadBuild = any

function LandingPadBuild.construct(self: LandingPadBuild, block: any)
	Building.construct(self, block)
	self.configField = nil
	--priority collisions are possible, but should be extremely rare
	self.priority = Mathf.rand:nextInt()
	self.cooldown = 0
	self.landParticleTimer = 0

	self.arrivingTimer = 0
	self.arriving = nil
	self.liquidRemoved = 0
end

function LandingPadBuild.handleLanding(self: LandingPadBuild)
	if self.configField == nil then
		return
	end
	Idle.wake(self)

	self.cooldown = 1
	self.arriving = self.configField
	self.arrivingTimer = 0
	self.liquidRemoved = 0
	self.block.landSound:at(self.x, self.y, 1, self.block.landSoundVolume)

	if Vars.state:isCampaign() and not self:isFake() then
		Vars.state.rules.sector.info.importCooldownTimers:put(self.configField, 0)
	end
end

-- The id of the pad whose dump ended with nobody who takes anything, in the last update of one with items.
local refused = -1

-- One that waits for somebody to take its items, or for its cooldown. One of them has to keep the time for all (updateTimers): the
-- first, which is the one that did in this tick.
function LandingPadBuild.idleFor(self: LandingPadBuild, updated: boolean?): number
	local items, wet = self.items, self.efficiency > 0
	if self.arriving ~= nil or LandingPad.keeper == self then
		return 0
	elseif items:total() > 0 then
		if self.enabled and wet ~= (self.liquids:get(self.block.consumeLiquid) >= self.block.consumeLiquidAmount) then
			-- its efficiency shows that only after the next update
			return 0
		end
		local blocked = if updated and refused == self.id then self:waitsForTakers() else self:dumpBlocked()
		if not blocked then
			return 0
		elseif wet then
			-- the more water comes, the better
			Idle.watchLess(self.liquids, self)
		end
		return Idle.steady(self, wet)
	elseif self.cooldown > 0 then
		return math.min(Idle.steady(self), self.cooldown * self.block.cooldownTime / self.timeScale - 0.5)
	end
	return if self.configField == nil or self.efficiency <= 0 then Idle.steady(self) else 0
end

-- One that gives away what has landed has its updates done from a list (WorkFlow.luau).
function LandingPadBuild.flowFor(self: LandingPadBuild): { any }?
	if getmetatable(self).updateTile ~= LandingPadBuild.updateTile or (refused == self.id and self.efficiency > 0) then
		return nil
	end
	return WorkFlow.ofPad(self)
end

function LandingPadBuild.catchUp(self: LandingPadBuild, idle: any, from: number, to: number)
	local scale, whole, cooldown = self.timeScale, self.block.cooldownTime, self.cooldown
	if self.items:total() > 0 then
		self.dumpAccum = Idle.counter(idle, self.dumpAccum, 1, scale, 1, from, to)
	end
	for pass = from + 1, to do
		if cooldown <= 0 then
			break
		end
		cooldown = Mathf.clamp(f32(cooldown - f32(f32(idle.deltas[pass % Idle.KEPT + 1] * scale) / whole)))
	end
	self.cooldown = cooldown
end

function LandingPadBuild.onRemoved(self: LandingPadBuild)
	Building.onRemoved(self)
	if LandingPad.keeper == self then
		-- The next is the first of those that are left, which may rest.
		LandingPad.keeper = nil
		Idle.wakeAll()
	end
end

function LandingPadBuild.accessible(self: LandingPadBuild): boolean
	local rules = Vars.state.rules
	--In custom games, this block can be configured by anyone except the player team; this allows for enemy builder AI to use it
	return rules.editor
		or rules.allowEditWorldProcessors
		or Vars.state:isCampaign()
		or rules.infiniteResources
		or (self.team ~= rules.defaultTeam and not rules.pvp and self.team ~= Team.derelict)
end

function LandingPadBuild.updateTimers(self: LandingPadBuild)
	local state = Vars.state
	local hi, lo = state.updateId // 4294967296 % 4294967296, state.updateId % 4294967296
	if state:isCampaign() and (LandingPad.lastUpdateIdHi ~= hi or LandingPad.lastUpdateIdLo ~= lo) then
		LandingPad.lastUpdateIdHi, LandingPad.lastUpdateIdLo = hi, lo
		LandingPad.keeper = self

		local info = state.rules.sector.info
		local imports = info:getImportRates(state:getPlanet())

		for _, item in Vars.content:items() do
			local importedPerFrame = f32(imports[item.id + 1] / 60)
			if importedPerFrame > 0 then
				-- This pad's capacity, whichever pad gets here first.
				local framesBetweenArrival = f32(self.block.itemCapacity / importedPerFrame)

				info.importCooldownTimers:increment(item, 0, f32(f32(1 / framesBetweenArrival) * Time.delta))
			else
				--nothing is being imported, so reset the timer
				info.importCooldownTimers:put(item, 0)
			end
		end

		LandingPad.waiting:each(function(item: any, pads: any)
			pads:removeAll(function(l: any): boolean
				return l.configField ~= item
			end)
			if pads.size > 0 then
				pads:sortFloatf(function(p: any): number
					return f32(p.priority)
				end)

				local first = pads:first()
				local head = pads:peek()

				Call.landingPadLanded(first.tile)

				--swap priorities, moving this block to the end of the list (if there is only one block waiting, this does nothing)
				first.priority, head.priority = head.priority, first.priority

				pads:clear()
			end
		end)
	end
end

function LandingPadBuild.draw(self: LandingPadBuild)
	Idle.settled(self)
	local block, x, y = self.block, self.x, self.y
	local size, liquidPad = block.size, block.liquidPad
	local podRegion = block.podRegion
	-- The field, not Block's method of the same name, which a nil field would find.
	local consumeLiquid = rawget(block, "consumeLiquid")
	if consumeLiquid ~= nil then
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
			consumeLiquid,
			f32(self.liquids:get(consumeLiquid) / block.liquidCapacity)
		)
	end

	(Building :: any).draw(self)

	local cooldown = self.cooldown
	if self.arriving ~= nil then
		local fin = Mathf.clamp(self.arrivingTimer)
		local fout = f32(1 - fin)
		local alpha = Interp.pow5Out(fin)
		local scale = (1 - alpha) * 1.3 + 1
		local cx = x
		local cy = y + Interp.pow4In(fout) * (100 + Mathf.randomSeedRange(Num.int32(self.id + 2), 30))

		local rotation = f32(fout * f32(90 + Mathf.randomSeedRange(self.id, 50)))

		Draw.z(Layer.effect + 0.001)

		Draw.color(Pal.engine)

		local rad = 0.15 + Interp.pow5Out(Mathf.slope(fin))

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

		scale *= podRegion:scl()
		local rw, rh = podRegion.width * scale, podRegion.height * scale

		Draw.alpha(alpha)
		Drawf.shadow(cx, cy, size * Vars.tilesize, fin)
		Draw.rect(podRegion, cx, cy, rw, rh, rotation)

		Tmp.v1:trns(225, Interp.pow3In(fout) * 250)

		Draw.z(Layer.flyingUnit + 1)
		Draw.color(0, 0, 0, f32(f32(0.22) * alpha))

		Draw.rect(podRegion, cx + Tmp.v1.x, cy + Tmp.v1.y, rw, rh, rotation)
	elseif cooldown > 0 then
		Drawf.shadow(x, y, size * Vars.tilesize, cooldown)
		Draw.alpha(cooldown)
		Draw.mixcol(Pal.accent, f32(1 - cooldown))
		Draw.rect(podRegion, x, y)
	end

	Draw.reset()
end

function LandingPadBuild.drawLight(self: LandingPadBuild)
	Idle.settled(self)
	Drawf.light(
		self.x,
		self.y,
		self.block.lightRadius,
		Pal.accent,
		Mathf.clamp(Num.max(self.cooldown, f32(self.arrivingTimer * 1.5)))
	)
end

function LandingPadBuild.updateTile(self: LandingPadBuild)
	self:updateTimers()

	local block = self.block
	local state = Vars.state
	local items, liquids = self.items, self.liquids
	local consumeLiquid, consumeLiquidAmount = block.consumeLiquid, block.consumeLiquidAmount

	if self.arriving ~= nil then
		if not Vars.headless then --pod particles
			local tsize = Interp.pow5Out(self.arrivingTimer)

			self.landParticleTimer = f32(self.landParticleTimer + f32(f32(tsize * Time.delta) / 2))
			if self.landParticleTimer >= 1 then
				self.tile:getLinkedTiles(function(t: any)
					if Mathf.chance(f32(0.1)) then
						local rotation = f32(self:angleTo(t:worldx(), t:worldy()) + Mathf.range(30))
						Fx.podLandDust:at(
							t:worldx(),
							t:worldy(),
							rotation,
							Tmp.c1:set(t:floor().mapColor):mul(f32(1.5 + Mathf.range(f32(0.15))))
						)
					end
				end)

				self.landParticleTimer = 0
			end
		end

		self.arrivingTimer = f32(self.arrivingTimer + f32(Time.delta / block.arrivalDuration))

		local toRemove = Num.min(
			f32(f32(consumeLiquidAmount / block.arrivalDuration) * Time.delta),
			f32(consumeLiquidAmount - self.liquidRemoved)
		)
		self.liquidRemoved = f32(self.liquidRemoved + toRemove)

		liquids:remove(consumeLiquid, toRemove)

		if Mathf.chanceDelta(f32(block.coolingEffectChance * Interp.pow5Out(self.arrivingTimer))) then
			block.coolingEffect:at(self)
		end

		if self.arrivingTimer >= 1 then
			--remove any leftovers to make sure it's precise
			liquids:remove(consumeLiquid, f32(consumeLiquidAmount - self.liquidRemoved))

			block.landEffect:at(self)
			Effect.shake(3, 3, self)

			items:set(self.arriving, block.itemCapacity)
			if not self:isFake() then
				--receiving items counts as "production" for now
				self:produced(self.arriving, block.itemCapacity)
				state:getSector().info:handleItemImport(self.arriving, block.itemCapacity)
			end

			self.arriving = nil
			self.arrivingTimer = 0
		end
	end

	local config = self.configField
	if items:total() > 0 then
		local _, vain = self:dumpAccumulate(if config == nil or items:get(config) ~= items:total() then nil else config)
		refused = if vain then self.id else -1
	end

	if self.arriving == nil then
		self.cooldown = f32(self.cooldown - f32(self:delta() / block.cooldownTime))
		self.cooldown = Mathf.clamp(self.cooldown)
	end

	if
		config ~= nil
		and (self:isFake() or (state:isCampaign() and not state:getPlanet().campaignRules.legacyLaunchPads))
	then
		if
			self.cooldown <= 0
			and self.efficiency > 0
			and items:total() == 0
			and (
				self:isFake()
				or (
					state.rules.sector.info:getImportRate(state:getPlanet(), config) > 0
					and state.rules.sector.info.importCooldownTimers:get(config, 0) >= 1
				)
			)
		then
			if self:isFake() then
				--there is no queue for enemy team blocks, it's all fake
				Call.landingPadLanded(self.tile)
			else
				--queue landing for next frame
				LandingPad.waiting
					:getProv(config, function(): any
						return Seq.new(false)
					end)
					:add(self)
			end
		end
	end
end

-- Whether this pad should receive items forever, essentially acting as an item source for maps.
function LandingPadBuild.isFake(self: LandingPadBuild): boolean
	return self.team ~= Vars.state.rules.defaultTeam or not Vars.state:isCampaign()
end

function LandingPadBuild.drawSelect(self: LandingPadBuild)
	self:drawItemSelection(self.configField)
end

function LandingPadBuild.getCursor(self: LandingPadBuild): any
	return if not self:accessible() then SystemCursor.arrow else (Building :: any).getCursor(self)
end

function LandingPadBuild.shouldShowConfigure(self: LandingPadBuild, _player: any): boolean
	return self:accessible()
end

function LandingPadBuild.onConfigureBuildTapped(self: LandingPadBuild, other: any): boolean
	if self == other or not self:accessible() then
		self:deselect()
		return false
	end

	return Building.onConfigureBuildTapped(self, other)
end

function LandingPadBuild.buildConfiguration(self: LandingPadBuild, into: any)
	local block, state = self.block, Vars.state
	ItemSelection.buildTable(block, into, Vars.content:items(), function(): any
		return self.configField
	end, function(value: any)
		self:configure(value)
	end, block.selectionRows, block.selectionColumns)

	if not OwnedCampaign.isGuest() and not self:isFake() then
		into:row()

		into:tableCons(function(t: any)
			t:background(Styles.black6)

			t:button(Icon.downOpen, Styles.clearNonei, 40, function()
				if self.configField == nil or not state:isCampaign() then
					return
				elseif OwnedCampaign.ask ~= nil then
					OwnedCampaign.ask({ type = "redirectExports", build = self })
				end

				for _, sector in state:getPlanet().sectors do
					if not self:canRedirectExports(sector) then
						continue
					end
					sector.info.destination = state:getSector()
					sector:saveInfo()
				end
				state:getSector().info:refreshImportRates(state:getPlanet())
			end)
				:disabledBoolf(function(_button: any): boolean
					return self.configField == nil
						or not state:isCampaign()
						or not state:getPlanet().sectors:containsBoolf(function(sector: any): boolean
							return self:canRedirectExports(sector)
						end)
				end)
				:tooltip("@sectors.redirect")
				:get()
		end)
			:fillX()
			:left()
	end
end

function LandingPadBuild.canRedirectExports(self: LandingPadBuild, sector: any): boolean
	return sector:hasBase()
		and sector ~= Vars.state:getSector()
		and sector.info:hasExport(self.configField)
		and sector.info.destination ~= Vars.state:getSector()
end

function LandingPadBuild.display(self: LandingPadBuild, into: any)
	(Building :: any).display(self, into)

	local state = Vars.state
	if not state:isCampaign() or OwnedCampaign.isGuest() or self.team ~= (Vars.player :: any).team or self:isFake() then
		return
	end

	into:row()
	into:label(function(): string
		if not state:isCampaign() or self:isFake() then
			return ""
		end

		local bundle: any = Core.bundle
		if state:getPlanet().campaignRules.legacyLaunchPads then
			return bundle:get("landingpad.legacy.disabled")
		end

		if self.configField == nil then
			return ""
		end

		local sources = 0
		local perSecond = 0
		for _, otherSector in state:getPlanet().sectors do
			if
				otherSector == state:getSector()
				or not otherSector:hasBase()
				or otherSector.info.destination ~= state:getSector()
			then
				continue
			end

			local amount = otherSector.info:getExport(self.configField)
			if amount <= 0 then
				continue
			end
			sources += 1
			perSecond = Num.f32(perSecond + amount)
		end

		local str = bundle:format("landing.sources", { if sources == 0 then bundle:get("none") else sources })
		if perSecond > 0 then
			str ..= "\n" .. bundle:format(
				"landing.import",
				{ self.configField:emoji(), Num.toInt(Num.f32(perSecond * 60)) }
			)
		end
		return str
	end)
		:pad(4)
		:wrap()
		:width(200)
		:left()
end

function LandingPadBuild.acceptItem(_self: LandingPadBuild, _source: any, _item: any): boolean
	return false
end
Idle.accepting(LandingPadBuild, Idle.never)

function LandingPadBuild.config(self: LandingPadBuild): any?
	return self.configField
end

function LandingPadBuild.version(_self: LandingPadBuild): number
	return 1
end

function LandingPadBuild.read(self: LandingPadBuild, read: any, revision: number)
	Building.read(self, read, revision)
	self.configField = TypeIO.readItem(read)
	self.priority = read:i()
	self.cooldown = read:f()

	if revision >= 1 then
		self.arriving = TypeIO.readItem(read)
		self.arrivingTimer = read:f()
		self.liquidRemoved = read:f()
	end
end

function LandingPadBuild.write(self: LandingPadBuild, write: any)
	Building.write(self, write)
	TypeIO.writeItem(write, self.configField)
	write:i(self.priority)
	write:f(self.cooldown)

	TypeIO.writeItem(write, self.arriving)
	write:f(self.arrivingTimer)
	write:f(self.liquidRemoved)
end

-- Upstream's server remote (Call.landingPadLanded).
function LandingPad.landingPadLanded(tile: any)
	if tile == nil or not Building.instanceOf(tile.build, LandingPadBuild) then
		return
	end
	tile.build:handleLanding()
end

-- Whether x is a LandingPad: its class, or a superclass of its class, is LandingPad.
function LandingPad.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LandingPad then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LandingPad
