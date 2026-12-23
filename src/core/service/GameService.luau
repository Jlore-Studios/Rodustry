--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/service/GameService.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a boulder is told by its class, since sounds aren't ported; what needs the player does nothing without one.

-- Interface for handling game service across multiple platforms: what achievements and stats a player has earned.
-- The default implementation keeps nothing. A host extends it to keep them (Roblox's badges and a data store, where
-- upstream's desktop version has Steam's), and calls init() once its game is set up.
--
-- The translation:
-- - Upstream's service is a client's, whose player is Vars.player. Rodustry's core runs on the server, where Vars.player
--   can be nil. Then what upstream asks of that player is false: a rule about the player's team, unit or core earns
--   nothing, and the rest work. (Java would throw.)
-- - Breaking a boulder is told in Java by the block's break sound, Sounds.rockBreak, which Prop sets. The port has no
--   sounds: isBoulder names the props that keep Prop's.
-- - A closure or Java's method reference is a Luau function, and the labelled block that looks for a circle of
--   conveyors is the function circles.
local AttributeCrafter: any = require("../world/blocks/production/AttributeCrafter")
local BuildVisibility = require("../world/meta/BuildVisibility")
local Blocks = require("../content/Blocks")
local Category = require("../type/Category")
local Conveyor: any = require("../world/blocks/distribution/Conveyor")
local Core = require("../arc/Core")
local CoreBlock: any = require("../world/blocks/storage/CoreBlock")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Groups = require("../gen/Groups")
local IntSet = require("../arc/struct/IntSet")
local Items = require("../content/Items")
local Liquids = require("../content/Liquids")
local MassDriverBolt: any = require("../entities/bullet/MassDriverBolt")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local ObjectSet = require("../arc/struct/ObjectSet")
local Planets = require("../content/Planets")
local Prop: any = require("../world/blocks/environment/Prop")
local SStat = require("./SStat")
local SectorPresets = require("../content/SectorPresets")
local Seq = require("../arc/struct/Seq")
local SolidPump: any = require("../world/blocks/production/SolidPump")
local TechTree: any = require("../content/TechTree")
local Timer = require("../arc/util/Timer")
local Turret: any = require("../world/blocks/defense/turrets/Turret")
local UnitTypes = require("../content/UnitTypes")
local Vars = require("../Vars")
local Wall: any = require("../world/blocks/defense/Wall")
local WobbleProp: any = require("../world/blocks/environment/WobbleProp")
local a: any = require("./Achievement")

local f32 = Num.f32
local Trigger = EventType.Trigger

local INT_MAX = 2147483647
-- Iconc.alphaaaa, the character of an icon that isn't among the interface's (Iconc.codes).
local ALPHAAAA = utf8.char(63146)

local GameService = {}
GameService.__index = GameService

export type GameService = any

function GameService.construct(self: GameService)
	self.tmpTiles = Seq.new()
	self.blocksBuilt = ObjectSet.new()
	self.unitsBuilt = ObjectSet.new()
	self.t5s = ObjectSet.new()
	self.checked = IntSet.new()

	self.allTransportSerpulo = nil :: { any }?
	self.allTransportErekir = nil :: { any }?
	self.allErekirBlocks = nil :: { any }?
	self.allSerpuloBlocks = nil :: { any }?
end

function GameService.new(): GameService
	local self = setmetatable({}, GameService)
	GameService.construct(self)
	return self
end

local default: GameService? = nil

-- The game's service: a host's (Vars.service), or the one that keeps nothing, upstream's own.
function GameService.current(): GameService
	default = default or GameService.new()
	return Vars.service or default
end

-- x instanceof Unit, or another entity made of a component (docs/ENTITY_COMPONENTS.md).
local function is(x: any, comp: string): boolean
	return type(x) == "table" and type(x.components) == "table" and x.components[comp] ~= nil
end

-- Math.round(float).
local function round(value: number): number
	return math.min(math.floor(value + 0.5), INT_MAX)
end

local function campaign(): boolean
	return Vars.state:isCampaign()
end

-- Whether `team` is the local player's.
local function isPlayerTeam(team: any): boolean
	return Vars.player ~= nil and Vars.player.team == team
end

