--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/campaign/LandingPad.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, init's liquid consumer, the item config, setStats and the bar slots; no building.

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
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LandingPadBuild, upstream's inner class, comes with
--     the buildings, and with it the landing, the import timers and its
--     saved state; landingPadLanded, upstream's server remote, starts a
--     building's landing, so it errors on a tile until then. The config
--     handler's planet read is GameState.getPlanet, which errors past
--     its accessible check until the planet lands there.
--   - The land sound is nil, as every block's sounds are, and the pod
--     region stays nil.
local Block = require("../../Block")
local ConsumeLiquid = require("../../consumers/ConsumeLiquid")
local EventType = require("../../../game/EventType")
local Events = require("../../../arc/Events")
local Fx = require("../../../content/Fx")
local Item = require("../../../type/Item")
local Liquids = require("../../../content/Liquids")
local Num = require("../../../java/Num")
local ObjectMap = require("../../../arc/struct/ObjectMap")
local Pal = require("../../../graphics/Pal")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local f32 = Num.f32

local LandingPad = setmetatable({}, Block)
LandingPad.__index = LandingPad

export type LandingPad = any

LandingPad.waiting = ObjectMap.new()
LandingPad.lastUpdateIdHi = 4294967295
LandingPad.lastUpdateIdLo = 4294967295

Events.on(EventType.ResetEvent, function(_e: any)
	LandingPad.waiting:clear()
	LandingPad.lastUpdateIdHi = 4294967295
	LandingPad.lastUpdateIdLo = 4294967295
end)

local function notPorted(what: string): never
	error(`LandingPad: not yet ported ({what})`, 3)
end

-- The campaign's planet: GameState.getPlanet, which needs the world.
local function getPlanet(): any
	return notPorted("GameState.getPlanet")
end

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
	self.landSound = nil -- Sounds.padLand (sounds aren't ported)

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
		if not build:accessible() or not item:isOnPlanet(getPlanet()) or not item:unlockedNow() then
			return
		end

		build.config = item
	end)

	self:configClear(function(build: any)
		if not build:accessible() then
			return
		end

		build.config = nil
	end)
end

function LandingPad.new(name: string): LandingPad
	local self = setmetatable({}, LandingPad)
	LandingPad.construct(self, name)
	return self
end

function LandingPad.init(self: LandingPad)
	local consumer = ConsumeLiquid.new(self.consumeLiquid, self.consumeLiquidAmount)
	consumer.build = function(_consumer: any, _build: any, _table: any)
		error("ConsumeLiquid: not yet ported (UI)", 2)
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
	self:addBar("cooldown", function(_entity: any): any
		return notPorted("UI")
	end)
end

function LandingPad.setStats(self: LandingPad)
	Block.setStats(self)

	self.stats:add(Stat.cooldownTime, f32(f32(self.cooldownTime + self.arrivalDuration) / 60), StatUnit.seconds)
end

function LandingPad.outputsItems(_self: LandingPad): boolean
	return true
end

-- Upstream's @Remote server call: the tile's LandingPadBuild handles the landing.
function LandingPad.landingPadLanded(tile: any)
	if tile == nil then
		return
	end
	notPorted("buildings")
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
