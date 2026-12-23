--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/UnitSpawnAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the build shader's drawing and stats.

-- Periodically spawns a unit of another type beside this one.
--
-- The translation: UnitSpawnAbility(unit, spawnTime, spawnX, spawnY) and UnitSpawnAbility() are
-- new(unit?, spawnTime?, spawnX?, spawnY?). localized() reads the bundle, as Ability's does, so it errors
-- with it and isn't restated.
--
-- Units is another lane's, and errors until it lands (entities/units/Needs).
--
-- Partial (port/status.json), each missing path erroring "not yet ported": draw (Drawf.construct)
-- and addStats (Ability's, which errors the same way).
local Ability = require("./Ability")
local Angles = require("../../arc/math/Angles")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType")
local Fx = require("../../content/Fx")
local Needs = require("../units/Needs")
local Num = require("../../java/Num")
local Rules = require("../../game/Rules")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars")

local f32 = Num.f32

local UnitSpawnAbility = setmetatable({}, Ability)
UnitSpawnAbility.__index = UnitSpawnAbility

export type UnitSpawnAbility = any

function UnitSpawnAbility.construct(
	self: UnitSpawnAbility,
	unit: any?,
	spawnTime: number?,
	spawnX: number?,
	spawnY: number?
)
	Ability.construct(self)
	self.unit = nil
	self.spawnTime = 60
	self.spawnX = 0
	self.spawnY = 0
	self.spawnEffect = Fx.spawn
	self.parentizeEffects = false

	self.timer = 0

	-- The constructor's body.
	if unit ~= nil then
		self.unit = unit
		self.spawnTime = f32(spawnTime :: number)
		self.spawnX = f32(spawnX :: number)
		self.spawnY = f32(spawnY :: number)
	end
end

function UnitSpawnAbility.new(unit: any?, spawnTime: number?, spawnX: number?, spawnY: number?): UnitSpawnAbility
	local self = setmetatable({}, UnitSpawnAbility)
	UnitSpawnAbility.construct(self, unit, spawnTime, spawnX, spawnY)
	return self
end

function UnitSpawnAbility.update(self: UnitSpawnAbility, unit: any)
	self.timer = f32(self.timer + f32(Time.delta * Rules.unitBuildSpeed(Vars.state.rules, unit.team)))

	if self.timer >= self.spawnTime and Needs.Units.canCreate(unit.team, self.unit) then
		local x = f32(unit.x + Angles.trnsx(unit.rotation, self.spawnY, -self.spawnX))
		local y = f32(unit.y + Angles.trnsy(unit.rotation, self.spawnY, -self.spawnX))
		self.spawnEffect:at(x, y, 0, if self.parentizeEffects then unit else nil)
		local u = self.unit:create(unit.team)
		u:set(x, y)
		u.rotation = unit.rotation
		Events.fire(EventType.UnitCreateEvent.new(u, nil, unit))
		if not Vars.net:client() then
			u:add()
			Needs.Units.notifyUnitSpawn(u)
		end

		self.timer = 0
	end
end

function UnitSpawnAbility.draw(self: UnitSpawnAbility, unit: any)
	if Needs.Units.canCreate(unit.team, self.unit) then
		Draw.draw(Draw.z(), function()
			local x = f32(unit.x + Angles.trnsx(unit.rotation, self.spawnY, -self.spawnX))
			local y = f32(unit.y + Angles.trnsy(unit.rotation, self.spawnY, -self.spawnX))
			local rotation, progress = f32(unit.rotation - 90), f32(self.timer / self.spawnTime)
			local construct: any = Drawf.construct
			construct(x, y, self.unit.fullIcon, rotation, progress, 1, self.timer)
		end)
	end
end

function UnitSpawnAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitSpawnAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitSpawnAbility
