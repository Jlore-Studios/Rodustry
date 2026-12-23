--!strict
-- Rodustry: original file (GPL-3.0).
-- mindustry.gen.EntityMapping, which upstream's annotation processor generates (annotations/.../EntityProcess.java):
-- the constructor of every entity class, by its save id and by name. A definition's names are its class's, its own (a
-- unit type's field) and that in kebab case.
--
-- map(int) is mapInt. An entity whose class isn't ported yet has a constructor that errors "not yet ported".
-- tests/core/gen/EntityMapping.spec.luau holds ids and names to upstream's.
local IntMap = require("../arc/struct/IntMap")
local ObjectMap = require("../arc/struct/ObjectMap")

local EntityMapping = {}

type Prov = () -> any

local function notPorted(name: string): any
	return {
		new = function(): never
			error(`EntityMapping: not yet ported ({name})`, 2)
		end,
	}
end

local BlockUnitUnit = require("../entities/BlockUnitUnit")
local Building = require("../entities/Building")
local Bullet = require("../entities/Bullet")
local BuildingTetherPayloadUnit = require("../entities/BuildingTetherPayloadUnit")
local CrawlUnit = require("../entities/CrawlUnit")
local EffectState = require("../entities/EffectState")
local ElevationMoveUnit = require("../entities/ElevationMoveUnit")
local Fire = require("../entities/Fire")
local LaunchPad = require("../world/blocks/campaign/LaunchPad")
local LegsUnit = require("../entities/LegsUnit")
local LegsUnitLegacyArkyid = require("../entities/LegsUnitLegacyArkyid")
local LegsUnitLegacySpiroct = require("../entities/LegsUnitLegacySpiroct")
local LegsUnitLegacyToxopid = require("../entities/LegsUnitLegacyToxopid")
local MechUnit = require("../entities/MechUnit")
local MechUnitLegacyNova = require("../entities/MechUnitLegacyNova")
local MechUnitLegacyPulsar = require("../entities/MechUnitLegacyPulsar")
local MechUnitLegacyQuasar = require("../entities/MechUnitLegacyQuasar")
local PayloadUnit = require("../entities/PayloadUnit")
local PayloadUnitLegacyOct = require("../entities/PayloadUnitLegacyOct")
local PayloadUnitLegacyQuad = require("../entities/PayloadUnitLegacyQuad")
local PosTeam = require("../entities/PosTeam")
local PowerGraphUpdater = require("../entities/PowerGraphUpdater")
local Puddle = require("../entities/Puddle")
local TankUnit = require("../entities/TankUnit")
local TargetDummyUnit = require("../entities/TargetDummyUnit")
local TimedKillUnit = require("../entities/TimedKillUnit")
local UnitEntity = require("../entities/UnitEntity")
local UnitEntityLegacyAlpha = require("../entities/UnitEntityLegacyAlpha")
local UnitEntityLegacyBeta = require("../entities/UnitEntityLegacyBeta")
local UnitEntityLegacyGamma = require("../entities/UnitEntityLegacyGamma")
local UnitEntityLegacyMono = require("../entities/UnitEntityLegacyMono")
local UnitEntityLegacyPoly = require("../entities/UnitEntityLegacyPoly")
local UnitWaterMove = require("../entities/UnitWaterMove")
local WeatherState = require("../entities/WeatherState")

EntityMapping.idMap = {} :: { [number]: Prov }
EntityMapping.nameMap = ObjectMap.new() :: any
EntityMapping.customIdMap = IntMap.new() :: any

-- A class's save id and its names.
local entities: { { id: number, class: any, names: { string } } } = {
	{ id = 0, class = UnitEntityLegacyAlpha, names = { "UnitEntityLegacyAlpha", "unit-entity-legacy-alpha", "alpha" } },
	{ id = 2, class = BlockUnitUnit, names = { "BlockUnitUnit", "block-unit-unit", "block" } },
	{
		id = 3,
		class = UnitEntity,
		names = { "UnitEntity", "unit-entity", "flare", "eclipse", "horizon", "zenith", "antumbra", "avert", "obviate" },
	},
	{
		id = 4,
		class = MechUnit,
		names = { "MechUnit", "mech-unit", "mace", "dagger", "crawler", "fortress", "scepter", "reign", "vela" },
	},
	{
		id = 5,
		class = PayloadUnit,
		names = { "PayloadUnit", "payload-unit", "mega", "evoke", "incite", "emanate", "quell", "disrupt" },
	},
	{ id = 6, class = Building, names = { "Building", "building" } },
	{ id = 7, class = Bullet, names = { "Bullet", "bullet" } },
	{ id = 8, class = notPorted("Decal"), names = { "Decal", "decal" } },
	{ id = 9, class = EffectState, names = { "EffectState", "effect-state" } },
	{ id = 10, class = Fire, names = { "Fire", "fire" } },
	{ id = 11, class = notPorted("LaunchCore"), names = { "LaunchCore", "launch-core" } },
	{ id = 12, class = notPorted("Player"), names = { "Player", "player" } },
	{ id = 13, class = Puddle, names = { "Puddle", "puddle" } },
	{ id = 14, class = WeatherState, names = { "WeatherState", "weather-state" } },
	{ id = 15, class = LaunchPad.LaunchPayload, names = { "LaunchPayload", "launch-payload" } },
	{ id = 16, class = UnitEntityLegacyMono, names = { "UnitEntityLegacyMono", "unit-entity-legacy-mono", "mono" } },
	{ id = 17, class = MechUnitLegacyNova, names = { "MechUnitLegacyNova", "mech-unit-legacy-nova", "nova" } },
	{ id = 18, class = UnitEntityLegacyPoly, names = { "UnitEntityLegacyPoly", "unit-entity-legacy-poly", "poly" } },
	{ id = 19, class = MechUnitLegacyPulsar, names = { "MechUnitLegacyPulsar", "mech-unit-legacy-pulsar", "pulsar" } },
	{
		id = 20,
		class = UnitWaterMove,
		names = {
			"UnitWaterMove",
			"unit-water-move",
			"risso",
			"minke",
			"bryde",
			"sei",
			"omura",
			"retusa",
			"oxynoe",
			"cyerce",
			"aegires",
			"navanax",
		},
	},
	{
		id = 21,
		class = LegsUnitLegacySpiroct,
		names = { "LegsUnitLegacySpiroct", "legs-unit-legacy-spiroct", "spiroct" },
	},
	{ id = 23, class = PayloadUnitLegacyQuad, names = { "PayloadUnitLegacyQuad", "payload-unit-legacy-quad", "quad" } },
	{
		id = 24,
		class = LegsUnit,
		names = { "LegsUnit", "legs-unit", "corvus", "atrax", "merui", "cleroi", "anthicus", "tecta", "collaris" },
	},
	{ id = 26, class = PayloadUnitLegacyOct, names = { "PayloadUnitLegacyOct", "payload-unit-legacy-oct", "oct" } },
	{ id = 28, class = PosTeam, names = { "PosTeam", "pos-team" } },
	{ id = 29, class = LegsUnitLegacyArkyid, names = { "LegsUnitLegacyArkyid", "legs-unit-legacy-arkyid", "arkyid" } },
	{ id = 30, class = UnitEntityLegacyBeta, names = { "UnitEntityLegacyBeta", "unit-entity-legacy-beta", "beta" } },
	{
		id = 31,
		class = UnitEntityLegacyGamma,
		names = { "UnitEntityLegacyGamma", "unit-entity-legacy-gamma", "gamma" },
	},
	{ id = 32, class = MechUnitLegacyQuasar, names = { "MechUnitLegacyQuasar", "mech-unit-legacy-quasar", "quasar" } },
	{
		id = 33,
		class = LegsUnitLegacyToxopid,
		names = { "LegsUnitLegacyToxopid", "legs-unit-legacy-toxopid", "toxopid" },
	},
	{ id = 35, class = notPorted("WorldLabel"), names = { "WorldLabel", "world-label" } },
	{
		id = 36,
		class = BuildingTetherPayloadUnit,
		names = {
			"BuildingTetherPayloadUnit",
			"building-tether-payload-unit",
			"manifold",
			"assemblyDrone",
			"assembly-drone",
		},
	},
	{ id = 39, class = TimedKillUnit, names = { "TimedKillUnit", "timed-kill-unit", "missile" } },
	{ id = 42, class = PowerGraphUpdater, names = { "PowerGraphUpdater", "power-graph-updater" } },
	{
		id = 43,
		class = TankUnit,
		names = { "TankUnit", "tank-unit", "stell", "locus", "precept", "vanquish", "conquer" },
	},
	{ id = 45, class = ElevationMoveUnit, names = { "ElevationMoveUnit", "elevation-move-unit", "elude" } },
	{ id = 46, class = CrawlUnit, names = { "CrawlUnit", "crawl-unit", "latum", "renale" } },
	{ id = 49, class = TargetDummyUnit, names = { "TargetDummyUnit", "target-dummy-unit", "dummy" } },
}

for _, entity in entities do
	EntityMapping.idMap[entity.id] = entity.class.new
	for _, name in entity.names do
		EntityMapping.nameMap:put(name, entity.class.new)
	end
end

-- For obtaining a class id for custom modded unit types. Only call this once for each type, whose classId() should
-- return the id this gives.
function EntityMapping.register(name: string, constructor: Prov): number
	for next = 0, 255 do
		if EntityMapping.idMap[next] == nil then
			EntityMapping.idMap[next] = constructor
			EntityMapping.nameMap:put(name, constructor)
			EntityMapping.customIdMap:put(next, name)
			return next
		end
	end
	error("ArrayIndexOutOfBoundsException: every class id is taken", 2)
end

function EntityMapping.mapInt(id: number): Prov?
	return EntityMapping.idMap[id]
end

function EntityMapping.map(name: string): Prov?
	return EntityMapping.nameMap:get(name)
end

return EntityMapping
