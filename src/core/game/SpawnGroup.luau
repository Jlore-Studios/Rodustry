--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/SpawnGroup.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the two createUnits and the constructors are one each.

-- A spawn group defines spawn information for a specific type of unit, with optional extra information like weapon
-- equipped, ammo used, and status effects. Each spawn group can have multiple sub-groups spawned in different areas of
-- the map.
--
-- The translation:
--   - The field end is a Luau keyword: self["end"].
--   - SpawnGroup(type) and SpawnGroup(), "serialization use only", are new(type?): with none, the type is the dagger.
--   - createUnit(team, wave) and createUnit(team, x, y, rotation, wave, cons) differ in arity: the short one is
--     createUnitAt's defaults, createUnit(team, wave).
--   - UnitTypes is required on first use: it requires Vars, which holds the game's Waves and through it this module.
local Class = require("../java/Class")
local EntityProcess = require("../entities/EntityProcess")
local ItemStack = require("../type/ItemStack")
local Json = require("../arc/util/serialization/Json")
local LegacyIO = require("../io/versions/LegacyIO")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Seq = require("../arc/struct/Seq")
local Structs = require("../arc/util/Structs")
local Team = require("./Team")

-- String[].class
local STRING_ARRAY = Class.forName("[Ljava.lang.String;")

local f32, idiv, imod, int32 = Num.f32, Num.idiv, Num.imod, Num.int32

local SpawnGroup = {}
SpawnGroup.__index = SpawnGroup
SpawnGroup[Json.JsonSerializable :: any] = true

SpawnGroup.never = 2147483647
local never = SpawnGroup.never
-- never as a float, which unitScaling holds.
local neverFloat = f32(never)

export type SpawnGroup = typeof(setmetatable(
	{} :: {
		-- The unit type spawned
		type: any,
		-- When this spawn should end
		["end"]: number,
		-- When this spawn should start
		begin: number,
		-- The spacing, in waves, of spawns. For example, 2 = spawns every other wave
		spacing: number,
		-- Maximum amount of units that spawn
		max: number,
		-- How many waves need to pass before the amount of units spawned increases by 1
		unitScaling: number,
		-- Shield points that this unit has.
		shields: number,
		-- How much shields get increased by per wave.
		shieldScaling: number,
		-- Amount of enemies spawned initially, with no scaling
		unitAmount: number,
		-- If not -1, the unit will only spawn in spawnpoints with these packed coordinates.
		spawn: number,
		-- Seq of payloads that this unit will spawn with.
		payloads: Seq.Seq?,
		-- Status effect applied to the spawned unit. Null to disable.
		effect: any,
		-- Items this unit spawns with. Null to disable.
		items: any,
		-- Team that units spawned use. Null for default wave team.
		team: Team.Team?,
	},
	SpawnGroup
))

local function dagger(): any
	return (require :: any)("../content/UnitTypes").dagger
end

function SpawnGroup.new(type: any?): SpawnGroup
	return setmetatable({
		type = if type == nil then dagger() else type,
		["end"] = never,
		begin = 0,
		spacing = 1,
		max = 40,
		unitScaling = neverFloat,
		shields = 0,
		shieldScaling = 0,
		unitAmount = 1,
		spawn = -1,
		payloads = nil :: Seq.Seq?,
		effect = nil :: any,
		items = nil :: any,
		team = nil :: Team.Team?,
	}, SpawnGroup)
end

function SpawnGroup.canSpawn(self: SpawnGroup, position: number): boolean
	return self.spawn == -1 or self.spawn == position
end

-- The amount of units spawned on a specific wave.
function SpawnGroup.getSpawned(self: SpawnGroup, wave: number): number
	if self.spacing == 0 then
		self.spacing = 1
	end
	if wave < self.begin or wave > self["end"] or imod(int32(wave - self.begin), self.spacing) ~= 0 then
		return 0
	end
	return math.min(
		int32(self.unitAmount + Num.toInt(f32(f32(idiv(int32(wave - self.begin), self.spacing)) / self.unitScaling))),
		self.max
	)
end

-- The amount of shields each unit has at a specific wave.
function SpawnGroup.getShield(self: SpawnGroup, wave: number): number
	return Num.max(f32(self.shields + f32(self.shieldScaling * f32(int32(wave - self.begin)))), 0)
end

-- Creates a unit, and assigns correct values based on this group's data.
function SpawnGroup.createUnitAt(
	self: SpawnGroup,
	team: any,
	x: number,
	y: number,
	rotation: number,
	wave: number,
	cons: (any) -> ()
): any
	local unit = self.type:spawn(team, x, y, rotation, cons)

	if self.effect ~= nil then
		unit:apply(self.effect, 999999)
	end

	if self.items ~= nil then
		unit:addItem(self.items.item, self.items.amount)
	end

	unit.shield = self:getShield(wave)

	-- load up spawn payloads
	if self.payloads ~= nil and EntityProcess.is(unit, "PayloadComp") then
		for i = 0, self.payloads.size - 1 do
			local type = self.payloads:get(i)
			if type ~= nil then
				unit:pickup(type:create(unit.team))
			end
		end
	end

	return unit
end

function SpawnGroup.createUnit(self: SpawnGroup, team: any, wave: number): any
	return self:createUnitAt(team, 0, 0, 0, wave, function(_u: any) end)
end

