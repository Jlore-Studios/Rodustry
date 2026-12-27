--!strict
-- Rodustry: original file (GPL-3.0).
-- Which types of units a player will see soon, so that their sheets (Strides, Bodies) can be painted while nothing goes on yet: a crowd that
-- comes into view without them is 20 sprites a unit, in the very frames that take longest.
--
--   Coming.of(state, content)   { { kind, team, count } }, what comes first being first, each type of a team once: what the teams have
--                               now, what their factories are set to, what the next waves bring, and what the factories could make
--
-- count is how many there may be at once, as far as that can be said.
--
--   Coming.new(strides, bodies):next(state, content)   in any frame of a game: asks for the sheets of the next type,
--                               one after another, so that few pages of sprites are read at once
local Bodies = require("./Bodies")
local Pictures = require("./Pictures") :: any
local Strides = require("./Strides")
local Time = require("../core/arc/util/Time") :: any

local Coming = {}
Coming.__index = Coming

-- How many waves it looks ahead.
Coming.WAVES = 25
-- As many as come out of a factory may gather until they are seen.
local MADE = 8

-- How many ticks go by from one type to the next, and until it is looked anew what comes.
local EACH, AGAIN = 30, 600

export type Unit = { kind: any, team: any, count: number }
export type Coming = typeof(setmetatable(
	{} :: {
		strides: Strides.Strides,
		bodies: Bodies.Bodies,
		units: { Unit },
		at: number,
		due: number,
	},
	Coming
))

function Coming.new(strides: Strides.Strides, bodies: Bodies.Bodies): Coming
	return setmetatable({ strides = strides, bodies = bodies, units = {} :: { Unit }, at = 0, due = 0 }, Coming)
end

function Coming.of(state: any, content: any): { Unit }
	local list: { Unit } = {}
	local known: { [any]: { [any]: Unit } } = {}
	local function add(kind: any, team: any, count: number)
		if kind == nil or count <= 0 then
			return
		end
		local ofTeams = known[kind] or {}
		known[kind] = ofTeams
		local unit = ofTeams[team]
		if unit == nil then
			unit = { kind = kind, team = team, count = count }
			ofTeams[team] = unit
			table.insert(list, unit)
		else
			unit.count = math.max(unit.count, count)
		end
	end

	local active = state.teams:getActive()
	for _, data in active do
		for _, kind in content:units() do
			add(kind, data.team, data:countType(kind))
		end
	end
	local could: { Unit } = {}
	for _, block in content:blocks() do
		local plans, upgrades = block.plans, block.upgrades
		if plans == nil and upgrades == nil then
			continue
		end
		for _, data in active do
			local builds = data:getBuildings(block)
			for _, build in builds do
				local at = build.currentPlan
				if plans ~= nil and at ~= nil and at >= 0 and at < plans.size then
					add(plans:get(at).unit, data.team, MADE)
				end
			end
			if builds.size == 0 then
				continue
			end
			for _, plan in plans or {} do
				table.insert(could, { kind = plan.unit, team = data.team, count = MADE })
			end
			for _, upgrade in upgrades or {} do
				table.insert(could, { kind = upgrade[2], team = data.team, count = MADE })
			end
		end
	end
	local rules = state.rules
	if rules.waves then
		for wave = state.wave, state.wave + Coming.WAVES - 1 do
			for _, group in rules.spawns do
				if group.type ~= nil then
					-- As WaveSpawner.spawnEnemies asks.
					add(group.type, group.team or rules.waveTeam, group:getSpawned(wave - 1))
				end
			end
		end
	end
	for _, unit in could do
		add(unit.kind, unit.team, unit.count)
	end
	return list
end

-- Has the sheets of a type made that it can have. Whether one was asked for.
local function prepare(self: Coming, unit: Unit, nth: number): boolean
	local kind = unit.kind
	local components = kind.sample.components
	local insect = components.LegsComp ~= nil
	local asked = false
	if components.MechComp ~= nil or (insect and unit.count >= Strides.MANY) then
		asked = self.strides:prepare(kind, insect, nth)
	end
	if unit.count >= Bodies.MANY then
		local cells = Pictures.cellsOf(kind)
		if cells ~= nil then
			asked = self.bodies:prepare(kind, unit.team, cells, nth) or asked
		end
	end
	return asked
end

function Coming.next(self: Coming, state: any, content: any)
	local now = Time.globalTime
	if now < self.due then
		return
	elseif self.at >= #self.units then
		self.units, self.at = Coming.of(state, content), 0
	end
	while self.at < #self.units do
		self.at += 1
		if prepare(self, self.units[self.at], self.at) then
			self.due = now + EACH
			return
		end
	end
	self.due = now + AGAIN
end

return Coming
