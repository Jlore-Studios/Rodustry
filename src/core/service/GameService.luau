--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/service/GameService.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a host overrides its methods by a subclass or on the object.

-- Interface for handling game service across multiple platforms. The default implementation does nothing.
--
-- The translation:
-- - Upstream's desktop launcher makes a subclass for Steam. A host with achievements of its own does the same, and sets
--   Vars.service to it: complete an achievement by its name, keep each stat's number, and say it is enabled.
-- - A listener asks what an entity is by its component (EntityProcess.is): Java's instanceof Unit is "UnitComp".
local Achievement = require("./Achievement")
local Core = require("../arc/Core")
local EntityProcess = require("../entities/EntityProcess")
local EventType = require("../game/EventType") :: any
local Events = require("../arc/Events")
local Groups = require("../gen/Groups")
local IntSet = require("../arc/struct/IntSet")
local Num = require("../java/Num")
local ObjectSet = require("../arc/struct/ObjectSet")
local SStat = require("./SStat")
local Seq = require("../arc/struct/Seq")
local Sounds = require("../gen/Sounds")
local Timer = require("../arc/util/Timer")
local lazy = require("../java/lazy")

local f32, int32 = Num.f32, Num.int32

local GameService = {}
GameService.__index = GameService

export type GameService = any

-- Vars makes a GameService as it loads, and the content needs Vars.
local vars = lazy(function(): any
	return (require :: any)("../Vars")
end)

local Trigger = EventType.Trigger

-- Iconc.alphaaaa: the character that upstream's icons.properties gives the icon of that name.
local ALPHAAAA = utf8.char(63146)

function GameService.construct(self: GameService)
	self.tmpTiles = Seq.new()
	self.blocksBuilt, self.unitsBuilt = ObjectSet.new(), ObjectSet.new()
	self.t5s = ObjectSet.new()
	self.checked = IntSet.new()

	self.allTransportSerpulo = nil
	self.allTransportErekir = nil
	self.allErekirBlocks = nil
	self.allSerpuloBlocks = nil
end

function GameService.new(): GameService
	local self = setmetatable({}, GameService)
	GameService.construct(self)
	return self
end

local registerEvents: (self: GameService) -> ()