-- Whether this block's break sound is a boulder's.
local function isBoulder(block: any): boolean
	return Obj.instanceOf(block, Prop) and not Obj.instanceOf(block, WobbleProp) and block ~= Blocks.sporeCluster
end

local function trigger(which: any, ach: any)
	Events.run(which, function()
		if campaign() then
			ach:complete()
		end
	end)
end

-- Begin listening for new achievement events, once the game service is activated. This can be called at any time, but
-- only once.
function GameService.init(self: GameService)
	if Vars.clientLoaded then
		self:registerEvents()
	else
		Events.on(EventType.ClientLoadEvent, function()
			self:registerEvents()
		end)
	end
end

function GameService.enabled(_self: GameService): boolean
	return false
end

function GameService.completeAchievement(_self: GameService, _name: string) end

function GameService.clearAchievement(_self: GameService, _name: string) end

function GameService.isAchieved(_self: GameService, _name: string): boolean
	return false
end

function GameService.getStat(_self: GameService, _name: string, def: number): number
	return def
end

function GameService.setStat(_self: GameService, _name: string, _amount: number) end

function GameService.storeStats(_self: GameService) end

function GameService.checkAllBlocks(self: GameService, ach: any, blocks: { any })
	for _, t in blocks do
		if not self.blocksBuilt:contains(t.name) then
			return
		end
	end
	ach:complete()
end

-- Whether four conveyors from this tile on lead back to it.
local function circles(checked: IntSet.IntSet, tile: any): boolean
	checked:clear()
	local current = tile
	for _ = 1, 4 do
		checked:add(current:pos())
		if current.build == nil then
			return false
		end
		local next = current:nearby(current.build.rotation)
		if next ~= nil and Conveyor.instanceOf(next:block()) then
			current = next
		else
			return false
		end
	end

	return current == tile and checked.size == 4
end

