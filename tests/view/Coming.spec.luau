--!strict
-- Rodustry: original file (GPL-3.0).
-- The sheets that are painted before anyone has seen their type (src/view/Coming): which types those are, that a crowd which then comes has
-- its cells from its first pictures on, that they stay for the next world, and that they make room for what is seen.
local Bodies: any = require("../../src/view/Bodies")
local Coming: any = require("../../src/view/Coming")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local Seq: any = require("../../src/core/arc/struct/Seq")
local SpawnGroup: any = require("../../src/core/game/SpawnGroup")
local Team: any = require("../../src/core/game/Team")
local Threads: any = require("../../src/core/arc/util/Threads")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local keep = require("../keep")
local sheetworld = require("./sheetworld")

type Rig = sheetworld.Rig

local X, Y = sheetworld.X, sheetworld.Y
local world, drawAll = sheetworld.world, sheetworld.drawAll

local function group(name: string, begin: number, amount: number, team: any?): any
	local made = SpawnGroup.new(Vars.content:unit(name))
	made.begin, made.unitAmount, made.unitScaling, made.max, made.team = begin, amount, math.huge, 100, team
	return made
end

-- What a world with these groups has to come, in words.
local function said(): { string }
	local out = {}
	for _, unit in Coming.of(Vars.state, Vars.content) do
		table.insert(out, `{unit.kind.name} {unit.team.name} {unit.count}`)
	end
	return out
end

local function waves(...: any)
	local state = Vars.state
	state.rules.waves, state.wave, state.rules.waveTeam = true, 1, Team.crux
	state.rules.spawns = Seq.with(...)
end

-- Runs it until it has asked for all that comes, a frame at a time.
local function settle(coming: any)
	for _ = 1, 60 do
		Time.globalTime += 60
		coming:next(Vars.state, Vars.content)
	end
end

local function crowd(kind: any, team: any): { any }
	local units = {}
	for i = 1, Bodies.MANY do
		local unit = kind:spawn(team, X + (i - 1) * 40 - 140, Y)
		unit.rotation, unit.baseRotation, unit.hitTime, unit.healTime = 90, 90, 0, 0
		units[i] = unit
	end
	return units
end

local function cells(rig: Rig): number
	local list, count = rig.list, 0
	for i = 0, list.count - 1 do
		local source = list:source(i)
		if source ~= nil and source.name == "\0body" then
			count += 1
		end
	end
	return count
end

local function run(check: (rig: Rig, coming: any) -> ())
	local state, time = Vars.state, Time.globalTime
	world(function(rig)
		rig.list.pictures.bodies = rig.bodies
		check(rig, Coming.new(rig.strides, rig.bodies))
	end)
	Time.globalTime = time
	state.wave = 1
end

return keep({ Core, Vars, Draw }, {
	["what the teams have comes first, then the next waves, the soonest before the others"] = function()
		run(function()
			waves(group("fortress", 9, 6), group("mace", 2, 5), group("dagger", 0, 7), group("scepter", 90, 4))
			local before = #said()
			assert.equal(said(), { "dagger crux 7", "mace crux 5", "fortress crux 6" })
			assert.equal(before, 3, "a wave that is far off isn't looked at")
			local unit = Vars.content:unit("nova"):spawn(Team.sharded, X, Y)
			Vars.state.teams:updateTeamStats()
			assert.equal(said()[1], "nova sharded 1")
			unit:remove()
			waves(group("mace", 0, 4, Team.malis), group("mace", 1, 6))
			Vars.state.teams:updateTeamStats()
			assert.equal(said(), { "mace malis 4", "mace crux 6" }, "each for its team")
			Vars.state.rules.waves = false
			assert.equal(said(), {})
		end)
	end,

	["a crowd that comes is cells from its second picture on, and nothing more is painted"] = function()
		run(function(rig, coming)
			local kind = Vars.content:unit("mace")
			waves(group("mace", 3, 20))
			settle(coming)
			assert.equal(rig.image.count, 2, "its body and its legs")
			local units = crowd(kind, Team.crux)
			drawAll(rig, units)
			drawAll(rig, units)
			assert.equal(cells(rig), #units)
			for _ = 1, 40 do
				drawAll(rig, units)
			end
			settle(coming)
			assert.equal(rig.image.count, 2)
			-- Another world, with the same types: they are there.
			for _, unit in units do
				unit:remove()
			end
			Vars.world:resize(Vars.world:width() + 1, Vars.world:height())
			Vars.world.tiles:fill()
			settle(coming)
			units = crowd(kind, Team.crux)
			drawAll(rig, units)
			drawAll(rig, units)
			assert.equal(cells(rig), #units)
			assert.equal(rig.image.count, 2)
		end)
	end,

	["few of a type get no body, and a type that can't have a sheet none at all"] = function()
		run(function(rig, coming)
			waves(group("mace", 3, 1), group("flare", 1, 30), group("scepter", 1, 30))
			settle(coming)
			assert.equal(rig.image.count, 1, "a mace's legs")
		end)
	end,

	["what nobody sees goes for what is seen, but not what is still to come"] = function()
		run(function(rig, coming)
			local sheets = rig.bodies.sheets
			waves(group("mace", 3, 20))
			settle(coming)
			local mace = rig.bodies.kinds[Vars.content:unit("mace")][Team.crux]
			assert.truthy(mace.sheet ~= nil)
			-- As if others had the rest.
			sheets.pixels = 7990000
			local units = crowd(Vars.content:unit("dagger"), Team.crux)
			for _ = 1, 40 do
				drawAll(rig, units)
			end
			local dagger = rig.bodies.kinds[Vars.content:unit("dagger")][Team.crux]
			assert.truthy(dagger.sheet == nil, "there is no room")
			assert.truthy(mace.sheet ~= nil, "what was wanted just now stays")
			-- Long after, in a world where no mace comes.
			waves()
			rig.strides.picture += 4000
			rig.bodies.picture += 4000
			units = crowd(Vars.content:unit("fortress"), Team.crux)
			for _ = 1, 40 do
				drawAll(rig, units)
			end
			assert.truthy(mace.sheet == nil, "it went")
			assert.equal(mace.pixels, 0)
			-- And comes again when it is seen again.
			assert.equal(mace.asked, false)
		end)
	end,

	["of two sheets that wait the one is worth more that saves the picture more sprites"] = function()
		run(function(rig, coming)
			local asked: { { run: () -> (), worth: () -> number } } = {}
			Threads.setBeside(function(work: () -> (), _: number?, worth: any)
				table.insert(asked, { run = work, worth = worth })
			end)
			waves(group("nova", 3, 20), group("fortress", 4, 20))
			settle(coming)
			local early = #asked
			assert.equal(early, 4)
			assert.truthy(asked[1].worth() > asked[3].worth(), "the sooner wave's")
			local units = crowd(Vars.content:unit("mace"), Team.crux)
			for _ = 1, 40 do
				drawAll(rig, units)
			end
			assert.equal(#asked, early + 2)
			local legs, body = asked[early + 1].worth(), asked[early + 2].worth()
			assert.equal({ math.min(legs, body), math.max(legs, body) }, { 12, 24 })
			assert.truthy(asked[1].worth() <= 0, "what nobody sees comes after")
		end)
	end,
})