function SpawnGroup.write(self: SpawnGroup, json: any)
	if self.type == nil then
		self.type = dagger()
	end
	json:writeValueNamed("type", self.type.name)
	if self.begin ~= 0 then
		json:writeValueNamed("begin", self.begin)
	end
	if self["end"] ~= never then
		json:writeValueNamed("end", self["end"])
	end
	if self.spacing ~= 1 then
		json:writeValueNamed("spacing", self.spacing)
	end
	if self.max ~= 40 then
		json:writeValueNamed("max", self.max)
	end
	if self.unitScaling ~= neverFloat then
		json:writeValueNamed("scaling", self.unitScaling, "float")
	end
	if self.shields ~= 0 then
		json:writeValueNamed("shields", self.shields, "float")
	end
	if self.shieldScaling ~= 0 then
		json:writeValueNamed("shieldScaling", self.shieldScaling, "float")
	end
	if self.unitAmount ~= 1 then
		json:writeValueNamed("amount", self.unitAmount)
	end
	if self.effect ~= nil then
		json:writeValueNamed("effect", self.effect.name)
	end
	if self.spawn ~= -1 then
		json:writeValueNamed("spawn", self.spawn)
	end
	if self.payloads ~= nil and self.payloads:any() then
		json:writeValueNamed(
			"payloads",
			self.payloads
				:map(function(u: any): string
					return u.name
				end)
				:toArray(),
			STRING_ARRAY
		)
	end
	if self.items ~= nil and self.items.amount > 0 then
		json:writeValueNamed("items", self.items)
	end
	if self.team ~= nil then
		json:writeValueNamed("team", (self.team :: any).id)
	end
end

function SpawnGroup.read(self: SpawnGroup, json: any, data: any)
	local content = (require :: any)("../Vars").content
	local StatusEffects = (require :: any)("../content/StatusEffects")
	local UnitTypes = (require :: any)("../content/UnitTypes")
	local tname = data:getString("type", "dagger")

	self.type = content:unit(LegacyIO.unitMap:get(tname, tname))
	if self.type == nil or self.type.internal then
		self.type = UnitTypes.dagger
	end
	self.begin = data:getInt("begin", 0)
	self["end"] = data:getInt("end", never)
	self.spacing = data:getInt("spacing", 1)
	self.max = data:getInt("max", 40)
	self.unitScaling = data:getFloat("scaling", neverFloat)
	self.shields = data:getFloat("shields", 0)
	self.shieldScaling = data:getFloat("shieldScaling", 0)
	self.unitAmount = data:getInt("amount", 1)
	self.spawn = data:getInt("spawn", -1)
	if data:has("payloads") then
		self.payloads = Seq.with(table.unpack(json:readValue(STRING_ARRAY, data:get("payloads"))))
			:map(function(name: string): any
				return content:unit(name)
			end)
			:removeAll(function(t: any): boolean
				return t == nil
			end)
	end
	if data:has("items") then
		self.items = json:readValue(ItemStack, data:get("items"))
	end
	if data:has("team") then
		self.team = Team.get(data:getInt("team"))
	end

	-- old boss effect ID
	if data:has("effect") and data:get("effect"):isNumber() and data:getInt("effect", -1) == 8 then
		self.effect = StatusEffects.boss
	else
		self.effect = content:statusEffect(
			if data:has("effect") and data:get("effect"):isString() then data:getString("effect", "none") else "none"
		)
	end
end

function SpawnGroup.toString(self: SpawnGroup): string
	return "SpawnGroup{"
		.. "type="
		.. Obj.toString(self.type)
		.. ", end="
		.. self["end"]
		.. ", begin="
		.. self.begin
		.. ", spacing="
		.. self.spacing
		.. ", max="
		.. self.max
		.. ", unitScaling="
		.. Num.floatToString(self.unitScaling)
		.. ", unitAmount="
		.. self.unitAmount
		.. ", effect="
		.. Obj.toString(self.effect)
		.. ", items="
		.. Obj.toString(self.items)
		.. "}"
end

SpawnGroup.__tostring = SpawnGroup.toString

-- A shallow copy, as Object.clone makes: the payloads and the items are the original's.
function SpawnGroup.copy(self: SpawnGroup): SpawnGroup
	return setmetatable(table.clone(self) :: any, SpawnGroup)
end

-- Java's Float.compare(a, b) == 0: NaN equals itself, and -0 isn't 0.
local function sameFloat(a: number, b: number): boolean
	return (a == b and (a ~= 0 or 1 / a == 1 / b)) or (a ~= a and b ~= b)
end

-- Leaves out spawn, payloads and team, as Java's does.
function SpawnGroup.equals(self: SpawnGroup, o: any): boolean
	if rawequal(self, o) then
		return true
	end
	if type(o) ~= "table" or getmetatable(o) ~= SpawnGroup then
		return false
	end
	local group = o :: SpawnGroup
	return self["end"] == group["end"]
		and self.begin == group.begin
		and self.spacing == group.spacing
		and self.max == group.max
		and sameFloat(group.unitScaling, self.unitScaling)
		and sameFloat(group.shields, self.shields)
		and sameFloat(group.shieldScaling, self.shieldScaling)
		and self.unitAmount == group.unitAmount
		and self.type == group.type
		and self.effect == group.effect
		and Structs.eq(self.items, group.items)
end

-- Arrays.hashCode of the fields equals compares. The type's, the effect's and the items' hashes are identities.
function SpawnGroup.hashCode(self: SpawnGroup): number
	local result = 1
	local function add(hash: number)
		result = int32(result * 31 + hash)
	end
	local function addObject(x: any)
		add(if x == nil then 0 else Obj.hashCode(x))
	end
	addObject(self.type)
	add(self["end"])
	add(self.begin)
	add(self.spacing)
	add(self.max)
	add(Num.floatToIntBits(self.unitScaling))
	add(Num.floatToIntBits(self.shields))
	add(Num.floatToIntBits(self.shieldScaling))
	add(self.unitAmount)
	addObject(self.effect)
	addObject(self.items)
	return result
end

return SpawnGroup
