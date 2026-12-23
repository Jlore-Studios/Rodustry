--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Waves.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: generate waits for UnitType.naval; a group's initializer is a table of its fields.

-- The default waves, and random ones for a difficulty.
--
-- Partial (port/status.json): generate tells naval species from the rest by UnitType.naval, which UnitType.init sets
-- from the unit entities. Until it does, generate errors "not yet ported".
--
-- The translation:
--   - new SpawnGroup(type){{ field = value; }} is group(type, { field = value }).
--   - generate(difficulty) and its longer overloads are one method. Java's generate(difficulty) raises the difficulty
--     to a power and draws from an unseeded Rand. Here that Rand's seed is drawn from Mathf.rand, so that the same
--     seeds give the same waves.
--   - The content holders are required on first use: they require Vars, which holds the game's Waves.
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Rand = require("../arc/math/Rand")
local Seq = require("../arc/struct/Seq")
local SpawnGroup = require("./SpawnGroup")
local Structs = require("../arc/util/Structs")

local f32, idiv, toInt = Num.f32, Num.idiv, Num.toInt
local never = SpawnGroup.never

local Waves = {}
Waves.__index = Waves

export type Waves = typeof(setmetatable({} :: { spawns: Seq.Seq? }, Waves))

Waves.waveVersion = 7

local function group(type: any, fields: { [string]: any }): SpawnGroup.SpawnGroup
	local made = SpawnGroup.new(type)
	for name, value in fields do
		(made :: any)[name] = value
	end
	return made
end

function Waves.new(): Waves
	return setmetatable({ spawns = nil :: Seq.Seq? }, Waves)
end

local function defaultSpawns(UnitTypes: any): Seq.Seq
	local Items = (require :: any)("../content/Items")
	local ItemStack = (require :: any)("../type/ItemStack")
	local StatusEffects = (require :: any)("../content/StatusEffects")

	return Seq.with(
		group(UnitTypes.dagger, {
			["end"] = 10,
			unitScaling = 2,
			max = 30,
		}),
		group(UnitTypes.crawler, {
			begin = 4,
			["end"] = 13,
			unitAmount = 2,
			unitScaling = 1.5,
		}),
		group(UnitTypes.flare, {
			begin = 12,
			["end"] = 16,
			unitScaling = 1,
		}),
		group(UnitTypes.dagger, {
			begin = 11,
			unitScaling = f32(1.7),
			spacing = 2,
			max = 4,
			shieldScaling = 25,
		}),
		group(UnitTypes.pulsar, {
			begin = 13,
			spacing = 3,
			unitScaling = 0.5,
			max = 25,
		}),
		group(UnitTypes.mace, {
			begin = 7,
			spacing = 3,
			unitScaling = 2,
			["end"] = 30,
		}),
		group(UnitTypes.dagger, {
			begin = 12,
			unitScaling = 1,
			unitAmount = 4,
			spacing = 2,
			shieldScaling = 20,
			max = 14,
		}),
		group(UnitTypes.mace, {
			begin = 28,
			spacing = 3,
			unitScaling = 1,
			["end"] = 40,
			shieldScaling = 20,
		}),
		group(UnitTypes.spiroct, {
			begin = 45,
			spacing = 3,
			unitScaling = 1,
			max = 10,
			shieldScaling = 30,
			shields = 100,
			effect = StatusEffects.overdrive,
		}),
		group(UnitTypes.pulsar, {
			begin = 120,
			spacing = 2,
			unitScaling = 3,
			unitAmount = 5,
			effect = StatusEffects.overdrive,
		}),
		group(UnitTypes.flare, {
			begin = 16,
			unitScaling = 1,
			spacing = 2,
			shieldScaling = 20,
			max = 20,
		}),
		group(UnitTypes.quasar, {
			begin = 82,
			spacing = 3,
			unitAmount = 4,
			unitScaling = 3,
			shieldScaling = 30,
			effect = StatusEffects.overdrive,
		}),
		group(UnitTypes.pulsar, {
			begin = 41,
			spacing = 5,
			unitAmount = 1,
			unitScaling = 3,
			shields = 640,
			max = 25,
		}),
		group(UnitTypes.fortress, {
			begin = 40,
			spacing = 5,
			unitAmount = 2,
			unitScaling = 2,
			max = 20,
			shieldScaling = 30,
		}),
		group(UnitTypes.nova, {
			begin = 35,
			spacing = 3,
			unitAmount = 4,
			effect = StatusEffects.overdrive,
			items = ItemStack.new(Items.blastCompound, 60),
			["end"] = 60,
		}),
		group(UnitTypes.dagger, {
			begin = 42,
			spacing = 3,
			unitAmount = 4,
			effect = StatusEffects.overdrive,
			items = ItemStack.new(Items.pyratite, 100),
			["end"] = 130,
			max = 30,
		}),
		group(UnitTypes.horizon, {
			begin = 40,
			unitAmount = 2,
			spacing = 2,
			unitScaling = 2,
			shieldScaling = 20,
		}),
		group(UnitTypes.flare, {
			begin = 50,
			unitAmount = 4,
			unitScaling = 3,
			spacing = 5,
			shields = 100,
			shieldScaling = 10,
			effect = StatusEffects.overdrive,
			max = 20,
		}),
		group(UnitTypes.zenith, {
			begin = 50,
			unitAmount = 2,
			unitScaling = 3,
			spacing = 5,
			max = 16,
			shieldScaling = 30,
		}),
		group(UnitTypes.nova, {
			begin = 53,
			unitAmount = 2,
			unitScaling = 3,
			spacing = 4,
			shieldScaling = 30,
		}),
		group(UnitTypes.atrax, {
			begin = 31,
			unitAmount = 4,
			unitScaling = 1,
			spacing = 3,
			shieldScaling = 10,
		}),
		group(UnitTypes.scepter, {
			begin = 41,
			unitAmount = 1,
			unitScaling = 1,
			spacing = 30,
			shieldScaling = 30,
		}),
		group(UnitTypes.reign, {
			begin = 81,
			unitAmount = 1,
			unitScaling = 1,
			spacing = 40,
			shieldScaling = 30,
		}),
		group(UnitTypes.antumbra, {
			begin = 120,
			unitAmount = 1,
			unitScaling = 1,
			spacing = 40,
			shieldScaling = 30,
		}),
		group(UnitTypes.vela, {
			begin = 100,
			unitAmount = 1,
			unitScaling = 1,
			spacing = 30,
			shieldScaling = 30,
		}),
		group(UnitTypes.corvus, {
			begin = 145,
			unitAmount = 1,
			unitScaling = 1,
			spacing = 35,
			shieldScaling = 30,
			shields = 100,
		}),
		group(UnitTypes.horizon, {
			begin = 90,
			unitAmount = 2,
			unitScaling = 3,
			spacing = 4,
			shields = 40,
			shieldScaling = 30,
		}),
		group(UnitTypes.toxopid, {
			begin = 210,
			unitAmount = 1,
			unitScaling = 1,
			spacing = 35,
			shields = 1000,
			shieldScaling = 35,
		})
	)
end

function Waves.get(self: Waves): Seq.Seq
	local UnitTypes = (require :: any)("../content/UnitTypes")
	if self.spawns == nil and UnitTypes.dagger ~= nil then
		self.spawns = defaultSpawns(UnitTypes)
	end
	return self.spawns or Seq.new()
end

-- generate(difficulty), generate(difficulty, rand, attack), and with airOnly and naval.
function Waves.generate(
	difficulty: number,
	rand: Rand.Rand?,
	attack: boolean?,
	airOnly: boolean?,
	naval: boolean?
): Seq.Seq
	if rand == nil then
		-- apply power curve to make starting sectors easier
		local seeded = Rand.new()
		seeded:setSeedLong(Mathf.rand:nextLong())
		return Waves.generate(Mathf.pow(difficulty, f32(1.12)), seeded, false)
	end

	local UnitTypes = (require :: any)("../content/UnitTypes")
	local StatusEffects = (require :: any)("../content/StatusEffects")
	local u = UnitTypes
	if not u.risso.naval then
		error("Waves: not yet ported (UnitType.naval, which UnitType.init sets with the unit entities)", 2)
	end

	local species: { { any } } = {
		{ u.dagger, u.mace, u.fortress, u.scepter, u.reign },
		{ u.nova, u.pulsar, u.quasar, u.vela, u.corvus },
		{ u.crawler, u.atrax, u.spiroct, u.arkyid, u.toxopid },
		{ u.risso, u.minke, u.bryde, u.sei, u.omura },
		{ u.retusa, u.oxynoe, u.cyerce, u.aegires, u.navanax },
		{
			u.flare,
			u.horizon,
			u.zenith,
			if rand:chance(0.5) then u.quad else u.antumbra,
			if rand:chance(0.1) then u.quad else u.eclipse,
		},
	}

	if airOnly then
		species = Structs.filter(nil, species, function(v: any): boolean
			return v[1].flying
		end)
	end

	if naval then
		species = Structs.filter(nil, species, function(v: any): boolean
			return v[1].flying or v[1].naval
		end)
	else
		species = Structs.filter(nil, species, function(v: any): boolean
			return not v[1].naval
		end)
	end

	local fspec = species

	-- required progression:
	-- - extra periodic patterns

	local out = Seq.new()

	-- max reasonable wave, after which everything gets boring
	local cap = 150

	local shieldStart, shieldsPerWave = 30, f32(20 + f32(difficulty * 30))
	local scaling = { 1, 2, 3, 4, 5 }

	local function createProgression(start: number)
		-- main sequence
		local curSpecies = Structs.random(rand, fspec)
		local curTier = 0

		local i = start
		while i < cap do
			local f = i
			local next = rand:randomInt(8, 16) + toInt(Mathf.lerp(5, 0, difficulty)) + curTier * 4

			local shieldAmount = Num.max(f32((i - shieldStart) * shieldsPerWave), 0)
			local space = if start == 0 then 1 else rand:randomInt(1, 2)
			local ctier = curTier

			-- main progression
			out:add(group(curSpecies[math.min(curTier, #curSpecies - 1) + 1], {
				unitAmount = if f == start then 1 else idiv(6, scaling[ctier + 1]),
				begin = f,
				["end"] = if f + next >= cap then never else f + next,
				max = 13,
				unitScaling = f32(
					(if difficulty < f32(0.4) then rand:random(2.5, 5) else rand:random(1, 4)) * scaling[ctier + 1]
				),
				shields = shieldAmount,
				shieldScaling = shieldsPerWave,
				spacing = space,
			}))

			-- extra progression that tails out, blends in
			out:add(group(curSpecies[math.min(curTier, #curSpecies - 1) + 1], {
				unitAmount = idiv(3, scaling[ctier + 1]),
				begin = f + next - 1,
				["end"] = f + next + rand:randomInt(6, 10),
				max = 6,
				unitScaling = rand:random(2, 4),
				spacing = rand:randomInt(2, 4),
				shields = f32(shieldAmount / 2),
				shieldScaling = shieldsPerWave,
			}))

			i += next + 1
			if curTier < 3 or (rand:chance(0.05) and difficulty > 0.8) then
				curTier += 1
			end

			-- do not spawn bosses
			curTier = math.min(curTier, 3)

			-- small chance to switch species
			if rand:chance(0.3) then
				curSpecies = Structs.random(rand, fspec)
			end
		end
	end

	createProgression(0)

	local step = 5 + rand:randomInt(5)

	while step <= cap do
		createProgression(step)
		step += toInt(f32(rand:randomInt(15, 30) * Mathf.lerp(1, 0.5, difficulty)))
	end

	local bossWave = toInt(f32(rand:randomInt(50, 70) * Mathf.lerp(1, 0.5, difficulty)))
	local bossSpacing = toInt(f32(rand:randomInt(25, 40) * Mathf.lerp(1, 0.5, difficulty)))

	local bossTier = if difficulty < 0.6 then 3 else 4

	-- main boss progression
	out:add(group(Structs.random(rand, species)[bossTier + 1], {
		unitAmount = 1,
		begin = bossWave,
		spacing = bossSpacing,
		["end"] = never,
		max = 16,
		unitScaling = bossSpacing,
		shieldScaling = shieldsPerWave,
		effect = StatusEffects.boss,
	}))

	-- alt boss progression
	out:add(group(Structs.random(rand, species)[bossTier + 1], {
		unitAmount = 1,
		begin = bossWave + rand:randomInt(3, 5) * bossSpacing,
		spacing = bossSpacing,
		["end"] = never,
		max = 16,
		unitScaling = bossSpacing,
		shieldScaling = shieldsPerWave,
		effect = StatusEffects.boss,
	}))

	local finalBossStart = 120 + rand:randomInt(30)

	-- final boss waves
	out:add(group(Structs.random(rand, species)[bossTier + 1], {
		unitAmount = 1,
		begin = finalBossStart,
		spacing = idiv(bossSpacing, 2),
		["end"] = never,
		unitScaling = bossSpacing,
		shields = 500,
		shieldScaling = f32(shieldsPerWave * 4),
		effect = StatusEffects.boss,
	}))

	-- final boss waves (alt)
	out:add(group(Structs.random(rand, species)[bossTier + 1], {
		unitAmount = 1,
		begin = finalBossStart + 15,
		spacing = idiv(bossSpacing, 2),
		["end"] = never,
		unitScaling = bossSpacing,
		shields = 500,
		shieldScaling = f32(shieldsPerWave * 4),
		effect = StatusEffects.boss,
	}))

	-- add megas to heal the base.
	if attack and difficulty >= 0.5 then
		local amount = rand:randomInt(1, 3 + toInt(f32(difficulty * 2)))

		for _ = 1, amount do
			local wave = rand:randomInt(3, 20)
			out:add(group(UnitTypes.mega, {
				unitAmount = 1,
				begin = wave,
				["end"] = wave,
				max = 16,
			}))
		end
	end

	-- shift back waves on higher difficulty for a harder start
	local shift = math.max(toInt(f32(f32(difficulty * 14) - 5)), 0)

	for _, spawn in out do
		spawn.begin -= shift
		spawn["end"] -= shift
	end

	return out
end

return Waves
