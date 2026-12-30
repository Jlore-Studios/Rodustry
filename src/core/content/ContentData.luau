--!strict
-- Rodustry: original file (GPL-3.0).

-- Builds the base game's content from the content dump: the data modules in ./data, which tools/content generates from
-- data/upstream/content/constructed, the state upstream's createBaseContent leaves. Upstream's content classes
-- (Items.java, Blocks.java and the rest) construct each piece of content and set its values in code; here
-- ContentLoader.createBaseContent calls load for each type, in upstream's order, and then finish:
--
--   1. load constructs each entry of a type, in id order, as an instance of its class. A ported class (MODULES) runs
--      its constructor, which takes the next id and registers with Vars.content as Java's does. Every other class is
--      a stand-in (below). An entry a holder's static field names ("$field": "Items.copper") is set on that holder as
--      it is made, so a constructor that reads one (Liquid's StatusEffects.none) finds it, as in Java.
--   2. finish then sets every entry's values from the dump, its references to other content, effects and tech nodes
--      resolved. Upstream sets them as it goes; the end state is the same, since no constructor reads a value that an
--      entry's own initializer sets after it.
--
-- A stand-in is an entry whose class isn't ported yet. It has its id and name, is registered as its type's content,
-- and holds its constructed values, decoded. It does nothing else: init and postInit pass over it, so its values stay
-- the constructed ones, and any other method is missing, so calling one errors. The content check
-- (tools/content/parity.luau) holds the port's content after init to upstream's, and lists what is still a stand-in
-- as pending (port/content-pending.json).
--
-- Values decode by their markers (tools/extract/ContentDump.java lists them). Where a ported object's field already
-- holds a value, it decides: a Seq, an ObjectSet or an ObjectMap is refilled (a value that is a lambda keeps the one
-- the port's constructor put under its key), a Bits takes the dump's long words as its halves (longHalves), an
-- object of a ported class is filled field by field (a drawer only from a dump of its own class; Block's init adopts
-- the rest), and a lambda or a random generator the port's own constructor made is kept. An enum constant, a shared
-- static instance and a class are the ported module's (MODULES). Elsewhere, an array is a Luau array, an object is a
-- table that keeps its "$class", a map is { ["$map"] = { { key, value }, ... } }, and an enum, a static, a class, a
-- lambda or a random generator of a class not ported keeps its marker. A color is a new Color, its exact floats
-- where the dump has them, or the object it is in Java where others hold it too: a static field's (Pal.heal), or the
-- one of its number. A data patch that sets a color's r changes it for all of them. An Interp and a part's PartProgress are the port's functions, built from what the dump
-- says they are ("$fn").
local Bits = require("../arc/struct/Bits")
local Color = require("../arc/graphics/Color")
local ContentType = require("../ctype/ContentType")
local DataType = require("./DataType")
local DrawBlock = require("../world/draw/DrawBlock")
local FloatingDecimal = require("../java/FloatingDecimal")
local Interp: any = require("../arc/math/Interp")
local KeyBind = require("../arc/input/KeyBind")
local lazy = require("../java/lazy")
local ObjectFloatMap = require("../arc/struct/ObjectFloatMap")
local ObjectIntMap = require("../arc/struct/ObjectIntMap")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Seq = require("../arc/struct/Seq")
local Threads = require("../arc/util/Threads")
local Vars = require("../Vars")

local ContentData = {}

type Entry = { [string]: any }
type Data = DataType.DataType

-- The data modules, required on first use.
local DATA: { [string]: () -> Data } = {
	block = function()
		return require("./data/block")
	end,
	bullet = function()
		return require("./data/bullet")
	end,
	effect = function()
		return require("./data/effect")
	end,
	item = function()
		return require("./data/item")
	end,
	liquid = function()
		return require("./data/liquid")
	end,
	planet = function()
		return require("./data/planet")
	end,
	sector = function()
		return require("./data/sector")
	end,
	status = function()
		return require("./data/status")
	end,
	techtree = function()
		return require("./data/techtree")
	end,
	unit = function()
		return require("./data/unit")
	end,
	unitCommand = function()
		return require("./data/unitCommand")
	end,
	unitStance = function()
		return require("./data/unitStance")
	end,
	weather = function()
		return require("./data/weather")
	end,
}

-- The ported modules, by Java class name, each required on first use (the content classes require this module's
-- users, and the cast keeps the type checker from counting that as a cycle). A content class among them is made with
-- Class.new(name), or Class.new() for unnamed content (a bullet): finish sets every value the dump has, so a
-- constructor's other arguments, which only set values, aren't needed. An enum's module gives its constants ($enum), a
-- class's its static instances ($static), and any module stands for its class ($javaclass).
local MODULES: { [string]: () -> any } = {
	["arc.graphics.Blending"] = function()
		return (require :: any)("../arc/graphics/Blending")
	end,
	["arc.graphics.Color"] = function()
		return Color
	end,
	["arc.math.geom.Plane"] = function()
		return (require :: any)("../arc/math/geom/Plane")
	end,
	["arc.math.geom.Point2"] = function()
		return (require :: any)("../arc/math/geom/Point2")
	end,
	-- Made from its item: the dump names it ("item-copper"), and ByName.new finds the item. The dump only names this
	-- class as a $class, so no $static or $javaclass reaches the adapter.
	["mindustry.ai.ItemUnitStance"] = function()
		return (require :: any)("../ai/ItemUnitStance").ByName
	end,
	["mindustry.ai.UnitCommand"] = function()
		return (require :: any)("../ai/UnitCommand")
	end,
	["mindustry.ai.UnitStance"] = function()
		return (require :: any)("../ai/UnitStance")
	end,
	["mindustry.content.TechTree$TechNode"] = function()
		return (require :: any)("../content/TechTree").TechNode
	end,
	["mindustry.entities.Effect"] = function()
		return (require :: any)("../entities/Effect")
	end,
	["mindustry.entities.TargetPriority"] = function()
		return (require :: any)("../entities/TargetPriority")
	end,
	["mindustry.entities.abilities.Ability"] = function()
		return (require :: any)("../entities/abilities/Ability")
	end,
	["mindustry.entities.abilities.ArmorPlateAbility"] = function()
		return (require :: any)("../entities/abilities/ArmorPlateAbility")
	end,
	["mindustry.entities.abilities.EmptyDataAbility"] = function()
		return (require :: any)("../entities/abilities/EmptyDataAbility")
	end,
	["mindustry.entities.abilities.EnergyFieldAbility"] = function()
		return (require :: any)("../entities/abilities/EnergyFieldAbility")
	end,
	["mindustry.entities.abilities.ForceFieldAbility"] = function()
		return (require :: any)("../entities/abilities/ForceFieldAbility")
	end,
	["mindustry.entities.abilities.LiquidExplodeAbility"] = function()
		return (require :: any)("../entities/abilities/LiquidExplodeAbility")
	end,
	["mindustry.entities.abilities.LiquidRegenAbility"] = function()
		return (require :: any)("../entities/abilities/LiquidRegenAbility")
	end,
	["mindustry.entities.abilities.MoveEffectAbility"] = function()
		return (require :: any)("../entities/abilities/MoveEffectAbility")
	end,
	["mindustry.entities.abilities.MoveLightningAbility"] = function()
		return (require :: any)("../entities/abilities/MoveLightningAbility")
	end,
	["mindustry.entities.abilities.RegenAbility"] = function()
		return (require :: any)("../entities/abilities/RegenAbility")
	end,
	["mindustry.entities.abilities.RepairFieldAbility"] = function()
		return (require :: any)("../entities/abilities/RepairFieldAbility")
	end,
	["mindustry.entities.abilities.ShieldArcAbility"] = function()
		return (require :: any)("../entities/abilities/ShieldArcAbility")
	end,
	["mindustry.entities.abilities.ShieldRegenFieldAbility"] = function()
		return (require :: any)("../entities/abilities/ShieldRegenFieldAbility")
	end,
	["mindustry.entities.abilities.SpawnDeathAbility"] = function()
		return (require :: any)("../entities/abilities/SpawnDeathAbility")
	end,
	["mindustry.entities.abilities.StatusFieldAbility"] = function()
		return (require :: any)("../entities/abilities/StatusFieldAbility")
	end,
	["mindustry.entities.abilities.SuppressionFieldAbility"] = function()
		return (require :: any)("../entities/abilities/SuppressionFieldAbility")
	end,
	["mindustry.entities.abilities.UnitSpawnAbility"] = function()
		return (require :: any)("../entities/abilities/UnitSpawnAbility")
	end,
	["mindustry.entities.bullet.ArtilleryBulletType"] = function()
		return (require :: any)("../entities/bullet/ArtilleryBulletType")
	end,
	["mindustry.entities.bullet.BasicBulletType"] = function()
		return (require :: any)("../entities/bullet/BasicBulletType")
	end,
	["mindustry.entities.bullet.BombBulletType"] = function()
		return (require :: any)("../entities/bullet/BombBulletType")
	end,
	["mindustry.entities.bullet.BulletType"] = function()
		return (require :: any)("../entities/bullet/BulletType")
	end,
	["mindustry.entities.bullet.ContinuousFlameBulletType"] = function()
		return (require :: any)("../entities/bullet/ContinuousFlameBulletType")
	end,
	["mindustry.entities.bullet.ContinuousLaserBulletType"] = function()
		return (require :: any)("../entities/bullet/ContinuousLaserBulletType")
	end,
	["mindustry.entities.bullet.EmpBulletType"] = function()
		return (require :: any)("../entities/bullet/EmpBulletType")
	end,
	["mindustry.entities.bullet.EmptyBulletType"] = function()
		return (require :: any)("../entities/bullet/EmptyBulletType")
	end,
	["mindustry.entities.bullet.ExplosionBulletType"] = function()
		return (require :: any)("../entities/bullet/ExplosionBulletType")
	end,
	["mindustry.entities.bullet.FireBulletType"] = function()
		return (require :: any)("../entities/bullet/FireBulletType")
	end,
	["mindustry.entities.bullet.FlakBulletType"] = function()
		return (require :: any)("../entities/bullet/FlakBulletType")
	end,
	["mindustry.entities.bullet.LaserBoltBulletType"] = function()
		return (require :: any)("../entities/bullet/LaserBoltBulletType")
	end,
	["mindustry.entities.bullet.LaserBulletType"] = function()
		return (require :: any)("../entities/bullet/LaserBulletType")
	end,
	["mindustry.entities.bullet.LightningBulletType"] = function()
		return (require :: any)("../entities/bullet/LightningBulletType")
	end,
	["mindustry.entities.bullet.LiquidBulletType"] = function()
		return (require :: any)("../entities/bullet/LiquidBulletType")
	end,
	["mindustry.entities.bullet.MassDriverBolt"] = function()
		return (require :: any)("../entities/bullet/MassDriverBolt")
	end,
	["mindustry.entities.bullet.MissileBulletType"] = function()
		return (require :: any)("../entities/bullet/MissileBulletType")
	end,
	["mindustry.entities.bullet.PointLaserBulletType"] = function()
		return (require :: any)("../entities/bullet/PointLaserBulletType")
	end,
	["mindustry.entities.bullet.RailBulletType"] = function()
		return (require :: any)("../entities/bullet/RailBulletType")
	end,
	["mindustry.entities.bullet.SapBulletType"] = function()
		return (require :: any)("../entities/bullet/SapBulletType")
	end,
	["mindustry.entities.bullet.ShrapnelBulletType"] = function()
		return (require :: any)("../entities/bullet/ShrapnelBulletType")
	end,
	["mindustry.entities.bullet.SpaceLiquidBulletType"] = function()
		return (require :: any)("../entities/bullet/SpaceLiquidBulletType")
	end,
	["mindustry.entities.part.DrawPart"] = function()
		return (require :: any)("../entities/part/DrawPart")
	end,
	["mindustry.entities.part.DrawPart$PartMove"] = function()
		return (require :: any)("../entities/part/DrawPart").PartMove
	end,
	["mindustry.entities.part.DrawPart$PartParams"] = function()
		return (require :: any)("../entities/part/DrawPart").PartParams
	end,
	["mindustry.entities.effect.ExplosionEffect"] = function()
		return (require :: any)("../entities/effect/ExplosionEffect")
	end,
	["mindustry.entities.effect.MultiEffect"] = function()
		return (require :: any)("../entities/effect/MultiEffect")
	end,
	["mindustry.entities.effect.ParticleEffect"] = function()
		return (require :: any)("../entities/effect/ParticleEffect")
	end,
	["mindustry.entities.effect.RadialEffect"] = function()
		return (require :: any)("../entities/effect/RadialEffect")
	end,
	["mindustry.entities.effect.WaveEffect"] = function()
		return (require :: any)("../entities/effect/WaveEffect")
	end,
	["mindustry.entities.effect.WrapEffect"] = function()
		return (require :: any)("../entities/effect/WrapEffect")
	end,
	["mindustry.entities.part.EffectSpawnerPart"] = function()
		return (require :: any)("../entities/part/EffectSpawnerPart")
	end,
	["mindustry.entities.part.FlarePart"] = function()
		return (require :: any)("../entities/part/FlarePart")
	end,
	["mindustry.entities.part.HaloPart"] = function()
		return (require :: any)("../entities/part/HaloPart")
	end,
	["mindustry.entities.part.HoverPart"] = function()
		return (require :: any)("../entities/part/HoverPart")
	end,
	["mindustry.entities.part.RegionPart"] = function()
		return (require :: any)("../entities/part/RegionPart")
	end,
	["mindustry.entities.part.ShapePart"] = function()
		return (require :: any)("../entities/part/ShapePart")
	end,
	["mindustry.entities.pattern.ShootAlternate"] = function()
		return (require :: any)("../entities/pattern/ShootAlternate")
	end,
	["mindustry.entities.pattern.ShootBarrel"] = function()
		return (require :: any)("../entities/pattern/ShootBarrel")
	end,
	["mindustry.entities.pattern.ShootHelix"] = function()
		return (require :: any)("../entities/pattern/ShootHelix")
	end,
	["mindustry.entities.pattern.ShootMulti"] = function()
		return (require :: any)("../entities/pattern/ShootMulti")
	end,
	["mindustry.entities.pattern.ShootPattern"] = function()
		return (require :: any)("../entities/pattern/ShootPattern")
	end,
	["mindustry.entities.pattern.ShootSine"] = function()
		return (require :: any)("../entities/pattern/ShootSine")
	end,
	["mindustry.entities.pattern.ShootSpread"] = function()
		return (require :: any)("../entities/pattern/ShootSpread")
	end,
	["mindustry.entities.pattern.ShootSummon"] = function()
		return (require :: any)("../entities/pattern/ShootSummon")
	end,
	["mindustry.game.CampaignRules"] = function()
		return (require :: any)("../game/CampaignRules")
	end,
	["mindustry.game.Difficulty"] = function()
		return (require :: any)("../game/Difficulty")
	end,
	["mindustry.game.Objectives$OnPlanet"] = function()
		return (require :: any)("../game/Objectives").OnPlanet
	end,
	["mindustry.game.Objectives$OnSector"] = function()
		return (require :: any)("../game/Objectives").OnSector
	end,
	["mindustry.game.Objectives$Produce"] = function()
		return (require :: any)("../game/Objectives").Produce
	end,
	["mindustry.game.Objectives$Research"] = function()
		return (require :: any)("../game/Objectives").Research
	end,
	["mindustry.game.Objectives$SectorComplete"] = function()
		return (require :: any)("../game/Objectives").SectorComplete
	end,
	["mindustry.game.SectorInfo"] = function()
		return (require :: any)("../game/SectorInfo")
	end,
	["mindustry.game.Team"] = function()
		return (require :: any)("../game/Team")
	end,
	["mindustry.gen.Musics"] = function()
		return (require :: any)("../gen/Musics")
	end,
	["mindustry.gen.Sounds"] = function()
		return (require :: any)("../gen/Sounds")
	end,
	["mindustry.graphics.BuildingCacheLayer"] = function()
		return (require :: any)("../graphics/BuildingCacheLayer")
	end,
	["mindustry.graphics.CacheLayer"] = function()
		return (require :: any)("../graphics/CacheLayer")
	end,
	["mindustry.graphics.Layer"] = function()
		return (require :: any)("../graphics/Layer")
	end,
	["mindustry.graphics.Pal"] = function()
		return (require :: any)("../graphics/Pal")
	end,
	["mindustry.graphics.g3d.PlanetGrid"] = function()
		return (require :: any)("../graphics/g3d/PlanetGrid")
	end,
	["mindustry.type.Category"] = function()
		return (require :: any)("../type/Category")
	end,
	["mindustry.type.CellLiquid"] = function()
		return (require :: any)("../type/CellLiquid")
	end,
	["mindustry.type.Item"] = function()
		return (require :: any)("../type/Item")
	end,
	["mindustry.type.ItemStack"] = function()
		return (require :: any)("../type/ItemStack")
	end,
	["mindustry.type.Liquid"] = function()
		return (require :: any)("../type/Liquid")
	end,
	["mindustry.type.LiquidStack"] = function()
		return (require :: any)("../type/LiquidStack")
	end,
	["mindustry.maps.planet.AsteroidGenerator"] = function()
		return (require :: any)("../maps/planet/AsteroidGenerator")
	end,
	["mindustry.maps.planet.ErekirPlanetGenerator"] = function()
		return (require :: any)("../maps/planet/ErekirPlanetGenerator")
	end,
	["mindustry.maps.planet.SerpuloPlanetGenerator"] = function()
		return (require :: any)("../maps/planet/SerpuloPlanetGenerator")
	end,
	["mindustry.maps.planet.TantrosPlanetGenerator"] = function()
		return (require :: any)("../maps/planet/TantrosPlanetGenerator")
	end,
	["mindustry.type.PayloadSeq"] = function()
		return (require :: any)("../type/PayloadSeq")
	end,
	["mindustry.type.PayloadStack"] = function()
		return (require :: any)("../type/PayloadStack")
	end,
	["mindustry.type.Planet"] = function()
		return (require :: any)("../type/Planet")
	end,
	["mindustry.type.Planet$PlanetData"] = function()
		return (require :: any)("../type/Planet").PlanetData
	end,
	["mindustry.type.Sector"] = function()
		return (require :: any)("../type/Sector")
	end,
	["mindustry.type.Sector$SectorRect"] = function()
		return (require :: any)("../type/Sector").SectorRect
	end,
	["mindustry.type.SectorPreset"] = function()
		return (require :: any)("../type/SectorPreset")
	end,
	["mindustry.type.StatusEffect"] = function()
		return (require :: any)("../type/StatusEffect")
	end,
	["mindustry.type.UnitType"] = function()
		return (require :: any)("../type/UnitType")
	end,
	["mindustry.type.Weapon"] = function()
		return (require :: any)("../type/Weapon")
	end,
	["mindustry.type.Weather"] = function()
		return (require :: any)("../type/Weather")
	end,
	["mindustry.type.unit.ErekirUnitType"] = function()
		return (require :: any)("../type/unit/ErekirUnitType")
	end,
	["mindustry.type.unit.MissileUnitType"] = function()
		return (require :: any)("../type/unit/MissileUnitType")
	end,
	["mindustry.type.unit.NeoplasmUnitType"] = function()
		return (require :: any)("../type/unit/NeoplasmUnitType")
	end,
	["mindustry.type.unit.TankUnitType"] = function()
		return (require :: any)("../type/unit/TankUnitType")
	end,
	["mindustry.type.weapons.BuildWeapon"] = function()
		return (require :: any)("../type/weapons/BuildWeapon")
	end,
	["mindustry.type.weapons.MineWeapon"] = function()
		return (require :: any)("../type/weapons/MineWeapon")
	end,
	["mindustry.type.weapons.PointDefenseBulletWeapon"] = function()
		return (require :: any)("../type/weapons/PointDefenseBulletWeapon")
	end,
	["mindustry.type.weapons.PointDefenseWeapon"] = function()
		return (require :: any)("../type/weapons/PointDefenseWeapon")
	end,
	["mindustry.type.weapons.RepairBeamWeapon"] = function()
		return (require :: any)("../type/weapons/RepairBeamWeapon")
	end,
	["mindustry.type.weather.MagneticStorm"] = function()
		return (require :: any)("../type/weather/MagneticStorm")
	end,
	["mindustry.type.weather.ParticleWeather"] = function()
		return (require :: any)("../type/weather/ParticleWeather")
	end,
	["mindustry.type.weather.RainWeather"] = function()
		return (require :: any)("../type/weather/RainWeather")
	end,
	["mindustry.type.weather.SolarFlare"] = function()
		return (require :: any)("../type/weather/SolarFlare")
	end,
	["mindustry.world.Block"] = function()
		return (require :: any)("../world/Block")
	end,
	["mindustry.world.blocks.Attributes"] = function()
		return (require :: any)("../world/blocks/Attributes")
	end,
	["mindustry.world.blocks.ConstructBlock"] = function()
		return (require :: any)("../world/blocks/ConstructBlock")
	end,
	["mindustry.world.blocks.campaign.Accelerator"] = function()
		return (require :: any)("../world/blocks/campaign/Accelerator")
	end,
	["mindustry.world.blocks.campaign.LandingPad"] = function()
		return (require :: any)("../world/blocks/campaign/LandingPad")
	end,
	["mindustry.world.blocks.campaign.LaunchPad"] = function()
		return (require :: any)("../world/blocks/campaign/LaunchPad")
	end,
	["mindustry.world.blocks.defense.AutoDoor"] = function()
		return (require :: any)("../world/blocks/defense/AutoDoor")
	end,
	["mindustry.world.blocks.defense.BaseShield"] = function()
		return (require :: any)("../world/blocks/defense/BaseShield")
	end,
	["mindustry.world.blocks.defense.BuildTurret"] = function()
		return (require :: any)("../world/blocks/defense/BuildTurret")
	end,
	["mindustry.world.blocks.defense.Door"] = function()
		return (require :: any)("../world/blocks/defense/Door")
	end,
	["mindustry.world.blocks.defense.ForceProjector"] = function()
		return (require :: any)("../world/blocks/defense/ForceProjector")
	end,
	["mindustry.world.blocks.defense.MendProjector"] = function()
		return (require :: any)("../world/blocks/defense/MendProjector")
	end,
	["mindustry.world.blocks.defense.OverdriveProjector"] = function()
		return (require :: any)("../world/blocks/defense/OverdriveProjector")
	end,
	["mindustry.world.blocks.defense.Radar"] = function()
		return (require :: any)("../world/blocks/defense/Radar")
	end,
	["mindustry.world.blocks.defense.RegenProjector"] = function()
		return (require :: any)("../world/blocks/defense/RegenProjector")
	end,
	["mindustry.world.blocks.defense.ShieldWall"] = function()
		return (require :: any)("../world/blocks/defense/ShieldWall")
	end,
	["mindustry.world.blocks.defense.ShockMine"] = function()
		return (require :: any)("../world/blocks/defense/ShockMine")
	end,
	["mindustry.world.blocks.defense.ShockwaveTower"] = function()
		return (require :: any)("../world/blocks/defense/ShockwaveTower")
	end,
	["mindustry.world.blocks.defense.TargetDummy"] = function()
		return (require :: any)("../world/blocks/defense/TargetDummy")
	end,
	["mindustry.world.blocks.defense.Thruster"] = function()
		return (require :: any)("../world/blocks/defense/Thruster")
	end,
	["mindustry.world.blocks.defense.Wall"] = function()
		return (require :: any)("../world/blocks/defense/Wall")
	end,
	["mindustry.world.blocks.defense.turrets.BaseTurret"] = function()
		return (require :: any)("../world/blocks/defense/turrets/BaseTurret")
	end,
	["mindustry.world.blocks.defense.turrets.ContinuousLiquidTurret"] = function()
		return (require :: any)("../world/blocks/defense/turrets/ContinuousLiquidTurret")
	end,
	["mindustry.world.blocks.defense.turrets.ContinuousTurret"] = function()
		return (require :: any)("../world/blocks/defense/turrets/ContinuousTurret")
	end,
	["mindustry.world.blocks.defense.turrets.ItemTurret"] = function()
		return (require :: any)("../world/blocks/defense/turrets/ItemTurret")
	end,
	["mindustry.world.blocks.defense.turrets.LaserTurret"] = function()
		return (require :: any)("../world/blocks/defense/turrets/LaserTurret")
	end,
	["mindustry.world.blocks.defense.turrets.LiquidTurret"] = function()
		return (require :: any)("../world/blocks/defense/turrets/LiquidTurret")
	end,
	["mindustry.world.blocks.defense.turrets.PayloadAmmoTurret"] = function()
		return (require :: any)("../world/blocks/defense/turrets/PayloadAmmoTurret")
	end,
	["mindustry.world.blocks.defense.turrets.PointDefenseTurret"] = function()
		return (require :: any)("../world/blocks/defense/turrets/PointDefenseTurret")
	end,
	["mindustry.world.blocks.defense.turrets.PowerTurret"] = function()
		return (require :: any)("../world/blocks/defense/turrets/PowerTurret")
	end,
	["mindustry.world.blocks.defense.turrets.ReloadTurret"] = function()
		return (require :: any)("../world/blocks/defense/turrets/ReloadTurret")
	end,
	["mindustry.world.blocks.defense.turrets.TractorBeamTurret"] = function()
		return (require :: any)("../world/blocks/defense/turrets/TractorBeamTurret")
	end,
	["mindustry.world.blocks.defense.turrets.Turret"] = function()
		return (require :: any)("../world/blocks/defense/turrets/Turret")
	end,
	["mindustry.world.blocks.distribution.ArmoredConveyor"] = function()
		return (require :: any)("../world/blocks/distribution/ArmoredConveyor")
	end,
	["mindustry.world.blocks.distribution.BufferedItemBridge"] = function()
		return (require :: any)("../world/blocks/distribution/BufferedItemBridge")
	end,
	["mindustry.world.blocks.distribution.Conveyor"] = function()
		return (require :: any)("../world/blocks/distribution/Conveyor")
	end,
	["mindustry.world.blocks.distribution.DirectionBridge"] = function()
		return (require :: any)("../world/blocks/distribution/DirectionBridge")
	end,
	["mindustry.world.blocks.distribution.DirectionLiquidBridge"] = function()
		return (require :: any)("../world/blocks/distribution/DirectionLiquidBridge")
	end,
	["mindustry.world.blocks.distribution.DirectionalUnloader"] = function()
		return (require :: any)("../world/blocks/distribution/DirectionalUnloader")
	end,
	["mindustry.world.blocks.distribution.Duct"] = function()
		return (require :: any)("../world/blocks/distribution/Duct")
	end,
	["mindustry.world.blocks.distribution.DuctBridge"] = function()
		return (require :: any)("../world/blocks/distribution/DuctBridge")
	end,
	["mindustry.world.blocks.distribution.DuctJunction"] = function()
		return (require :: any)("../world/blocks/distribution/DuctJunction")
	end,
	["mindustry.world.blocks.distribution.DuctRouter"] = function()
		return (require :: any)("../world/blocks/distribution/DuctRouter")
	end,
	["mindustry.world.blocks.distribution.ItemBridge"] = function()
		return (require :: any)("../world/blocks/distribution/ItemBridge")
	end,
	["mindustry.world.blocks.distribution.Junction"] = function()
		return (require :: any)("../world/blocks/distribution/Junction")
	end,
	["mindustry.world.blocks.distribution.MassDriver"] = function()
		return (require :: any)("../world/blocks/distribution/MassDriver")
	end,
	["mindustry.world.blocks.distribution.OverflowDuct"] = function()
		return (require :: any)("../world/blocks/distribution/OverflowDuct")
	end,
	["mindustry.world.blocks.distribution.OverflowGate"] = function()
		return (require :: any)("../world/blocks/distribution/OverflowGate")
	end,
	["mindustry.world.blocks.distribution.Router"] = function()
		return (require :: any)("../world/blocks/distribution/Router")
	end,
	["mindustry.world.blocks.distribution.Sorter"] = function()
		return (require :: any)("../world/blocks/distribution/Sorter")
	end,
	["mindustry.world.blocks.distribution.StackConveyor"] = function()
		return (require :: any)("../world/blocks/distribution/StackConveyor")
	end,
	["mindustry.world.blocks.distribution.StackRouter"] = function()
		return (require :: any)("../world/blocks/distribution/StackRouter")
	end,
	["mindustry.world.blocks.environment.AirBlock"] = function()
		return (require :: any)("../world/blocks/environment/AirBlock")
	end,
	["mindustry.world.blocks.environment.CharacterOverlay"] = function()
		return (require :: any)("../world/blocks/environment/CharacterOverlay")
	end,
	["mindustry.world.blocks.environment.Cliff"] = function()
		return (require :: any)("../world/blocks/environment/Cliff")
	end,
	["mindustry.world.blocks.environment.ColoredFloor"] = function()
		return (require :: any)("../world/blocks/environment/ColoredFloor")
	end,
	["mindustry.world.blocks.environment.ColoredWall"] = function()
		return (require :: any)("../world/blocks/environment/ColoredWall")
	end,
	["mindustry.world.blocks.environment.EmptyFloor"] = function()
		return (require :: any)("../world/blocks/environment/EmptyFloor")
	end,
	["mindustry.world.blocks.environment.Floor"] = function()
		return (require :: any)("../world/blocks/environment/Floor")
	end,
	["mindustry.world.blocks.environment.OreBlock"] = function()
		return (require :: any)("../world/blocks/environment/OreBlock")
	end,
	["mindustry.world.blocks.environment.OverlayFloor"] = function()
		return (require :: any)("../world/blocks/environment/OverlayFloor")
	end,
	["mindustry.world.blocks.environment.Prop"] = function()
		return (require :: any)("../world/blocks/environment/Prop")
	end,
	["mindustry.world.blocks.environment.RemoveOre"] = function()
		return (require :: any)("../world/blocks/environment/RemoveOre")
	end,
	["mindustry.world.blocks.environment.RemoveWall"] = function()
		return (require :: any)("../world/blocks/environment/RemoveWall")
	end,
	["mindustry.world.blocks.environment.RuneOverlay"] = function()
		return (require :: any)("../world/blocks/environment/RuneOverlay")
	end,
	["mindustry.world.blocks.environment.SeaBush"] = function()
		return (require :: any)("../world/blocks/environment/SeaBush")
	end,
	["mindustry.world.blocks.environment.Seaweed"] = function()
		return (require :: any)("../world/blocks/environment/Seaweed")
	end,
	["mindustry.world.blocks.environment.ShallowLiquid"] = function()
		return (require :: any)("../world/blocks/environment/ShallowLiquid")
	end,
	["mindustry.world.blocks.environment.SpawnBlock"] = function()
		return (require :: any)("../world/blocks/environment/SpawnBlock")
	end,
	["mindustry.world.blocks.environment.StaticProp"] = function()
		return (require :: any)("../world/blocks/environment/StaticProp")
	end,
	["mindustry.world.blocks.environment.StaticTree"] = function()
		return (require :: any)("../world/blocks/environment/StaticTree")
	end,
	["mindustry.world.blocks.environment.StaticWall"] = function()
		return (require :: any)("../world/blocks/environment/StaticWall")
	end,
	["mindustry.world.blocks.environment.SteamVent"] = function()
		return (require :: any)("../world/blocks/environment/SteamVent")
	end,
	["mindustry.world.blocks.environment.TallBlock"] = function()
		return (require :: any)("../world/blocks/environment/TallBlock")
	end,
	["mindustry.world.blocks.environment.TiledFloor"] = function()
		return (require :: any)("../world/blocks/environment/TiledFloor")
	end,
	["mindustry.world.blocks.environment.TiledWall"] = function()
		return (require :: any)("../world/blocks/environment/TiledWall")
	end,
	["mindustry.world.blocks.environment.TreeBlock"] = function()
		return (require :: any)("../world/blocks/environment/TreeBlock")
	end,
	["mindustry.world.blocks.environment.WobbleProp"] = function()
		return (require :: any)("../world/blocks/environment/WobbleProp")
	end,
	["mindustry.world.blocks.heat.HeatBlock"] = function()
		return (require :: any)("../world/blocks/heat/HeatBlock")
	end,
	["mindustry.world.blocks.heat.HeatConductor"] = function()
		return (require :: any)("../world/blocks/heat/HeatConductor")
	end,
	["mindustry.world.blocks.heat.HeatConsumer"] = function()
		return (require :: any)("../world/blocks/heat/HeatConsumer")
	end,
	["mindustry.world.blocks.heat.HeatProducer"] = function()
		return (require :: any)("../world/blocks/heat/HeatProducer")
	end,
	["mindustry.world.blocks.legacy.LegacyBlock"] = function()
		return (require :: any)("../world/blocks/legacy/LegacyBlock")
	end,
	["mindustry.world.blocks.legacy.LegacyCommandCenter"] = function()
		return (require :: any)("../world/blocks/legacy/LegacyCommandCenter")
	end,
	["mindustry.world.blocks.legacy.LegacyMechPad"] = function()
		return (require :: any)("../world/blocks/legacy/LegacyMechPad")
	end,
	["mindustry.world.blocks.legacy.LegacyUnitFactory"] = function()
		return (require :: any)("../world/blocks/legacy/LegacyUnitFactory")
	end,
	["mindustry.world.blocks.liquid.ArmoredConduit"] = function()
		return (require :: any)("../world/blocks/liquid/ArmoredConduit")
	end,
	["mindustry.world.blocks.liquid.Conduit"] = function()
		return (require :: any)("../world/blocks/liquid/Conduit")
	end,
	["mindustry.world.blocks.liquid.LiquidBlock"] = function()
		return (require :: any)("../world/blocks/liquid/LiquidBlock")
	end,
	["mindustry.world.blocks.liquid.LiquidBridge"] = function()
		return (require :: any)("../world/blocks/liquid/LiquidBridge")
	end,
	["mindustry.world.blocks.liquid.LiquidJunction"] = function()
		return (require :: any)("../world/blocks/liquid/LiquidJunction")
	end,
	["mindustry.world.blocks.liquid.LiquidRouter"] = function()
		return (require :: any)("../world/blocks/liquid/LiquidRouter")
	end,
	["mindustry.world.blocks.logic.CanvasBlock"] = function()
		return (require :: any)("../world/blocks/logic/CanvasBlock")
	end,
	["mindustry.world.blocks.logic.LogicBlock"] = function()
		return (require :: any)("../world/blocks/logic/LogicBlock")
	end,
	["mindustry.world.blocks.logic.LogicDisplay"] = function()
		return (require :: any)("../world/blocks/logic/LogicDisplay")
	end,
	["mindustry.world.blocks.logic.MemoryBlock"] = function()
		return (require :: any)("../world/blocks/logic/MemoryBlock")
	end,
	["mindustry.world.blocks.logic.MessageBlock"] = function()
		return (require :: any)("../world/blocks/logic/MessageBlock")
	end,
	["mindustry.world.blocks.logic.SwitchBlock"] = function()
		return (require :: any)("../world/blocks/logic/SwitchBlock")
	end,
	["mindustry.world.blocks.logic.TileableLogicDisplay"] = function()
		return (require :: any)("../world/blocks/logic/TileableLogicDisplay")
	end,
	["mindustry.world.blocks.payloads.BlockProducer"] = function()
		return (require :: any)("../world/blocks/payloads/BlockProducer")
	end,
	["mindustry.world.blocks.payloads.Constructor"] = function()
		return (require :: any)("../world/blocks/payloads/Constructor")
	end,
	["mindustry.world.blocks.payloads.PayloadBlock"] = function()
		return (require :: any)("../world/blocks/payloads/PayloadBlock")
	end,
	["mindustry.world.blocks.payloads.PayloadConveyor"] = function()
		return (require :: any)("../world/blocks/payloads/PayloadConveyor")
	end,
	["mindustry.world.blocks.payloads.PayloadDeconstructor"] = function()
		return (require :: any)("../world/blocks/payloads/PayloadDeconstructor")
	end,
	["mindustry.world.blocks.payloads.PayloadLoader"] = function()
		return (require :: any)("../world/blocks/payloads/PayloadLoader")
	end,
	["mindustry.world.blocks.payloads.PayloadMassDriver"] = function()
		return (require :: any)("../world/blocks/payloads/PayloadMassDriver")
	end,
	["mindustry.world.blocks.payloads.PayloadRouter"] = function()
		return (require :: any)("../world/blocks/payloads/PayloadRouter")
	end,
	["mindustry.world.blocks.payloads.PayloadSource"] = function()
		return (require :: any)("../world/blocks/payloads/PayloadSource")
	end,
	["mindustry.world.blocks.payloads.PayloadUnloader"] = function()
		return (require :: any)("../world/blocks/payloads/PayloadUnloader")
	end,
	["mindustry.world.blocks.payloads.PayloadVoid"] = function()
		return (require :: any)("../world/blocks/payloads/PayloadVoid")
	end,
	["mindustry.world.blocks.power.Battery"] = function()
		return (require :: any)("../world/blocks/power/Battery")
	end,
	["mindustry.world.blocks.power.BeamNode"] = function()
		return (require :: any)("../world/blocks/power/BeamNode")
	end,
	["mindustry.world.blocks.power.ConsumeGenerator"] = function()
		return (require :: any)("../world/blocks/power/ConsumeGenerator")
	end,
	["mindustry.world.blocks.power.HeaterGenerator"] = function()
		return (require :: any)("../world/blocks/power/HeaterGenerator")
	end,
	["mindustry.world.blocks.power.ImpactReactor"] = function()
		return (require :: any)("../world/blocks/power/ImpactReactor")
	end,
	["mindustry.world.blocks.power.LightBlock"] = function()
		return (require :: any)("../world/blocks/power/LightBlock")
	end,
	["mindustry.world.blocks.power.LongPowerNode"] = function()
		return (require :: any)("../world/blocks/power/LongPowerNode")
	end,
	["mindustry.world.blocks.power.NuclearReactor"] = function()
		return (require :: any)("../world/blocks/power/NuclearReactor")
	end,
	["mindustry.world.blocks.power.PowerBlock"] = function()
		return (require :: any)("../world/blocks/power/PowerBlock")
	end,
	["mindustry.world.blocks.power.PowerDiode"] = function()
		return (require :: any)("../world/blocks/power/PowerDiode")
	end,
	["mindustry.world.blocks.power.PowerDistributor"] = function()
		return (require :: any)("../world/blocks/power/PowerDistributor")
	end,
	["mindustry.world.blocks.power.PowerGenerator"] = function()
		return (require :: any)("../world/blocks/power/PowerGenerator")
	end,
	["mindustry.world.blocks.power.PowerNode"] = function()
		return (require :: any)("../world/blocks/power/PowerNode")
	end,
	["mindustry.world.blocks.power.SolarGenerator"] = function()
		return (require :: any)("../world/blocks/power/SolarGenerator")
	end,
	["mindustry.world.blocks.power.ThermalGenerator"] = function()
		return (require :: any)("../world/blocks/power/ThermalGenerator")
	end,
	["mindustry.world.blocks.power.VariableReactor"] = function()
		return (require :: any)("../world/blocks/power/VariableReactor")
	end,
	["mindustry.world.blocks.production.AttributeCrafter"] = function()
		return (require :: any)("../world/blocks/production/AttributeCrafter")
	end,
	["mindustry.world.blocks.production.BeamDrill"] = function()
		return (require :: any)("../world/blocks/production/BeamDrill")
	end,
	["mindustry.world.blocks.production.BurstDrill"] = function()
		return (require :: any)("../world/blocks/production/BurstDrill")
	end,
	["mindustry.world.blocks.production.Drill"] = function()
		return (require :: any)("../world/blocks/production/Drill")
	end,
	["mindustry.world.blocks.production.Fracker"] = function()
		return (require :: any)("../world/blocks/production/Fracker")
	end,
	["mindustry.world.blocks.production.GenericCrafter"] = function()
		return (require :: any)("../world/blocks/production/GenericCrafter")
	end,
	["mindustry.world.blocks.production.HeatCrafter"] = function()
		return (require :: any)("../world/blocks/production/HeatCrafter")
	end,
	["mindustry.world.blocks.production.Incinerator"] = function()
		return (require :: any)("../world/blocks/production/Incinerator")
	end,
	["mindustry.world.blocks.production.ItemIncinerator"] = function()
		return (require :: any)("../world/blocks/production/ItemIncinerator")
	end,
	["mindustry.world.blocks.production.Pump"] = function()
		return (require :: any)("../world/blocks/production/Pump")
	end,
	["mindustry.world.blocks.production.Separator"] = function()
		return (require :: any)("../world/blocks/production/Separator")
	end,
	["mindustry.world.blocks.production.SingleBlockProducer"] = function()
		return (require :: any)("../world/blocks/production/SingleBlockProducer")
	end,
	["mindustry.world.blocks.production.SolidPump"] = function()
		return (require :: any)("../world/blocks/production/SolidPump")
	end,
	["mindustry.world.blocks.production.WallCrafter"] = function()
		return (require :: any)("../world/blocks/production/WallCrafter")
	end,
	["mindustry.world.blocks.sandbox.ItemSource"] = function()
		return (require :: any)("../world/blocks/sandbox/ItemSource")
	end,
	["mindustry.world.blocks.sandbox.ItemVoid"] = function()
		return (require :: any)("../world/blocks/sandbox/ItemVoid")
	end,
	["mindustry.world.blocks.sandbox.LiquidSource"] = function()
		return (require :: any)("../world/blocks/sandbox/LiquidSource")
	end,
	["mindustry.world.blocks.sandbox.LiquidVoid"] = function()
		return (require :: any)("../world/blocks/sandbox/LiquidVoid")
	end,
	["mindustry.world.blocks.sandbox.PowerSource"] = function()
		return (require :: any)("../world/blocks/sandbox/PowerSource")
	end,
	["mindustry.world.blocks.sandbox.PowerVoid"] = function()
		return (require :: any)("../world/blocks/sandbox/PowerVoid")
	end,
	["mindustry.world.blocks.storage.CoreBlock"] = function()
		return (require :: any)("../world/blocks/storage/CoreBlock")
	end,
	["mindustry.world.blocks.storage.StorageBlock"] = function()
		return (require :: any)("../world/blocks/storage/StorageBlock")
	end,
	["mindustry.world.blocks.storage.Unloader"] = function()
		return (require :: any)("../world/blocks/storage/Unloader")
	end,
	["mindustry.world.blocks.units.Reconstructor"] = function()
		return (require :: any)("../world/blocks/units/Reconstructor")
	end,
	["mindustry.world.blocks.units.RepairTower"] = function()
		return (require :: any)("../world/blocks/units/RepairTower")
	end,
	["mindustry.world.blocks.units.RepairTurret"] = function()
		return (require :: any)("../world/blocks/units/RepairTurret")
	end,
	["mindustry.world.blocks.units.UnitAssembler"] = function()
		return (require :: any)("../world/blocks/units/UnitAssembler")
	end,
	["mindustry.world.blocks.units.UnitAssemblerModule"] = function()
		return (require :: any)("../world/blocks/units/UnitAssemblerModule")
	end,
	["mindustry.world.blocks.units.UnitBlock"] = function()
		return (require :: any)("../world/blocks/units/UnitBlock")
	end,
	["mindustry.world.blocks.units.UnitCargoLoader"] = function()
		return (require :: any)("../world/blocks/units/UnitCargoLoader")
	end,
	["mindustry.world.blocks.units.UnitCargoUnloadPoint"] = function()
		return (require :: any)("../world/blocks/units/UnitCargoUnloadPoint")
	end,
	["mindustry.world.blocks.units.UnitFactory"] = function()
		return (require :: any)("../world/blocks/units/UnitFactory")
	end,
	["mindustry.world.consumers.ConsumeCoolant"] = function()
		return (require :: any)("../world/consumers/ConsumeCoolant")
	end,
	["mindustry.world.consumers.ConsumeItemCharged"] = function()
		return (require :: any)("../world/consumers/ConsumeItemCharged")
	end,
	["mindustry.world.consumers.ConsumeItemDynamic"] = function()
		return (require :: any)("../world/consumers/ConsumeItemDynamic")
	end,
	["mindustry.world.consumers.ConsumeItemEfficiency"] = function()
		return (require :: any)("../world/consumers/ConsumeItemEfficiency")
	end,
	["mindustry.world.consumers.ConsumeItemExplode"] = function()
		return (require :: any)("../world/consumers/ConsumeItemExplode")
	end,
	["mindustry.world.consumers.ConsumeItemExplosive"] = function()
		return (require :: any)("../world/consumers/ConsumeItemExplosive")
	end,
	["mindustry.world.consumers.ConsumeItemFilter"] = function()
		return (require :: any)("../world/consumers/ConsumeItemFilter")
	end,
	["mindustry.world.consumers.ConsumeItemFlammable"] = function()
		return (require :: any)("../world/consumers/ConsumeItemFlammable")
	end,
	["mindustry.world.consumers.ConsumeItemList"] = function()
		return (require :: any)("../world/consumers/ConsumeItemList")
	end,
	["mindustry.world.consumers.ConsumeItemRadioactive"] = function()
		return (require :: any)("../world/consumers/ConsumeItemRadioactive")
	end,
	["mindustry.world.consumers.ConsumeItems"] = function()
		return (require :: any)("../world/consumers/ConsumeItems")
	end,
	["mindustry.world.consumers.ConsumeLiquid"] = function()
		return (require :: any)("../world/consumers/ConsumeLiquid")
	end,
	["mindustry.world.consumers.ConsumeLiquidBase"] = function()
		return (require :: any)("../world/consumers/ConsumeLiquidBase")
	end,
	["mindustry.world.consumers.ConsumeLiquidFilter"] = function()
		return (require :: any)("../world/consumers/ConsumeLiquidFilter")
	end,
	["mindustry.world.consumers.ConsumeLiquidFlammable"] = function()
		return (require :: any)("../world/consumers/ConsumeLiquidFlammable")
	end,
	["mindustry.world.consumers.ConsumeLiquids"] = function()
		return (require :: any)("../world/consumers/ConsumeLiquids")
	end,
	["mindustry.world.consumers.ConsumeLiquidsDynamic"] = function()
		return (require :: any)("../world/consumers/ConsumeLiquidsDynamic")
	end,
	["mindustry.world.consumers.ConsumePayloadDynamic"] = function()
		return (require :: any)("../world/consumers/ConsumePayloadDynamic")
	end,
	["mindustry.world.consumers.ConsumePayloadFilter"] = function()
		return (require :: any)("../world/consumers/ConsumePayloadFilter")
	end,
	["mindustry.world.consumers.ConsumePayloads"] = function()
		return (require :: any)("../world/consumers/ConsumePayloads")
	end,
	["mindustry.world.consumers.ConsumePower"] = function()
		return (require :: any)("../world/consumers/ConsumePower")
	end,
	["mindustry.world.consumers.ConsumePowerCondition"] = function()
		return (require :: any)("../world/consumers/ConsumePowerCondition")
	end,
	["mindustry.world.consumers.ConsumePowerDynamic"] = function()
		return (require :: any)("../world/consumers/ConsumePowerDynamic")
	end,
	["mindustry.world.draw.DrawArcSmelt"] = function()
		return (require :: any)("../world/draw/DrawArcSmelt")
	end,
	["mindustry.world.draw.DrawBlock"] = function()
		return (require :: any)("../world/draw/DrawBlock")
	end,
	["mindustry.world.draw.DrawBlockParts"] = function()
		return (require :: any)("../world/draw/DrawBlockParts")
	end,
	["mindustry.world.draw.DrawBlurSpin"] = function()
		return (require :: any)("../world/draw/DrawBlurSpin")
	end,
	["mindustry.world.draw.DrawBubbles"] = function()
		return (require :: any)("../world/draw/DrawBubbles")
	end,
	["mindustry.world.draw.DrawCells"] = function()
		return (require :: any)("../world/draw/DrawCells")
	end,
	["mindustry.world.draw.DrawCircles"] = function()
		return (require :: any)("../world/draw/DrawCircles")
	end,
	["mindustry.world.draw.DrawCrucibleFlame"] = function()
		return (require :: any)("../world/draw/DrawCrucibleFlame")
	end,
	["mindustry.world.draw.DrawCultivator"] = function()
		return (require :: any)("../world/draw/DrawCultivator")
	end,
	["mindustry.world.draw.DrawDefault"] = function()
		return (require :: any)("../world/draw/DrawDefault")
	end,
	["mindustry.world.draw.DrawFade"] = function()
		return (require :: any)("../world/draw/DrawFade")
	end,
	["mindustry.world.draw.DrawFlame"] = function()
		return (require :: any)("../world/draw/DrawFlame")
	end,
	["mindustry.world.draw.DrawFrames"] = function()
		return (require :: any)("../world/draw/DrawFrames")
	end,
	["mindustry.world.draw.DrawGlowRegion"] = function()
		return (require :: any)("../world/draw/DrawGlowRegion")
	end,
	["mindustry.world.draw.DrawHeatInput"] = function()
		return (require :: any)("../world/draw/DrawHeatInput")
	end,
	["mindustry.world.draw.DrawHeatOutput"] = function()
		return (require :: any)("../world/draw/DrawHeatOutput")
	end,
	["mindustry.world.draw.DrawHeatRegion"] = function()
		return (require :: any)("../world/draw/DrawHeatRegion")
	end,
	["mindustry.world.draw.DrawLiquidOutputs"] = function()
		return (require :: any)("../world/draw/DrawLiquidOutputs")
	end,
	["mindustry.world.draw.DrawLiquidRegion"] = function()
		return (require :: any)("../world/draw/DrawLiquidRegion")
	end,
	["mindustry.world.draw.DrawLiquidTile"] = function()
		return (require :: any)("../world/draw/DrawLiquidTile")
	end,
	["mindustry.world.draw.DrawMulti"] = function()
		return (require :: any)("../world/draw/DrawMulti")
	end,
	["mindustry.world.draw.DrawMultiWeave"] = function()
		return (require :: any)("../world/draw/DrawMultiWeave")
	end,
	["mindustry.world.draw.DrawParticles"] = function()
		return (require :: any)("../world/draw/DrawParticles")
	end,
	["mindustry.world.draw.DrawPistons"] = function()
		return (require :: any)("../world/draw/DrawPistons")
	end,
	["mindustry.world.draw.DrawPlasma"] = function()
		return (require :: any)("../world/draw/DrawPlasma")
	end,
	["mindustry.world.draw.DrawPower"] = function()
		return (require :: any)("../world/draw/DrawPower")
	end,
	["mindustry.world.draw.DrawPulseShape"] = function()
		return (require :: any)("../world/draw/DrawPulseShape")
	end,
	["mindustry.world.draw.DrawPumpLiquid"] = function()
		return (require :: any)("../world/draw/DrawPumpLiquid")
	end,
	["mindustry.world.draw.DrawRegion"] = function()
		return (require :: any)("../world/draw/DrawRegion")
	end,
	["mindustry.world.draw.DrawShape"] = function()
		return (require :: any)("../world/draw/DrawShape")
	end,
	["mindustry.world.draw.DrawSideRegion"] = function()
		return (require :: any)("../world/draw/DrawSideRegion")
	end,
	["mindustry.world.draw.DrawSoftParticles"] = function()
		return (require :: any)("../world/draw/DrawSoftParticles")
	end,
	["mindustry.world.draw.DrawSpikes"] = function()
		return (require :: any)("../world/draw/DrawSpikes")
	end,
	["mindustry.world.draw.DrawTurret"] = function()
		return (require :: any)("../world/draw/DrawTurret")
	end,
	["mindustry.world.draw.DrawWarmupRegion"] = function()
		return (require :: any)("../world/draw/DrawWarmupRegion")
	end,
	["mindustry.world.draw.DrawWeave"] = function()
		return (require :: any)("../world/draw/DrawWeave")
	end,
	["mindustry.world.meta.Attribute"] = function()
		return (require :: any)("../world/meta/Attribute")
	end,
	["mindustry.world.meta.BlockFlag"] = function()
		return (require :: any)("../world/meta/BlockFlag")
	end,
	["mindustry.world.meta.BlockGroup"] = function()
		return (require :: any)("../world/meta/BlockGroup")
	end,
	["mindustry.world.meta.BlockStatus"] = function()
		return (require :: any)("../world/meta/BlockStatus")
	end,
	["mindustry.world.meta.BuildVisibility"] = function()
		return (require :: any)("../world/meta/BuildVisibility")
	end,
	["mindustry.world.meta.Env"] = function()
		return (require :: any)("../world/meta/Env")
	end,
	["mindustry.world.meta.Stat"] = function()
		return (require :: any)("../world/meta/Stat")
	end,
	["mindustry.world.meta.StatCat"] = function()
		return (require :: any)("../world/meta/StatCat")
	end,
	["mindustry.world.meta.StatUnit"] = function()
		return (require :: any)("../world/meta/StatUnit")
	end,
	["mindustry.world.meta.Stats"] = function()
		return (require :: any)("../world/meta/Stats")
	end,
}

-- The Java classes a config can be keyed by that aren't the port's modules: the key Block keeps for each.
local CONFIG_KEYS: { [string]: string } = {
	["void"] = "VOID",
	["java.lang.Boolean"] = "BOOLEAN",
	["java.lang.Character"] = "CHARACTER",
	["java.lang.Integer"] = "INTEGER",
	["java.lang.String"] = "STRING",
	["[B"] = "BYTE_ARRAY",
	["[I"] = "INT_ARRAY",
	["[Larc.math.geom.Point2;"] = "POINT2_ARRAY",
}

-- What module() found for each class name asked for, so that each is required once: a build asks thousands of times, and
-- a require costs far more than a lookup.
local modules: { [string]: any } = {}

-- The effects, by id from 1: Java's Effect.all.
function ContentData.effects(): { any }
	return MODULES["mindustry.entities.Effect"]().all
end

-- The ported module for a Java class name, or nil.
function ContentData.module(className: string): any
	local module = modules[className]
	if module == nil then
		local get = MODULES[className]
		if get ~= nil then
			module = get()
		else
			local key = CONFIG_KEYS[className]
			module = if key ~= nil then (require :: any)("../world/Block")[key] else nil
		end
		modules[className] = module
	end
	return module
end

-- The object a static field names ("mindustry.world.meta.BuildVisibility.shown"), or nil if its class isn't ported.
function ContentData.static(name: string): any
	local className, field = string.match(name, "^(.*)%.([^.]+)$")
	local module = ContentData.module(className :: string)
	if module == nil then
		return nil
	end
	local value = module[field :: string]
	if value == nil then
		error(`ContentData: {className} is ported but has no static {field}`, 2)
	end
	return value
end

-- The color a dump's "static" names: a static field of Color or Pal, or a team's ("mindustry.game.Team.crux.color").
function ContentData.color(name: string): any
	local team = string.match(name, "^(mindustry%.game%.Team%.%w+)%.color$")
	local color = if team ~= nil then ContentData.static(team).color else ContentData.static(name)
	return assert(color, name)
end

-- The types whose entries were asked for since the last release.
local asked: { [string]: Data } = {}

local function dataOf(typeName: string): Data
	local get = DATA[typeName]
	if get == nil then
		error(`ContentData: no data for type '{typeName}'`, 3)
	end
	local data = get()
	asked[typeName] = data
	data.load(Threads.rest)
	return data
end

-- Stand-ins --------------------------------------------------------------------------------------------------------

-- Each stand-in's class: one per data type, keyed by the class table. A stand-in content object's getContentType gives
-- its type; init and postInit pass over it.
local standInClasses: { [any]: boolean } = {}
local standInByType: { [string]: any } = {}

local function standInClass(typeName: string): any
	local class = standInByType[typeName]
	if class == nil then
		local contentType = ContentType[typeName]
		class = {}
		class.__index = class
		function class.getContentType(_self: any): any
			return contentType
		end
		-- Not ported: the stand-in's values stay the constructed ones.
		function class.init(_self: any) end
		function class.postInit(_self: any) end
		standInByType[typeName] = class
		standInClasses[class] = true
	end
	return class
end

-- Whether x is a stand-in: content, an effect or a tech node whose class isn't ported yet.
function ContentData.isStandIn(x: any): boolean
	return type(x) == "table" and standInClasses[getmetatable(x) :: any] == true
end

-- A Java long[] the dump wrote as numbers, as the port keeps one (Bits): two unsigned 32-bit halves a word, the low
-- half first. A word past 2^53 in size can't have come through the dump exactly, so it errors.
function ContentData.longHalves(words: { number }): { number }
	local out = table.create(#words * 2)
	for i, word in words do
		if word ~= math.floor(word) or math.abs(word) >= 2 ^ 53 then
			error(`ContentData: long word {i - 1} ({word}) isn't exact in the dump`, 2)
		end
		local lo = word % 2 ^ 32
		out[2 * i - 1] = lo
		out[2 * i] = ((word - lo) / 2 ^ 32) % 2 ^ 32
	end
	return out
end

-- Building ---------------------------------------------------------------------------------------------------------

-- What finish has yet to fill: each entry with the object made for it, in the order made.
local building: { { entry: Entry, object: any } } = {}

-- The tech nodes (TechTree.all), by index from 1.
local techNodes: { any } = {}

-- How many effects the dump has: Fx's own, and the ones the base content's constructors make.
local baseEffectCount = 0

-- The colors that more than one field holds, by the dump's number, and the ones of them that an effect holds, which
-- stay from one build of the content to the next as the effects do.
local colors: { [number]: any } = {}
local effectColors: { [number]: any } = {}

-- Every object a holder's static field names, by "Holder.field".
local fields: { [string]: any } = {}

local function setField(entry: Entry, object: any, holderName: string?, holder: { [string]: any }?)
	local name = entry["$field"]
	if name == nil then
		return
	end
	fields[name] = object
	if holder ~= nil then
		local prefix, field = string.match(name, "^([^.]+)%.(.+)$")
		if prefix ~= holderName then
			error(`ContentData: {name} isn't a field of {holderName}`, 3)
		end
		holder[field :: string] = object
	end
end

-- Overrides that only draw: an anonymous class overriding nothing else (UnitTypes' dummy, the one case in the dump) is
-- built as its superclass, and UnitTypes.load gives dummy its own drawBody.
local DRAW_ONLY: { [string]: boolean } = { drawBody = true }

local function construct(typeName: string, entry: Entry): any
	local contentType = ContentType[typeName]
	local class = ContentData.module(entry["$class"])
	if class == nil and entry["$anon"] then
		local drawsOnly = true
		for _, override in entry["$overrides"] do
			if not DRAW_ONLY[override] then
				drawsOnly = false
			end
		end
		if drawsOnly then
			-- An anonymous class that only sets fields (Java's double-brace initializer) is its superclass,
			-- and so is one that only overrides drawing.
			class = ContentData.module(entry["$extends"])
		end
	end
	if class ~= nil then
		-- Content takes its name, or nothing when unnamed (a bullet). Anything else takes nothing: a tech node's
		-- name is its root's, not content's.
		local bullets = Vars.content:getBy(ContentType.bullet)
		local known = bullets.size
		local object = if contentType ~= nil and entry.name ~= nil then class.new(entry.name) else class.new()
		if typeName ~= "bullet" then
			-- A bullet its constructor made (MassDriver's bolt) is an entry of the dump too, which finish gives it.
			bullets:truncate(known)
		end
		return object
	end
	local object = setmetatable({ ["$class"] = entry["$class"] }, standInClass(typeName)) :: any
	if contentType ~= nil then
		-- Content's constructor, and MappableContent's for named content.
		object.id = Vars.content:getBy(contentType).size
		Vars.content:handleContent(object)
		if entry.name ~= nil and typeName ~= "bullet" then
			object.name = Vars.content:transformName(entry.name)
			Vars.content:handleMappableContent(object)
		end
	end
	return object
end

-- Constructs every entry of a type, in id order, setting each one a holder's field names on that holder (holderName is
-- its class's simple name, "Items"). finish sets their values. With include, only the entries it accepts: for a type
-- whose content several of upstream's classes make, each loading its own in turn (SerpuloTechTree and ErekirTechTree).
-- It returns the objects made.
function ContentData.load(
	typeName: string,
	holderName: string?,
	holder: { [string]: any }?,
	include: ((entry: Entry) -> boolean)?
): { any }
	local data = dataOf(typeName)
	local contentType = ContentType[typeName]
	local made = {}
	for i, entry in data.entries do
		if include ~= nil and not include(entry) then
			continue
		end
		Threads.rest()
		local object = construct(typeName, entry)
		if contentType ~= nil and object.id ~= entry.id then
			error(`ContentData: {typeName} '{entry.name}' got id {object.id}, upstream's is {entry.id}`, 2)
		end
		if typeName == "techtree" then
			if entry["$tech"] ~= i - 1 then
				error(`ContentData: tech node {i - 1} is upstream's {entry["$tech"]}`, 2)
			end
			techNodes[i] = object
		end
		setField(entry, object, holderName, holder)
		table.insert(building, { entry = entry, object = object })
		table.insert(made, object)
	end
	return made
end

-- Loads the nodes of the tech tree of this name, and returns its root.
function ContentData.loadTree(name: string): any
	local entries = dataOf("techtree").entries
	local made = ContentData.load("techtree", nil, nil, function(entry: Entry): boolean
		local root = if entry.rootNode == nil then entry else entries[entry.rootNode["$tech"] + 1]
		return root.name == name
	end)
	return made[1] or error(`ContentData: no tech tree {name}`, 2)
end

-- Values -----------------------------------------------------------------------------------------------------------

-- Whether x's class is cls or extends it.
local function isA(x: any, cls: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == cls then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

-- Stacks, which are plain values that nothing adopts later: they are made in their classes.
local STACKS: { [string]: boolean } = {
	["mindustry.type.ItemStack"] = true,
	["mindustry.type.LiquidStack"] = true,
	["mindustry.type.PayloadStack"] = true,
}

local function resolveRef(ref: string): any
	local typeName, name = string.match(ref, "^([^/#]+)/(.+)$")
	if typeName ~= nil then
		local found = Vars.content:getNamesBy(ContentType[typeName]):get(name)
		if found == nil then
			error(`ContentData: no content {ref}`, 0)
		end
		return found
	end
	local unnamedType, id = string.match(ref, "^([^/#]+)#(%d+)$")
	if unnamedType == nil then
		error(`ContentData: bad reference '{ref}'`, 0)
	end
	local found = Vars.content:getByID(ContentType[unnamedType :: string], tonumber(id) :: number)
	if found == nil then
		error(`ContentData: no content {ref}`, 0)
	end
	return found
end

local PATTERNS = "mindustry.entities.pattern."

local FLOATS = { NaN = 0 / 0, Infinity = math.huge, ["-Infinity"] = -math.huge }

local decode: (value: any, current: any, path: string, seen: { [string]: any }) -> any

-- The planet generators' fields that the port holds under another name: a method's, or one that hides its superclass's.
local GENERATOR_FIELDS: { [string]: { [string]: string } } = {
	["mindustry.maps.planet.AsteroidGenerator"] = {
		ore = "oreField",
		rand = "asteroidRand",
		["rand@mindustry.maps.generators.BasicGenerator"] = "rand",
		seed = "asteroidSeed",
		["seed@mindustry.maps.generators.PlanetGenerator"] = "seed",
	},
	["mindustry.maps.planet.ErekirPlanetGenerator"] = { ore = "oreField" },
	["mindustry.maps.planet.SerpuloPlanetGenerator"] = { ore = "oreField" },
	["mindustry.maps.planet.TantrosPlanetGenerator"] = { ore = "oreField" },
}

-- Sets an object's fields from the dump's: those of a ported object into it, as their current values decide.
local function fill(object: any, value: { [string]: any }, path: string, seen: { [string]: any })
	seen[path] = object
	local renamed = GENERATOR_FIELDS[value["$class"]]
	-- The fields that hold plain values, but for the markers ("$class"), and then those that hold tables, by name: the dump's order, which "$same"
	-- paths count on.
	local tables: { string } = {}
	for key, plain in value do
		if type(plain) == "table" then
			-- "$"
			if string.byte(key) ~= 36 then
				table.insert(tables, key)
			end
		elseif string.byte(key) ~= 36 then
			object[if renamed ~= nil then renamed[key] or key else key] = plain
		end
	end
	if #tables > 1 then
		table.sort(tables)
	end
	for _, key in tables do
		local field, inner = if renamed ~= nil then renamed[key] or key else key, value[key]
		-- Most are a reference, which has no place of its own.
		local ref = inner["$ref"]
		if ref ~= nil and not inner["$null"] then
			object[field] = resolveRef(ref)
		else
			object[field] = decode(inner, object[field], `{path}.{key}`, seen)
		end
	end
end

-- The combinators of a part's progress whose Java overloads the port tells apart by name, as DrawPart's header says.
local PROGRESS_OVERLOADS = { add = "addPartProgress", mul = "mulPartProgress", curve = "curveInterp" }

-- The function that a dumped lambda's "$fn" says it is: an Interp or a part's progress that upstream names, or a
-- progress made from others.
function ContentData.func(value: any, path: string, seen: { [string]: any }): any
	local fn = value["$fn"]
	if value["$lambda"] == "arc.math.Interp" then
		return Interp[fn] or error(`ContentData: no Interp.{fn}`, 0)
	end
	local PartProgress = (require :: any)("../entities/part/DrawPart").PartProgress
	if type(fn) == "string" then
		return PartProgress[fn] or error(`ContentData: no PartProgress.{fn}`, 0)
	end
	local args = {}
	for i = 2, #fn do
		args[i - 1] = decode(fn[i], nil, `{path}({i - 2})`, seen)
	end
	local name = fn[1]
	if type(args[2]) == "function" and PROGRESS_OVERLOADS[name] ~= nil then
		name = PROGRESS_OVERLOADS[name]
	end
	local make = PartProgress[name] or error(`ContentData: no PartProgress.{name}`, 0)
	return make(table.unpack(args))
end

local LAMBDA_HOLDERS: { [string]: () -> any } = {
	Blocks = function()
		return (require :: any)("./Blocks")
	end,
	UnitTypes = function()
		return (require :: any)("./UnitTypes")
	end,
}

-- The function of a lambda that a content class writes in place, or nil if the port hasn't written it: from that
-- class's lambdas, made with the numbers it captured.
function ContentData.ownLambda(value: any): any?
	local name = value["$lambda"] or ""
	local holder = LAMBDA_HOLDERS[string.match(name, "^mindustry%.content%.(%a+)%$") or ""]
	if holder == nil then
		return nil
	end
	local make = holder().lambdas[name]
	return if make ~= nil then make(table.unpack(value["$held"] or {})) else nil
end

-- The function a dumped Interp object is, or nil if value isn't one of those the content has: the powers.
function ContentData.interp(value: any): any?
	local name = string.match(value["$class"] or "", "^arc%.math%.Interp%$(Pow%a*)$")
	return if name ~= nil then Interp[name].new(value.power) else nil
end

-- An array, a list or a set: item i's path is path[i - 1], its Java index. Most hold numbers and strings, which have no use for theirs.
local function decodeArray(value: any, current: any, path: string, seen: { [string]: any }): any
	if isA(current, Seq) or isA(current, ObjectSet) then
		seen[path] = current
		current:clear()
		for i, item in value do
			current:add(if type(item) == "table" then decode(item, nil, `{path}[{i - 1}]`, seen) else item)
		end
		return current
	end
	local out: any = table.create(#value)
	seen[path] = out
	for i, item in value do
		if type(item) ~= "table" then
			out[i] = item
			continue
		end
		out[i] = decode(item, nil, `{path}[{i - 1}]`, seen)
		if out[i] == nil then
			-- A Java array with a null in it: n tells how long it is, as table.pack's does.
			out.n = #value
		end
	end
	return out
end

decode = function(value: any, current: any, path: string, seen: { [string]: any }): any
	if type(value) ~= "table" then
		return value
	elseif value[1] ~= nil then
		-- None of the marked ones has items of its own.
		return decodeArray(value, current, path, seen)
	end
	if value["$null"] then
		return nil
	elseif value["$ref"] ~= nil then
		return resolveRef(value["$ref"])
	elseif value["$color"] ~= nil then
		if value.static ~= nil then
			return ContentData.color(value.static)
		end
		local found = if value.shared ~= nil then colors[value.shared] else nil
		if found == nil then
			local rgba = value.rgba
			found = if rgba ~= nil
				then Color.new(rgba[1], rgba[2], rgba[3], rgba[4])
				else Color.valueOf(value["$color"])
			if value.shared ~= nil then
				colors[value.shared] = found
			end
		end
		return found
	elseif value["$static"] ~= nil then
		local found = ContentData.static(value["$static"])
		return if found ~= nil then found else value
	elseif value["$javaclass"] ~= nil then
		local module = ContentData.module(value["$javaclass"])
		return if module ~= nil then module else value
	elseif value["$float"] ~= nil then
		return FLOATS[value["$float"]]
	elseif value["$double"] ~= nil then
		return FloatingDecimal.parseDouble(value["$double"])
	elseif value["$effect"] ~= nil then
		local effect = ContentData.effects()[value["$effect"] + 1]
		if effect == nil then
			error(`ContentData: no effect {value["$effect"]} at {path}`, 0)
		end
		return effect
	elseif value["$tech"] ~= nil then
		local node = techNodes[value["$tech"] + 1]
		if node == nil then
			error(`ContentData: no tech node {value["$tech"]} at {path}`, 0)
		end
		return node
	elseif value["$same"] ~= nil then
		local same = seen[value["$same"]]
		if same == nil then
			error(`ContentData: {path} is the same as {value["$same"]}, which isn't decoded`, 0)
		end
		return same
	elseif value["$fn"] ~= nil then
		return ContentData.func(value, path, seen)
	elseif value["$lambda"] ~= nil or value["$rand"] ~= nil then
		local own = ContentData.ownLambda(value)
		if own ~= nil then
			return own
		end
		-- Behavior and a clock-seeded generator: the port's own, where its constructor made one.
		return if current ~= nil then current else value
	elseif value["$enum"] ~= nil then
		local enum = ContentData.module(value["$of"])
		if enum == nil then
			return value
		end
		local constant = enum[value["$enum"]]
		if constant == nil then
			error(`ContentData: {value["$of"]} is ported but has no constant {value["$enum"]}`, 0)
		end
		return constant
	elseif value["$map"] ~= nil then
		if isA(current, ObjectMap) then
			seen[path] = current
			-- a value that is behavior (a config's handler) is the one the constructor put there
			local before: { [any]: any } = {}
			for _, entry in current do
				before[entry.key] = entry.value
			end
			current:clear()
			for i, pair in value["$map"] do
				local at = `{path}\{{i - 1}}`
				local key = decode(pair[1], nil, at, seen)
				current:put(key, decode(pair[2], before[key], at, seen))
			end
			return current
		elseif isA(current, ObjectFloatMap) or isA(current, ObjectIntMap) then
			seen[path] = current
			current:clear()
			for i, pair in value["$map"] do
				local at = `{path}\{{i - 1}}`
				current:put(decode(pair[1], nil, at, seen), decode(pair[2], nil, at, seen))
			end
			return current
		end
		local entries = {}
		local out = { ["$map"] = entries }
		seen[path] = out
		for i, pair in value["$map"] do
			local at = `{path}\{{i - 1}}`
			entries[i] = { decode(pair[1], nil, at, seen), decode(pair[2], nil, at, seen) }
		end
		return out
	elseif STACKS[value["$class"]] ~= nil and current == nil then
		local stack = setmetatable({}, ContentData.module(value["$class"]))
		fill(stack, value, path, seen)
		return stack
	elseif value["$class"] ~= nil then
		local interp = ContentData.interp(value)
		if interp ~= nil then
			seen[path] = interp
			return interp
		end
		if
			value["$class"] == "mindustry.game.Schematic"
			and type(current) == "table"
			and getmetatable(current) ~= nil
		then
			-- a generator's launch loadout: Loadouts' own, which its constructor put there and others share
			seen[path] = current
			return current
		end
		if isA(current, KeyBind) then
			-- Binding's own, which the player's settings change, and which every command that names it shares.
			seen[path] = current
			return current
		end
		if isA(current, Bits) then
			seen[path] = current
			current.bits = ContentData.longHalves(value.bits)
			return current
		end
		if isA(current, DrawBlock) then
			-- A block's constructor-made drawer: fill it only when the dump's drawer is of its
			-- class (an anonymous one's superclass counts, as adoption counts it). Otherwise
			-- decode as the plain table below, which Block's init adopts into its own class;
			-- filling a DrawMulti's fields into a DrawDefault would keep the wrong class.
			local class = ContentData.module(value["$class"])
			if class == nil and value["$anon"] and value["$overrides"] ~= nil and #value["$overrides"] == 0 then
				class = ContentData.module(value["$extends"])
			end
			if class ~= nil and isA(current, class) then
				fill(current, value, path, seen)
				return current
			end
		elseif
			string.find(value["$class"], PATTERNS, 1, true) == 1
			or value["$extends"] ~= nil and string.find(value["$extends"], PATTERNS, 1, true) == 1
		then
			-- A shoot pattern, which nothing adopts later: a turret's constructor makes a plain ShootPattern, which must
			-- not keep its class when upstream's block has another.
			local class = ContentData.module(value["$class"]) or ContentData.module(value["$extends"])
			local pattern = if type(current) == "table" and getmetatable(current) == class then current else class.new()
			fill(pattern, value, path, seen)
			return pattern
		elseif type(current) == "table" and getmetatable(current) ~= nil and not ContentData.isStandIn(current) then
			fill(current, value, path, seen)
			return current
		end
		-- A drawn part and what it holds: its class, which init gives nothing else a unit, a weapon or a bullet holds.
		-- A tech node's objectives have only their class to say what they ask.
		-- A planet's data is its class's, whose presets SectorPreset asks.
		local name = if value["$anon"] and #value["$overrides"] == 0 then value["$extends"] else value["$class"]
		-- A planet's generator is made by its own constructor, as Planets does.
		if
			string.find(name, "^mindustry%.entities%.part%.")
			or string.find(name, "^mindustry%.game%.Objectives%$")
			or string.find(name, "^mindustry%.maps%.planet%.")
			or name == "mindustry.type.Planet$PlanetData"
		then
			local class = ContentData.module(name)
			if class ~= nil then
				local part = class.new()
				fill(part, value, path, seen)
				return part
			end
		end
		local object = {
			["$class"] = value["$class"],
			["$anon"] = value["$anon"],
			["$extends"] = value["$extends"],
			["$overrides"] = value["$overrides"],
		}
		fill(object, value, path, seen)
		return object
	end
	return decodeArray(value, current, path, seen)
end

-- Sets every loaded entry's values from the dump. ContentLoader.createBaseContent calls it once every type is loaded.
function ContentData.finish()
	local done = building
	building = {}
	colors = table.clone(effectColors)
	local named = {}
	for _, built in done do
		Threads.rest()
		local object, entry = built.object, built.entry
		-- The dump was made without texts, so a localized name in it is the content's own. The constructor's is the bundle's.
		local localized = object.localizedName
		-- It was made without settings too, so nothing in it is unlocked. The constructor read what is.
		local unlocked = object.unlocked
		fill(object, entry, "", {})
		if unlocked ~= nil then
			object.unlocked = unlocked
		end
		if localized ~= nil and entry.localizedName ~= nil then
			if entry.localizedName == entry.name then
				object.localizedName = localized
			else
				table.insert(named, object)
			end
		end
	end
	-- Ores: OreBlock's constructor gives them their item's.
	for _, ore in named do
		ore.localizedName = ore.itemDrop.localizedName
	end
	for _, built in done do
		Threads.rest()
		if built.entry["$tech"] ~= nil then
			-- What TechNode's constructor does with the values it takes: a node shares its root's cost multipliers, and
			-- reads what has been paid of its requirements from the settings.
			local node = built.object
			if node.rootNode ~= nil then
				node.researchCostMultipliers = node.rootNode.researchCostMultipliers
			end
			node:setupRequirements(node.requirements)
		end
	end
	-- Upstream's presets have their planets' own sectors from their constructors on. The client reads its saves before the
	-- content's init, and gives each sector its own by them.
	local Planet, SectorPreset =
		ContentData.module("mindustry.type.Planet"), ContentData.module("mindustry.type.SectorPreset")
	for _, class in { Planet, SectorPreset } do
		for _, built in done do
			if isA(built.object, class) then
				Threads.rest()
				if class == Planet then
					built.object:ensureSectors()
				else
					built.object:resolveSectors()
				end
			end
		end
	end
	-- What this build's constructors made is in the dump, so each block has that one now. What an init or a pack makes
	-- joins the list after the dump's, as in Java: the last build's go.
	local effects = ContentData.effects()
	for i = #effects, baseEffectCount + 1, -1 do
		effects[i] = nil
	end
	ContentData.release()
end

-- Lets go of the dump's entries, and of what is known of them, some 25 MB. Who asks for one later has it made again.
function ContentData.release()
	for _, data in asked do
		data.release()
	end
	table.clear(asked)
end

-- The classes that make effects of their own, by the lambda that renders one, as the dump names it: the ones in
-- UnitTypes' weapons, and PayloadMassDriver's transferEffect.
local RENDERER_HOLDERS: { [string]: () -> any } = {
	["mindustry.world.blocks.payloads.PayloadMassDriver"] = lazy(function()
		return (require :: any)("../world/blocks/payloads/PayloadMassDriver")
	end),
}
for _, lambda in { "$32$1$1", "$35$1$1", "$40$1$1", "$44$1$1", "$45$2$1", "$46$2$4" } do
	RENDERER_HOLDERS["mindustry.content.UnitTypes" .. lambda] = lazy(function()
		return (require :: any)("./UnitTypes")
	end)
end

-- Builds the effects, Fx's static fields, into the holder: Fx's static initializer. Effects aren't content and refer
-- only to each other, so this needs no content loaded.
function ContentData.loadEffects(holder: { [string]: any })
	local data = dataOf("effect")
	-- An anonymous class that only sets fields is its superclass. The fill below sets every value the dump has, so new
	-- takes nothing.
	local Effect = MODULES["mindustry.entities.Effect"]()
	-- Fx's class loads before anything makes an effect: what a spec made without it goes.
	local effects = Effect.all
	table.clear(effects)
	local made = {}
	for i, entry in data.entries do
		if entry.id ~= i - 1 then
			error(`ContentData: effect {i - 1} is upstream's {entry.id}`, 2)
		end
		local class = MODULES[entry["$class"]]
		if class == nil and entry["$anon"] and #entry["$overrides"] == 0 then
			class = MODULES[entry["$extends"]]
		end
		local object = if class ~= nil then class().new() else Effect.new()
		effects[i] = object
		made[i] = object
		setField(entry, object, "Fx", holder)
	end
	baseEffectCount = #data.entries
	colors = {}
	-- A renderer is a lambda, which the dump only names: Fx's effects have theirs in Fx.renderers, by field, and one
	-- made inside another content class has its own in that class's renderers, by lambda and then in order.
	local seen: { [string]: number } = {}
	for i, entry in data.entries do
		Threads.rest()
		local object = made[i]
		fill(object, entry, "", {})
		local lambda = entry.renderer["$lambda"]
		local field = entry["$field"]
		if field ~= nil then
			object.renderer = holder.renderers[string.sub(field, 4)]
		elseif RENDERER_HOLDERS[lambda] ~= nil then
			local nth = (seen[lambda] or 0) + 1
			seen[lambda] = nth
			object.renderer = function(e: any)
				RENDERER_HOLDERS[lambda]().renderers[lambda][nth](e)
			end
		end
	end
	effectColors = colors
end

-- The object a holder's static field names ("Blocks.scrapWall"), as the last load made it.
function ContentData.field(name: string): any
	return fields[name]
end

-- The tech nodes, TechTree.all's, by index from 1, as the last load made them.
function ContentData.techNodes(): { any }
	return techNodes
end

-- The dump's entries of a type: the constructed values, for the content check.
function ContentData.entries(typeName: string): { Entry }
	return dataOf(typeName).entries
end

return table.freeze(ContentData)