-- Begin listening for new achievement events, once the game service is activated. This can be called at any time, but
-- only once.
function GameService.init(self: GameService)
	if vars().clientLoaded then
		registerEvents(self)
	else
		Events.on(EventType.ClientLoadEvent, function()
			registerEvents(self)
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

local function campaign(): boolean
	return vars().state:isCampaign()
end

local function checkAllBlocks(self: GameService, ach: any, blocks: { any })
	for _, block in blocks do
		if not self.blocksBuilt:contains(block.name) then
			return
		end
	end
	ach:complete()
end

local function save(self: GameService)
	Core.settings:putJson("units-built", "java.lang.String", self.unitsBuilt)
	Core.settings:putJson("blocks-built", "java.lang.String", self.blocksBuilt)
end

local function onTrigger(trigger: any, ach: any)
	Events.run(trigger, function()
		if campaign() then
			ach:complete()
		end
	end)
end

local function completes(ach: any): () -> ()
	return function()
		ach:complete()
	end
end

local function isUnit(x: any): boolean
	return EntityProcess.is(x, "UnitComp")
end

local function checkUpdate()
	-- stat increments are batched, since they can happen many times per frame (e.g. building/destroying blocks)
	SStat.flushAll()

	if campaign() then
		local Vars = vars()
		local UnitTypes = (require :: any)("../content/UnitTypes")
		local player, state = Vars.player, Vars.state

		SStat.maxUnitActive:max(Groups.unit:count(function(t: any): boolean
			return t.team == player.team
		end))

		if
			Groups.unit:count(function(u: any): boolean
				return u.type == UnitTypes.poly and u.team == player.team
			end) >= 10
		then
			Achievement.active10Polys:complete()
		end

		for _, entity in player.team:cores() do
			if
				not Vars.content:items():containsBoolf(function(i: any): boolean
					return i:isOnPlanet(state:getPlanet()) and entity.items:get(i) < entity.block.itemCapacity
				end)
			then
				Achievement.fillCoreAllCampaign:complete()
				break
			end
		end

		for _, up in Groups.powerGraph do
			local graph = up.graph
			if graph.all.size > 1 and graph.all:first().team == player.team and graph:hasPowerBalanceSamples() then
				local balance = f32(graph:getPowerBalance() * 60)

				if balance < -10_000 then
					Achievement.negative10kPower:complete()
				end
				if balance > 100_000 then
					Achievement.positive100kPower:complete()
				end
				if graph:getBatteryStored() > 1_000_000 then
					Achievement.store1milPower:complete()
				end
			end
		end
	end
end

function registerEvents(self: GameService)
	local Vars = vars()
	local AttributeCrafter = (require :: any)("../world/blocks/production/AttributeCrafter")
	local Blocks = (require :: any)("../content/Blocks")
	local BuildVisibility = (require :: any)("../world/meta/BuildVisibility")
	local Building = (require :: any)("../entities/Building")
	local Category = (require :: any)("../type/Category")
	local Conveyor = (require :: any)("../world/blocks/distribution/Conveyor")
	local CoreBlock = (require :: any)("../world/blocks/storage/CoreBlock")
	local Items = (require :: any)("../content/Items")
	local Liquids = (require :: any)("../content/Liquids")
	local MassDriverBolt = (require :: any)("../entities/bullet/MassDriverBolt")
	local Planets = (require :: any)("../content/Planets")
	local SectorPresets = (require :: any)("../content/SectorPresets")
	local SolidPump = (require :: any)("../world/blocks/production/SolidPump")
	local TechTree = (require :: any)("../content/TechTree")
	local Turret = (require :: any)("../world/blocks/defense/turrets/Turret")
	local UnitTypes = (require :: any)("../content/UnitTypes")
	local Wall = (require :: any)("../world/blocks/defense/Wall")

	-- Java's instanceof, for a block, a building or a bullet's type.
	local instanceOf = Building.instanceOf
	local content = Vars.content

	local function transportOn(planet: any): { any }
		return content
			:blocks()
			:select(function(b: any): boolean
				return b.category == Category.distribution
					and b:isOnPlanet(planet)
					and b:isVanilla()
					and b.buildVisibility == BuildVisibility.shown
			end)
			:toArray()
	end

	-- cores are ignored since they're upgrades and can be skipped
	local function blocksOn(planet: any): { any }
		return content
			:blocks()
			:select(function(b: any): boolean
				return b:synthetic()
					and b:isOnPlanet(planet)
					and b:isVanilla()
					and not instanceOf(b, CoreBlock)
					and b.buildVisibility == BuildVisibility.shown
			end)
			:toArray()
	end

	self.allTransportSerpulo = transportOn(Planets.serpulo)
	self.allTransportErekir = transportOn(Planets.erekir)

	self.allSerpuloBlocks = blocksOn(Planets.serpulo)
	self.allErekirBlocks = blocksOn(Planets.erekir)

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

	checkAllBlocks(self, Achievement.allBlocksErekir, self.allErekirBlocks)
	checkAllBlocks(self, Achievement.allBlocksSerpulo, self.allSerpuloBlocks)

	-- periodically check for various conditions
	local updateInterval = 2
	Timer.schedule(checkUpdate, updateInterval, updateInterval)

	if Items.thorium:isUnlocked() then
		Achievement.obtainThorium:complete()
	end
	if Items.titanium:isUnlocked() then
		Achievement.obtainTitanium:complete()
	end

	if SectorPresets.origin.sector:isCaptured() then
		Achievement.completeErekir:complete()
	end

	if SectorPresets.planetaryTerminal.sector:isCaptured() then
		Achievement.completeSerpulo:complete()
	end

	if Vars.mods ~= nil and Vars.mods:list().size > 0 then
		Achievement.installMod:complete()
	end

	if Core.bundle:get("ok") == Blocks.router:emoji() .. Blocks.router:emoji() then
		Achievement.routerLanguage:complete()
	end

	if not Planets.serpulo.sectors:containsBoolf(function(s: any): boolean
		return not s:isCaptured()
	end) then
		Achievement.captureAllSectors:complete()
	end

	Events.run(Trigger.openConsole, completes(Achievement.openConsole))

	onTrigger(Trigger.unitCommandAttack, Achievement.issueAttackCommand)

	Events.on(EventType.UnitDestroyEvent, function(e: any)
		if campaign() then
			if e.unit.team ~= Vars.player.team then
				SStat.unitsDestroyed:add()

				if e.unit:isBoss() then
					SStat.bossesDefeated:add()
				end
			end
		end
	end)

	Events.on(EventType.TurnEvent, function()
		local total = 0
		for _, planet in content:planets() do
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

		SStat.maxProduction:max(math.clamp(Num.roundLong(total), -2 ^ 31, 2 ^ 31 - 1))
	end)

	Events.run(Trigger.update, function()
		-- extremely lazy timer, I just don't care
		if
			campaign()
			and not Achievement.hoverUnitLiquid:isAchieved()
			and Num.imod(Core.graphics:getFrameId(), 20) == 0
		then
			local units = Vars.state.rules.defaultTeam:data():getUnits(UnitTypes.elude)
			if units ~= nil then
				for _, unit in units do
					if unit:floorOn().isLiquid then
						Achievement.hoverUnitLiquid:complete()
						break
					end
				end
			end
		end

		local player = Vars.player
		if campaign() and not player:dead() and player:unit().type.canBoost and player:unit().elevation >= 0.25 then
			Achievement.boostUnit:complete()
		end
	end)

	onTrigger(Trigger.unitCommandBoost, Achievement.boostUnit)

	Events.run(Trigger.newGame, function()
		Core.app:post(function()
			local player = Vars.player
			if campaign() and player:core() ~= nil and player:core().items:total() >= 10 * 1000 then
				Achievement.drop10kitems:complete()
			end
		end)
	end)

	Events.on(EventType.BuildingBulletDestroyEvent, function(e: any)
		local u = e.bullet.owner
		if
			campaign()
			and e.build.block == Blocks.scatter
			and e.build.team == Vars.state.rules.waveTeam
			and isUnit(u)
			and u.type == UnitTypes.flare
			and u.team == Vars.player.team
		then
			Achievement.destroyScatterFlare:complete()
		end
	end)

	Events.on(EventType.BlockBuildEndEvent, function(e: any)
		if
			campaign()
			and Vars.state.rules.sector == SectorPresets.groundZero.sector
			and e.tile:block() == Blocks.coreNucleus
		then
			Achievement.nucleusGroundZero:complete()
		end
	end)

	Events.on(EventType.BlockBuildEndEvent, function(e: any)
		local state = Vars.state
		if campaign() and e.unit ~= nil and e.unit.team == state.rules.defaultTeam and not e.breaking then
			SStat.blocksBuilt:add()

			if
				e.tile:block() == Blocks.router
				and e.tile.build.proximity:containsBoolf(function(t: any): boolean
					return t.block == Blocks.router
				end)
			then
				Achievement.chainRouters:complete()
			end

			if e.tile:block() == Blocks.groundFactory then
				Achievement.buildGroundFactory:complete()
			end

			local build = e.tile.build
			if
				(instanceOf(build, AttributeCrafter.AttributeCrafterBuild) and build.attrsum > 0)
				or (instanceOf(build, SolidPump.SolidPumpBuild) and build.boost > 0)
			then
				Achievement.boostBuildingFloor:complete()
			end

			if not Achievement.allTransportOneMap:isAchieved() then
				local allTransports = if state.rules.sector.planet == Planets.erekir
					then self.allTransportErekir
					else self.allTransportSerpulo
				local all = true
				for _, block in allTransports do
					if state.rules.defaultTeam:data():getCount(block) == 0 then
						all = false
						break
					end
				end
				if all then
					Achievement.allTransportOneMap:complete()
				end
			end

			if e.tile:block() == Blocks.mendProjector then
				Achievement.buildMendProjector:complete()
			end
			if e.tile:block() == Blocks.overdriveProjector then
				Achievement.buildOverdriveProjector:complete()
			end

			if e.tile:block() == Blocks.waterExtractor then
				if
					e.tile:getLinkedTiles(self.tmpTiles):containsBoolf(function(t: any): boolean
						return t:floor().liquidDrop == Liquids.water
					end)
				then
					Achievement.buildWexWater:complete()
				end
			end

			if self.blocksBuilt:add(e.tile:block().name) then
				if state.rules.sector.planet == Planets.erekir then
					checkAllBlocks(self, Achievement.allBlocksErekir, self.allErekirBlocks)
				else
					checkAllBlocks(self, Achievement.allBlocksSerpulo, self.allSerpuloBlocks)
				end

				if
					self.blocksBuilt:contains("meltdown")
					and self.blocksBuilt:contains("spectre")
					and self.blocksBuilt:contains("foreshadow")
				then
					Achievement.buildMeltdownSpectre:complete()
				end

				save(self)
			end

			if not Achievement.circleConveyor:isAchieved() and instanceOf(e.tile:block(), Conveyor) then
				local checked = self.checked
				checked:clear()
				local current = e.tile
				local circles = true
				for _ = 0, 3 do
					checked:add(current:pos())
					if current.build == nil then
						circles = false
						break
					end
					local next = current:nearby(current.build.rotation)
					if next ~= nil and instanceOf(next:block(), Conveyor) then
						current = next
					else
						circles = false
						break
					end
				end

				if circles and current == e.tile and checked.size == 4 then
					Achievement.circleConveyor:complete()
				end
			end
		end

		if campaign() and e.unit ~= nil and e.unit:isLocal() and e.breaking then
			-- hacky way of testing for boulders without string contains/endsWith
			if e.tile:block().breakSound == Sounds.rockBreak then
				SStat.bouldersDeconstructed:add()
			end
		end
	end)

	Events.on(EventType.TurnEvent, function()
		local total = 0
		for _, planet in content:planets() do
			for _, sector in planet.sectors do
				if sector:hasBase() then
					total = int32(total + sector:items().total)
				end
			end
		end

		SStat.totalCampaignItems:max(total)
	end)

	Events.on(EventType.SectorLaunchLoadoutEvent, function(e: any)
		if e.sector.planet == Planets.serpulo and not Vars.schematics:isDefaultLoadout(e.loadout) then
			Achievement.launchCoreSchematic:complete()
		end
	end)

	local function countTypes(): number
		return content:units():count(function(u: any): boolean
			return self.unitsBuilt:contains(u.name) and not u:isHidden()
		end)
	end

	Events.on(EventType.UnitCreateEvent, function(e: any)
		if campaign() and e.unit.team == Vars.state.rules.defaultTeam then
			if self.unitsBuilt:add(e.unit.type.name) then
				SStat.unitTypesBuilt:max(countTypes())
				save(self)
			end

			if self.t5s:contains(e.unit.type) then
				Achievement.buildT5:complete()
			end
		end
	end)

	Events.on(EventType.SaveLoadEvent, function()
		Core.app:post(function()
			Core.app:post(function()
				if campaign() then
					local added = false
					for _, type in content:units() do
						local all = Vars.state.rules.defaultTeam:data():getUnits(type)
						if all ~= nil and all.size > 0 then
							if self.t5s:contains(type) then
								Achievement.buildT5:complete()
							end

							if self.unitsBuilt:add(type.name) then
								added = true
							end
						end
					end

					if added then
						SStat.unitTypesBuilt:max(countTypes())
						save(self)
					end
				end
			end)
		end)
	end)

	Events.on(EventType.UnitControlEvent, function(e: any)
		local isBlockUnit = EntityProcess.is(e.unit, "BlockUnitComp")
		if isBlockUnit and e.unit.tile.block == Blocks.router then
			Achievement.becomeRouter:complete()
		end

		if isBlockUnit and instanceOf(e.unit.tile, Turret.TurretBuild) then
			Achievement.controlTurret:complete()
		end
	end)

	Events.on(EventType.SchematicCreateEvent, function()
		SStat.schematicsCreated:add()
	end)

	Events.on(EventType.BlockDestroyEvent, function(e: any)
		if campaign() and e.tile:team() ~= Vars.player.team then
			SStat.blocksDestroyed:add()
		end
	end)

	Events.on(EventType.MapMakeEvent, function()
		SStat.mapsMade:add()
	end)

	Events.on(EventType.MapPublishEvent, function()
		SStat.mapsPublished:add()
	end)

	Events.on(EventType.UnlockEvent, function(e: any)
		if e.content == Items.thorium then
			Achievement.obtainThorium:complete()
		end
		if e.content == Items.titanium then
			Achievement.obtainTitanium:complete()
		end
	end)

	Events.run(Trigger.openWiki, completes(Achievement.openWiki))

	Events.run(Trigger.importMod, completes(Achievement.installMod))

	Events.run(Trigger.exclusionDeath, completes(Achievement.dieExclusion))

	Events.on(EventType.UnitDrownEvent, function(e: any)
		if campaign() and e.unit:isPlayer() then
			Achievement.drown:complete()
		end
	end)

	onTrigger(Trigger.impactPower, Achievement.powerupImpactReactor)

	onTrigger(Trigger.flameAmmo, Achievement.useFlameAmmo)

	onTrigger(Trigger.turretCool, Achievement.coolTurret)

	onTrigger(Trigger.suicideBomb, Achievement.suicideBomb)

	onTrigger(Trigger.blastGenerator, Achievement.blastGenerator)

	onTrigger(Trigger.forceProjectorBreak, Achievement.breakForceProjector)

	onTrigger(Trigger.neoplasmReact, Achievement.neoplasmWater)

	onTrigger(Trigger.shockwaveTowerUse, Achievement.shockwaveTowerUse)

	Events.run(Trigger.enablePixelation, completes(Achievement.enablePixelation))

	Events.run(Trigger.thoriumReactorOverheat, function()
		if campaign() then
			SStat.reactorsOverheated:add()
		end
	end)

	Events.on(EventType.GeneratorPressureExplodeEvent, function(e: any)
		if campaign() and e.build.block == Blocks.neoplasiaReactor then
			Achievement.neoplasiaExplosion:complete()
		end
	end)

	onTrigger(Trigger.shock, Achievement.shockWetEnemy)

	onTrigger(Trigger.blastFreeze, Achievement.blastFrozenUnit)

	Events.on(EventType.UnitBulletDestroyEvent, function(e: any)
		local player = Vars.player
		if Vars.state:isCampaign() and player ~= nil and player.team == e.bullet.team then
			local owner = e.bullet.owner
			if instanceOf(owner, Wall.WallBuild) then
				Achievement.killEnemyPhaseWall:complete()
			end

			if
				e.unit.type == UnitTypes.eclipse
				and instanceOf(owner, Turret.TurretBuild)
				and owner.block == Blocks.duo
			then
				Achievement.killEclipseDuo:complete()
			end

			if instanceOf(e.bullet.type, MassDriverBolt) then
				Achievement.killMassDriver:complete()
			end
		end
	end)

	Events.on(EventType.LaunchItemEvent, function()
		if campaign() then
			Achievement.launchItemPad:complete()
		end
	end)

	Events.on(EventType.PickupEvent, function(e: any)
		if e.carrier:isPlayer() and campaign() and e.unit ~= nil and self.t5s:contains(e.unit.type) then
			Achievement.pickupT5:complete()
		end
	end)

	Events.on(EventType.UnitCreateEvent, function(e: any)
		if campaign() and e.unit.team == Vars.player.team then
			SStat.unitsBuilt:add()
		end
	end)

	Events.on(EventType.SectorLaunchEvent, function()
		SStat.timesLaunched:add()
	end)

	Events.on(EventType.LaunchItemEvent, function(e: any)
		SStat.itemsLaunched:add(e.stack.amount)
	end)

	Events.on(EventType.WaveEvent, function()
		if campaign() then
			local state = Vars.state
			SStat.maxWavesSurvived:max(state.wave)

			-- TODO: remove (263 is uniquely broken)
			if
				state.stats.buildingsBuilt == 0
				and state.wave >= 10
				and not (
					state:getSector() ~= nil
					and state:getPlanet() == Planets.serpulo
					and state:getSector().id == 263
				)
			then
				Achievement.survive10WavesNoBlocks:complete()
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
			Achievement.researchRouter:complete()
		end

		if not TechTree.all:containsBoolf(function(t: any): boolean
			return t.content:locked()
		end) then
			Achievement.researchAll:complete()
		end

		if Blocks.microProcessor:isUnlocked() then
			Achievement.researchLogic:complete()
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

	Events.on(EventType.ClientPreConnectEvent, function(e: any)
		if
			e.host ~= nil
			and string.sub(e.host.address, 1, 6) ~= "steam:"
			and string.sub(e.host.address, 1, 4) ~= "192."
		then
			Achievement.joinCommunityServer:complete()
		end
	end)

	Events.on(EventType.SectorCaptureEvent, function(e: any)
		local state, net = Vars.state, Vars.net
		if e.sector:isBeingPlayed() or net:client() then
			if state.wave <= 5 and state.rules.attackMode then
				Achievement.defeatAttack5Waves:complete()
			end

			if state.stats.buildingsDestroyed == 0 then
				Achievement.captureNoBlocksBroken:complete()
			end
		end

		if state.rules.attackMode then
			SStat.attacksWon:add()
		end

		if not e.sector:isBeingPlayed() and not net:client() then
			Achievement.captureBackground:complete()
		end

		local planet, preset = e.sector.planet, e.sector.preset
		if
			planet == Planets.serpulo
			and not planet.sectors:containsBoolf(function(s: any): boolean
				return not s:hasBase()
			end)
		then
			Achievement.captureAllSectors:complete()
		end

		if planet == Planets.erekir and preset ~= nil and preset.isLastSector then
			Achievement.completeErekir:complete()
		end

		if planet == Planets.serpulo and preset ~= nil and preset.isLastSector then
			Achievement.completeSerpulo:complete()
		end

		-- TODO wrong
		if planet == Planets.serpulo then
			SStat.sectorsControlled:set(planet.sectors:count(function(s: any): boolean
				return s:hasBase()
			end))
		end
	end)

	Events.on(EventType.PayloadDropEvent, function(e: any)
		local rules = Vars.state.rules
		if
			campaign()
			and e.unit ~= nil
			and e.carrier.team == rules.defaultTeam
			and rules.waveTeam:cores():containsBoolf(function(c: any): boolean
				return c:within(e.unit, rules.enemyCoreBuildRadius)
			end)
		then
			Achievement.dropUnitsCoreZone:complete()
		end
	end)

	Events.on(EventType.ClientChatEvent, function(e: any)
		if string.find(e.message, ALPHAAAA, 1, true) ~= nil then
			Achievement.useAnimdustryEmoji:complete()
		end
	end)
end

return GameService
