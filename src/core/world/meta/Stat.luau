--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/Stat.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: the statics are the module's fields.

-- Describes one type of stat for content. Each one registers itself in `all` (a Seq) at construction, which gives
-- it its id; the statics below are in upstream's order, so the ids match.
local Core = require("../../arc/Core")
local Seq = require("../../arc/struct/Seq")
local StatCat = require("./StatCat")

local Stat = {}
Stat.__index = Stat

export type Stat = typeof(setmetatable({} :: { category: any, name: string, id: number }, Stat))

Stat.all = Seq.new()

function Stat.new(name: string, category: any?): Stat
	local self = setmetatable({ category = category or StatCat.general, name = name, id = Stat.all.size }, Stat)
	Stat.all:add(self)
	return self
end

function Stat.localized(self: Stat): string
	return Core.bundle:get("stat." .. string.lower(self.name))
end

function Stat.toString(self: Stat): string
	return self.name
end

function Stat.compareTo(self: Stat, o: Stat): number
	return self.id - o.id
end

local items, liquids, power, crafting, func, optional =
	StatCat.items, StatCat.liquids, StatCat.power, StatCat.crafting, StatCat["function"], StatCat.optional

Stat.health = Stat.new("health")
Stat.armor = Stat.new("armor")
Stat.size = Stat.new("size")
Stat.displaySize = Stat.new("displaySize")
Stat.buildTime = Stat.new("buildTime")
Stat.buildCost = Stat.new("buildCost")
Stat.memoryCapacity = Stat.new("memoryCapacity")
Stat.explosiveness = Stat.new("explosiveness")
Stat.flammability = Stat.new("flammability")
Stat.radioactivity = Stat.new("radioactivity")
Stat.charge = Stat.new("charge")
Stat.heatCapacity = Stat.new("heatCapacity")
Stat.viscosity = Stat.new("viscosity")
Stat.temperature = Stat.new("temperature")
Stat.flying = Stat.new("flying")
Stat.speed = Stat.new("speed")
Stat.buildSpeed = Stat.new("buildSpeed")
Stat.mineSpeed = Stat.new("mineSpeed")
Stat.mineTier = Stat.new("mineTier")
Stat.payloadCapacity = Stat.new("payloadCapacity")
Stat.baseDeflectChance = Stat.new("baseDeflectChance")
Stat.lightningChance = Stat.new("lightningChance")
Stat.lightningDamage = Stat.new("lightningDamage")
Stat.abilities = Stat.new("abilities")
Stat.canBoost = Stat.new("canBoost")
Stat.boostingSpeed = Stat.new("boostingspeed")
Stat.maxUnits = Stat.new("maxUnits")
Stat.damageMultiplier = Stat.new("damageMultiplier")
Stat.healthMultiplier = Stat.new("healthMultiplier")
Stat.speedMultiplier = Stat.new("speedMultiplier")
Stat.reloadMultiplier = Stat.new("reloadMultiplier")
Stat.buildSpeedMultiplier = Stat.new("buildSpeedMultiplier")
Stat.reactive = Stat.new("reactive")
Stat.healing = Stat.new("healing")
Stat.immunities = Stat.new("immunities")
Stat.itemCapacity = Stat.new("itemCapacity", items)
Stat.itemsMoved = Stat.new("itemsMoved", items)
Stat.launchTime = Stat.new("launchTime", items)
Stat.maxConsecutive = Stat.new("maxConsecutive", items)
Stat.liquidCapacity = Stat.new("liquidCapacity", liquids)
Stat.powerCapacity = Stat.new("powerCapacity", power)
Stat.powerUse = Stat.new("powerUse", power)
Stat.powerDamage = Stat.new("powerDamage", power)
Stat.powerRange = Stat.new("powerRange", power)
Stat.powerConnections = Stat.new("powerConnections", power)
Stat.basePowerGeneration = Stat.new("basePowerGeneration", power)
Stat.meltdownTime = Stat.new("meltdownTime", power)
Stat.warmupTime = Stat.new("warmupTime", power)
Stat.tiles = Stat.new("tiles", crafting)
Stat.input = Stat.new("input", crafting)
Stat.output = Stat.new("output", crafting)
Stat.productionTime = Stat.new("productionTime", crafting)
Stat.maxEfficiency = Stat.new("maxEfficiency", crafting)
Stat.drillTier = Stat.new("drillTier", crafting)
Stat.drillSpeed = Stat.new("drillSpeed", crafting)
Stat.linkRange = Stat.new("linkRange", crafting)
Stat.instructions = Stat.new("instructions", crafting)
Stat.weapons = Stat.new("weapons", func)
Stat.bullet = Stat.new("bullet", func)
Stat.speedIncrease = Stat.new("speedIncrease", func)
Stat.repairTime = Stat.new("repairTime", func)
Stat.repairSpeed = Stat.new("repairSpeed", func)
Stat.range = Stat.new("range", func)
Stat.shootRange = Stat.new("shootRange", func)
Stat.inaccuracy = Stat.new("inaccuracy", func)
Stat.shots = Stat.new("shots", func)
Stat.reload = Stat.new("reload", func)
Stat.crushDamage = Stat.new("crushDamage", func)
Stat.legSplashDamage = Stat.new("legSplashDamage", func)
Stat.targetsAir = Stat.new("targetsAir", func)
Stat.targetsGround = Stat.new("targetsGround", func)
Stat.damage = Stat.new("damage", func)
Stat.status = Stat.new("status", func)
Stat.frequency = Stat.new("frequency", func)
Stat.ammo = Stat.new("ammo", func)
Stat.ammoCapacity = Stat.new("ammoCapacity", func)
Stat.ammoUse = Stat.new("ammoUse", func)
Stat.shieldHealth = Stat.new("shieldHealth", func)
Stat.cooldownTime = Stat.new("cooldownTime", func)
Stat.regenerationRate = Stat.new("regenerationRate", func)
Stat.activationTime = Stat.new("activationTime", func)
Stat.moduleTier = Stat.new("moduletier", func)
Stat.unitType = Stat.new("unittype", func)
Stat.receiveRate = Stat.new("receiveRate", func)
Stat.booster = Stat.new("booster", optional)
Stat.boostEffect = Stat.new("boostEffect", optional)
Stat.affinities = Stat.new("affinities", optional)
Stat.opposites = Stat.new("opposites", optional)

return Stat
