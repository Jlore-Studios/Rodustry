--!strict
-- Rodustry: original file (GPL-3.0).
-- Weather at work (src/core/type/Weather.luau, type/weather, entities/WeatherState.luau): sixty runs in which weathers
-- start in every way, overlap, blow and affect units, fade, end, are removed and come back from the pool, under
-- Groups.update. Every tick's states, units, groups and draws from Mathf.rand are held to Java's, bit for bit
-- (tools/extract/VectorsUnits.java). So are the rules' weather entries.

local assert = require("../../assert")
local keep = require("../../keep")
local units = require("../../units")
local Groups = require("../../../src/core/gen/Groups")
local HitboxComp = require("../../../src/core/entities/comp/HitboxComp")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local ParticleWeather = require("../../../src/core/type/weather/ParticleWeather")
local PhysicsComp = require("../../../src/core/entities/comp/PhysicsComp")
local Pools = require("../../../src/core/arc/util/pooling/Pools")
local Rand = require("../../../src/core/arc/math/Rand")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local Weather = require("../../../src/core/type/Weather")
local WeatherState = require("../../../src/core/entities/WeatherState")
local Weathers = require("../../../src/core/content/Weathers")

local f32 = Num.f32
local bits, row = units.bits, units.row

-- What a row is: its first value.
local CREATE, APPLY, UNIT, DRAWS, STATE, RAND, WEATHER, ENTRY = 1, 3, 5, 9, 12, 13, 20, 21

local UNITS = 9
local DELTAS = { 1, 1, 0.5, 1.75, 3, 5 }

local ProbeUnit = {
	hitbox = HitboxComp.hitbox,
	updateLastPosition = HitboxComp.updateLastPosition,
	mass = PhysicsComp.mass,
	impulse = PhysicsComp.impulse,
	isFlying = function(self: any): boolean
		return self.elevation >= f32(0.09)
	end,
	checkTarget = function(self: any, air: boolean, ground: boolean): boolean
		return (self.elevation < f32(0.001) and ground) or (self:isFlying() and air)
	end,
	apply = function(self: any, effect: any, duration: number)
		row(APPLY, self.index, effect.id, bits(duration))
	end,
}
ProbeUnit.__index = ProbeUnit

local function created(state: any)
	row(
		CREATE,
		state.weather.id,
		bits(state.intensity),
		bits(state.opacity),
		bits(state.life),
		bits(state.effectTimer),
		bits(state.windVector.x),
		bits(state.windVector.y),
		bits(state:isAdded())
	)
end

local function entry(e: any)
	row(
		ENTRY,
		e.weather.id,
		bits(e.minFrequency),
		bits(e.maxFrequency),
		bits(e.minDuration),
		bits(e.maxDuration),
		bits(e.cooldown),
		bits(e.intensity),
		bits(e.always)
	)
end

local function randomState()
	local _, low0 = Mathf.rand:getState(0)
	local _, low1 = Mathf.rand:getState(1)
	row(RAND, Num.int32(low0), Num.int32(low1))
end