function GameService.registerEvents(self: GameService)
	local function shown(planet: any, pred: (any) -> boolean): { any }
		return Vars.content
			:blocks()
			:select(function(b: any): boolean
				return pred(b) and b:isOnPlanet(planet) and b:isVanilla() and b.buildVisibility == BuildVisibility.shown
			end)
			:toArray()
	end
	local function transports(b: any): boolean
		return b.category == Category.distribution
	end
	-- cores are ignored since they're upgrades and can be skipped
	local function buildable(b: any): boolean
		return b:synthetic() and not CoreBlock.instanceOf(b)
	end

	self.allTransportSerpulo = shown(Planets.serpulo, transports)
	self.allTransportErekir = shown(Planets.erekir, transports)

	self.allSerpuloBlocks = shown(Planets.serpulo, buildable)
	self.allErekirBlocks = shown(Planets.erekir, buildable)

	self.unitsBuilt = Core.settings:getJson("units-built", ObjectSet, "java.lang.String", ObjectSet.new)
	self.blocksBuilt = Core.settings:getJson("blocks-built", ObjectSet, "java.lang.String", ObjectSet.new)
	self.t5s = ObjectSet.with(
		UnitTypes.omura,
		UnitTypes.reign,
		UnitTypes.toxopid,
		UnitTypes.eclipse,
		UnitTypes.oct,
		UnitTypes.corvus
	)

	self:checkAllBlocks(a.allBlocksErekir, self.allErekirBlocks)
	self:checkAllBlocks(a.allBlocksSerpulo, self.allSerpuloBlocks)

	-- periodically check for various conditions
	local updateInterval = 2
	Timer.schedule(function()
		self:checkUpdate()
	end, updateInterval, updateInterval)

	if Items.thorium:isUnlocked() then
		a.obtainThorium:complete()
	end
	if Items.titanium:isUnlocked() then
		a.obtainTitanium:complete()
	end

	if SectorPresets.origin.sector:isCaptured() then
		a.completeErekir:complete()
	end

	if SectorPresets.planetaryTerminal.sector:isCaptured() then
		a.completeSerpulo:complete()
	end

	if Vars.mods ~= nil and Vars.mods:list().size > 0 then
		a.installMod:complete()
	end

	if Core.bundle:get("ok") == Blocks.router:emoji() .. Blocks.router:emoji() then
		a.routerLanguage:complete()
	end

	if not Planets.serpulo.sectors:containsBoolf(function(s: any): boolean
		return not s:isCaptured()
	end) then
		a.captureAllSectors:complete()
	end

	Events.run(Trigger.openConsole, function()
		a.openConsole:complete()
	end)

	Events.run(Trigger.unitCommandAttack, function()
		if campaign() then
			a.issueAttackCommand:complete()
		end
	end)

	Events.on(EventType.UnitDestroyEvent, function(e)
		if campaign() then
			if Vars.player ~= nil and e.unit.team ~= Vars.player.team then
				SStat.unitsDestroyed:add()

				if e.unit:isBoss() then
					SStat.bossesDefeated:add()
				end
			end
		end
	end)

	Events.on(EventType.TurnEvent, function()
		local total = 0
		for _, planet in Vars.content:planets() do
			for _, sec in planet.sectors do
				if sec:hasBase() then
					for _, v in sec.info.production:values() do
						if v.mean > 0 then
							total = f32(total + f32(v.mean * 60))
						end
					end
				end
			end
		end

		SStat.maxProduction:max(round(total))
	end)

	Events.run(Trigger.update, function()
		-- extremely lazy timer, I just don't care
		if campaign() and not a.hoverUnitLiquid:isAchieved() and Core.graphics:getFrameId() % 20 == 0 then
			local units = Vars.state.rules.defaultTeam:data():getUnits(UnitTypes.elude)
			if units ~= nil then
				for _, unit in units do
					if unit:floorOn().isLiquid then
						a.hoverUnitLiquid:complete()
						break
					end
				end
			end
		end

		local player = Vars.player
		if
			campaign()
			and player ~= nil
			and not player:dead()
			and player:unit().type.canBoost
			and player:unit().elevation >= 0.25
		then
			a.boostUnit:complete()
		end
	end)

	Events.run(Trigger.unitCommandBoost, function()
		if campaign() then
			a.boostUnit:complete()
		end
	end)

	Events.run(Trigger.newGame, function()
		Core.app:post(function()
			local player = Vars.player
			if campaign() and player ~= nil and player:core() ~= nil and player:core().items:total() >= 10 * 1000 then
				a.drop10kitems:complete()
			end
		end)
	end)

	Events.on(EventType.BuildingBulletDestroyEvent, function(e)
		local owner = e.bullet.owner
		if
			campaign()
			and e.build.block == Blocks.scatter
			and e.build.team == Vars.state.rules.waveTeam
			and is(owner, "UnitComp")
			and owner.type == UnitTypes.flare
			and isPlayerTeam(owner.team)
		then
			a.destroyScatterFlare:complete()
		end
	end)

	Events.on(EventType.BlockBuildEndEvent, function(e)
		if
			campaign()
			and Vars.state.rules.sector == SectorPresets.groundZero.sector
			and e.tile:block() == Blocks.coreNucleus
		then
			a.nucleusGroundZero:complete()
		end
	end)

	Events.on(EventType.BlockBuildEndEvent, function(e)
		if campaign() and e.unit ~= nil and e.unit.team == Vars.state.rules.defaultTeam and not e.breaking then
			SStat.blocksBuilt:add()

			local block, build = e.tile:block(), e.tile.build

			if
				block == Blocks.router
				and build.proximity:containsBoolf(function(t: any): boolean
					return t.block == Blocks.router
				end)
			then
				a.chainRouters:complete()
			end

			if block == Blocks.groundFactory then
				a.buildGroundFactory:complete()
			end

			if
				(Obj.instanceOf(build, AttributeCrafter.AttributeCrafterBuild) and build.attrsum > 0)
				or (Obj.instanceOf(build, SolidPump.SolidPumpBuild) and build.boost > 0)
			then
				a.boostBuildingFloor:complete()
			end

			if not a.allTransportOneMap:isAchieved() then
				local allTransports = if Vars.state.rules.sector.planet == Planets.erekir
					then self.allTransportErekir
					else self.allTransportSerpulo
				local all = true
				for _, transport in allTransports do
					if Vars.state.rules.defaultTeam:data():getCount(transport) == 0 then
						all = false
						break
					end
				end
				if all then
					a.allTransportOneMap:complete()
				end
			end

			if block == Blocks.mendProjector then
				a.buildMendProjector:complete()
			end
			if block == Blocks.overdriveProjector then
				a.buildOverdriveProjector:complete()
			end

			if block == Blocks.waterExtractor then
				if
					e.tile:getLinkedTiles(self.tmpTiles):containsBoolf(function(t: any): boolean
						return t:floor().liquidDrop == Liquids.water
					end)
				then
					a.buildWexWater:complete()
				end
			end

			if self.blocksBuilt:add(block.name) then
				if Vars.state.rules.sector.planet == Planets.erekir then
					self:checkAllBlocks(a.allBlocksErekir, self.allErekirBlocks)
				else
					self:checkAllBlocks(a.allBlocksSerpulo, self.allSerpuloBlocks)
				end

				if
					self.blocksBuilt:contains("meltdown")
					and self.blocksBuilt:contains("spectre")
					and self.blocksBuilt:contains("foreshadow")
				then
					a.buildMeltdownSpectre:complete()
				end

				self:save()
			end

			if not a.circleConveyor:isAchieved() and Conveyor.instanceOf(block) then
				if circles(self.checked, e.tile) then
					a.circleConveyor:complete()
				end
			end
		end

		if campaign() and e.unit ~= nil and e.unit:isLocal() and e.breaking then
			if isBoulder(e.tile:block()) then
				SStat.bouldersDeconstructed:add()
			end
		end
	end)

	Events.on(EventType.TurnEvent, function()
		local total = 0
		for _, planet in Vars.content:planets() do
			for _, sector in planet.sectors do
				if sector:hasBase() then
					total = Num.int32(total + sector:items().total)
				end
			end
		end

		SStat.totalCampaignItems:max(total)
	end)

	Events.on(EventType.SectorLaunchLoadoutEvent, function(e)
		if e.sector.planet == Planets.serpulo and not Vars.schematics:isDefaultLoadout(e.loadout) then
			a.launchCoreSchematic:complete()
		end
	end)

	local function countUnitTypes()
		SStat.unitTypesBuilt:max(Vars.content:units():count(function(u: any): boolean
			return self.unitsBuilt:contains(u.name) and not u:isHidden()
		end))
		self:save()
	end

	Events.on(EventType.UnitCreateEvent, function(e)
		if campaign() and e.unit.team == Vars.state.rules.defaultTeam then
			if self.unitsBuilt:add(e.unit.type.name) then
				countUnitTypes()
			end

			if self.t5s:contains(e.unit.type) then
				a.buildT5:complete()
			end
		end
	end)

	Events.on(EventType.SaveLoadEvent, function()
		Core.app:post(function()
			Core.app:post(function()
				if campaign() then
					local added = false
					for _, type in Vars.content:units() do
						local all = Vars.state.rules.defaultTeam:data():getUnits(type)
						if all ~= nil and all.size > 0 then
							if self.t5s:contains(type) then
								a.buildT5:complete()
							end

							if self.unitsBuilt:add(type.name) then
								added = true
							end
						end
					end

					if added then
						countUnitTypes()
					end
				end
			end)
		end)
	end)

	Events.on(EventType.UnitControlEvent, function(e)
		local unit = e.unit
		if is(unit, "BlockUnitComp") and unit.tile.block == Blocks.router then
			a.becomeRouter:complete()
		end

		if is(unit, "BlockUnitComp") and Obj.instanceOf(unit.tile, Turret.TurretBuild) then
			a.controlTurret:complete()
		end
	end)

	Events.on(EventType.SchematicCreateEvent, function()
		SStat.schematicsCreated:add()
	end)

	Events.on(EventType.BlockDestroyEvent, function(e)
		if campaign() and Vars.player ~= nil and e.tile:team() ~= Vars.player.team then
			SStat.blocksDestroyed:add()
		end
	end)

	Events.on(EventType.MapMakeEvent, function()
		SStat.mapsMade:add()
	end)

	Events.on(EventType.MapPublishEvent, function()
		SStat.mapsPublished:add()
	end)

	Events.on(EventType.UnlockEvent, function(e)
		if e.content == Items.thorium then
			a.obtainThorium:complete()
		end
		if e.content == Items.titanium then
			a.obtainTitanium:complete()
		end
	end)

	Events.run(Trigger.openWiki, function()
		a.openWiki:complete()
	end)

	Events.run(Trigger.importMod, function()
		a.installMod:complete()
	end)

	Events.run(Trigger.exclusionDeath, function()
		a.dieExclusion:complete()
	end)

	Events.on(EventType.UnitDrownEvent, function(e)
		if campaign() and e.unit:isPlayer() then
			a.drown:complete()
		end
	end)

	trigger(Trigger.impactPower, a.powerupImpactReactor)

	trigger(Trigger.flameAmmo, a.useFlameAmmo)

	trigger(Trigger.turretCool, a.coolTurret)

	trigger(Trigger.suicideBomb, a.suicideBomb)

	trigger(Trigger.blastGenerator, a.blastGenerator)

	trigger(Trigger.forceProjectorBreak, a.breakForceProjector)

	trigger(Trigger.neoplasmReact, a.neoplasmWater)

	trigger(Trigger.shockwaveTowerUse, a.shockwaveTowerUse)

	Events.run(Trigger.enablePixelation, function()
		a.enablePixelation:complete()
	end)

	Events.run(Trigger.thoriumReactorOverheat, function()
		if campaign() then
			SStat.reactorsOverheated:add()
		end
	end)

	Events.on(EventType.GeneratorPressureExplodeEvent, function(e)
		if campaign() and e.build.block == Blocks.neoplasiaReactor then
			a.neoplasiaExplosion:complete()
		end
	end)

	trigger(Trigger.shock, a.shockWetEnemy)

	trigger(Trigger.blastFreeze, a.blastFrozenUnit)

	Events.on(EventType.UnitBulletDestroyEvent, function(e)
		if Vars.state:isCampaign() and isPlayerTeam(e.bullet.team) then
			local owner = e.bullet.owner
			if Obj.instanceOf(owner, Wall.WallBuild) then
				a.killEnemyPhaseWall:complete()
			end

			if
				e.unit.type == UnitTypes.eclipse
				and Obj.instanceOf(owner, Turret.TurretBuild)
				and owner.block == Blocks.duo
			then
				a.killEclipseDuo:complete()
			end

			if Obj.instanceOf(e.bullet.type, MassDriverBolt) then
				a.killMassDriver:complete()
			end
		end
	end)

	Events.on(EventType.LaunchItemEvent, function()
		if campaign() then
			a.launchItemPad:complete()
		end
	end)

	Events.on(EventType.PickupEvent, function(e)
		if e.carrier:isPlayer() and campaign() and e.unit ~= nil and self.t5s:contains(e.unit.type) then
			a.pickupT5:complete()
		end
	end)

	Events.on(EventType.UnitCreateEvent, function(e)
		if campaign() and isPlayerTeam(e.unit.team) then
			SStat.unitsBuilt:add()
		end
	end)

	Events.on(EventType.SectorLaunchEvent, function()
		SStat.timesLaunched:add()
	end)

	Events.on(EventType.LaunchItemEvent, function(e)
		SStat.itemsLaunched:add(e.stack.amount)
	end)

	Events.on(EventType.WaveEvent, function()
		if campaign() then
			SStat.maxWavesSurvived:max(Vars.state.wave)

			-- TODO: remove (263 is uniquely broken)
			if
				Vars.state.stats.buildingsBuilt == 0
				and Vars.state.wave >= 10
				and not (
					Vars.state:getSector() ~= nil
					and Vars.state:getPlanet() == Planets.serpulo
					and Vars.state:getSector().id == 263
				)
			then
				a.survive10WavesNoBlocks:complete()
			end
		end
	end)

	Events.on(EventType.PlayerJoin, function()
		if Vars.net:server() then
			SStat.maxPlayersServer:max(Groups.player:size())
		end
	end)

	local function checkUnlocks()
		if Blocks.router:isUnlocked() then
			a.researchRouter:complete()
		end

		if not TechTree.all:containsBoolf(function(t: any): boolean
			return t.content:locked()
		end) then
			a.researchAll:complete()
		end

		if Blocks.microProcessor:isUnlocked() then
			a.researchLogic:complete()
		end
	end

	-- check unlocked stuff on load as well
	Events.on(EventType.ResearchEvent, checkUnlocks)
	Events.on(EventType.UnlockEvent, checkUnlocks)

	checkUnlocks()

	Events.on(EventType.WinEvent, function()
		if Vars.state.rules.pvp then
			SStat.pvpsWon:add()
		end
	end)

	Events.on(EventType.ClientPreConnectEvent, function(e)
		if
			e.host ~= nil
			and string.sub(e.host.address, 1, 6) ~= "steam:"
			and string.sub(e.host.address, 1, 4) ~= "192."
		then
			a.joinCommunityServer:complete()
		end
	end)

	Events.on(EventType.SectorCaptureEvent, function(e)
		local playing = e.sector:isBeingPlayed() or Vars.net:client()
		if playing then
			if Vars.state.wave <= 5 and Vars.state.rules.attackMode then
				a.defeatAttack5Waves:complete()
			end

			if Vars.state.stats.buildingsDestroyed == 0 then
				a.captureNoBlocksBroken:complete()
			end
		end

		if Vars.state.rules.attackMode then
			SStat.attacksWon:add()
		end

		if not playing then
			a.captureBackground:complete()
		end

		local planet, sectorPreset = e.sector.planet, e.sector.preset
		if
			planet == Planets.serpulo
			and not planet.sectors:containsBoolf(function(s: any): boolean
				return not s:hasBase()
			end)
		then
			a.captureAllSectors:complete()
		end

		if planet == Planets.erekir and sectorPreset ~= nil and sectorPreset.isLastSector then
			a.completeErekir:complete()
		end

		if planet == Planets.serpulo and sectorPreset ~= nil and sectorPreset.isLastSector then
			a.completeSerpulo:complete()
		end

		-- TODO wrong
		if planet == Planets.serpulo then
			SStat.sectorsControlled:set(planet.sectors:count(function(s: any): boolean
				return s:hasBase()
			end))
		end
	end)

	Events.on(EventType.PayloadDropEvent, function(e)
		if
			campaign()
			and e.unit ~= nil
			and e.carrier.team == Vars.state.rules.defaultTeam
			and Vars.state.rules.waveTeam:cores():containsBoolf(function(c: any): boolean
				return c:within(e.unit, Vars.state.rules.enemyCoreBuildRadius)
			end)
		then
			a.dropUnitsCoreZone:complete()
		end
	end)

	Events.on(EventType.ClientChatEvent, function(e)
		if string.find(e.message, ALPHAAAA, 1, true) ~= nil then
			a.useAnimdustryEmoji:complete()
		end
	end)
end

function GameService.checkUpdate(_self: GameService)
	-- stat increments are batched, since they can happen many times per frame (e.g. building/destroying blocks)
	SStat.flushAll()

	if campaign() and Vars.player ~= nil then
		local team = Vars.player.team

		SStat.maxUnitActive:max(Groups.unit:count(function(t: any): boolean
			return t.team == team
		end))

		if
			Groups.unit:count(function(u: any): boolean
				return u.type == UnitTypes.poly and u.team == team
			end) >= 10
		then
			a.active10Polys:complete()
		end

		for _, entity in team:cores() do
			if
				not Vars.content:items():containsBoolf(function(i: any): boolean
					return i:isOnPlanet(Vars.state:getPlanet()) and entity.items:get(i) < entity.block.itemCapacity
				end)
			then
				a.fillCoreAllCampaign:complete()
				break
			end
		end

		for _, up in Groups.powerGraph do
			local graph = up.graph
			if graph.all.size > 1 and graph.all:first().team == team and graph:hasPowerBalanceSamples() then
				local balance = f32(graph:getPowerBalance() * 60)

				if balance < -10000 then
					a.negative10kPower:complete()
				end
				if balance > 100000 then
					a.positive100kPower:complete()
				end
				if graph:getBatteryStored() > 1000000 then
					a.store1milPower:complete()
				end
			end
		end
	end
end

function GameService.save(self: GameService)
	Core.settings:putJson("units-built", "java.lang.String", self.unitsBuilt)
	Core.settings:putJson("blocks-built", "java.lang.String", self.blocksBuilt)
end

return GameService