-- Runs a case as VectorsUnits.weather does, and returns what is wrong with it, if anything.
local function run(case: any, all: { any }, probes: { any }, ticks: number): string?
	local rand = Rand.new(case.seed)
	local log = units.startLog(case.log)
	Time.clear()
	Groups.updatePooling()
	Pools.get(WeatherState, WeatherState.new):clear()
	local effects = { StatusEffects.none, StatusEffects.wet, StatusEffects.sporeSlowed, StatusEffects.burning }
	for i = 1, 3 do
		local w = all[i]
		w.duration = rand:random(200, 500)
		w.status = effects[rand:randomInt(#effects - 1) + 1]
		w.statusDuration = rand:random(1, 60)
		w.statusAir = rand:randomInt(1) == 0
		w.statusGround = rand:randomInt(2) ~= 0
		if ParticleWeather.instanceOf(w) then
			w.force = if rand:randomInt(3) == 0 then rand:random(f32(0.002)) else rand:random(20)
		end
	end
	for _, u in probes do
		u.hitSize = rand:random(4, 40)
		u.x = rand:random(480)
		u.y = rand:random(480)
		u.vel:setZero()
		u.elevation = rand:randomInt(1)
	end
	Mathf.rand:setSeed(case.seed + 1)
	for tick = 0, ticks - 1 do
		local delta = DELTAS[rand:randomInt(#DELTAS - 1) + 1]
		Time.setDeltaProvider(function()
			return delta
		end)
		Time.update()
		local w = all[(if rand:randomInt(1) == 0 then rand:randomInt(2) else rand:randomInt(#all - 1)) + 1]
		local action = rand:randomInt(9)
		local intensity = rand:random(f32(-0.2), f32(1.3))
		local duration = if rand:randomInt(1) == 0 then rand:random(1, 60) else rand:random(230, 330)
		local windX = rand:range(1)
		local windY = rand:range(1)
		if action == 0 then
			created(w:create())
		elseif action == 1 then
			created(w:create(intensity))
		elseif action == 2 then
			created(w:create(intensity, duration))
		elseif action == 3 then
			Weather.createWeather(w, intensity, duration, windX, windY)
		elseif action == 4 then
			w:remove()
		end

		Groups.update()

		row(WEATHER, Groups.weather:size(), Groups.all:size(), Groups.sync:size(), Groups.draw:size())
		for i, each in all do
			local found = each:instance()
			row(WEATHER, i - 1, bits(each:isActive()), bits(if found == nil then 0 else found.life))
		end
		for _, state in Groups.weather do
			row(
				STATE,
				(table.find(all, state.weather) :: number) - 1,
				bits(state.intensity),
				bits(state.opacity),
				bits(state.life),
				bits(state.effectTimer),
				bits(state.windVector.x),
				bits(state.windVector.y)
			)
		end
		for _, u in probes do
			row(UNIT, u.index, bits(u.vel.x), bits(u.vel.y))
		end
		randomState()
		if log.bad ~= nil then
			return `tick {tick}, {log.bad}`
		end
	end
	while Groups.weather:size() > 0 do
		Groups.weather:index(0):remove()
	end
	Groups.updatePooling()
	row(WEATHER, Groups.all:size(), Groups.sync:size(), Groups.draw:size())
	row(DRAWS, Mathf.rand:nextInt())
	return units.endLog(case.log)
end

return keep({ Vars, Groups }, {
	["weathers start, act, fade and end as Java's do, and so do the rules' entries for them"] = function()
		local data = units.read("weather")
		local before = { Vars.content, Vars.world, Vars.state, Vars.headless }
		local groups = { Groups.all, Groups.sync, Groups.draw, Groups.weather, Groups.unit }
		Groups.init()
		local ok, err = pcall(function()
			Vars.init()
			Vars.headless = true
			Vars.content:createBaseContent()
			Vars.content:init()
			local all: { any } = {
				Weather.new("rodustry-plain"),
				ParticleWeather.new("rodustry-gust"),
				ParticleWeather.new("rodustry-breeze"),
			}
			for _, name in { "rain", "snow", "sandstorm", "sporestorm", "fog", "suspendParticles" } do
				table.insert(all, Weathers[name])
			end
			local probes: { any } = {}
			for i = 0, UNITS - 1 do
				local u: any =
					setmetatable({ index = i, id = i + 1, vel = Vec2.new(), lastX = 0, lastY = 0 }, ProbeUnit)
				Groups.unit:add(u)
				table.insert(probes, u)
			end
			assert.equal(#data.cases, 60)
			for i, case in data.cases do
				assert.equal(run(case, all, probes, data.ticks), nil, `case {i}`)
			end

			for i, duration in data.durations do
				all[i].duration = units.float(duration)
			end
			units.startLog(data.entries)
			Mathf.rand:setSeed(20261223)
			for _, w in all do
				entry(Weather.WeatherEntry.new(w))
				entry(Weather.WeatherEntry.new(w, f32(0.3), f32(7.7), f32(2.1), 9))
			end
			entry(Weather.WeatherEntry.new())
			assert.equal(units.endLog(data.entries), nil, "the entries")
		end)
		Groups.all, Groups.sync, Groups.draw, Groups.weather, Groups.unit = table.unpack(groups)
		Vars.content, Vars.world, Vars.state, Vars.headless = table.unpack(before, 1, 4)
		Time.clear()
		Time.setDeltaProvider(function()
			return 1
		end)
		if not ok then
			error(err, 0)
		end
	end,
})
