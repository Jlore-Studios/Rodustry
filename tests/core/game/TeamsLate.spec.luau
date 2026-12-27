--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client in a server's game counts of the teams (Teams.updateTeamStats): when it counts, and that a team's tree has its units, where
-- they are, once somebody asks.
local Api = require("../../../src/api")
local BulletType: any = require("../../../src/core/entities/bullet/BulletType")
local Core: any = require("../../../src/core/arc/Core")
local Groups: any = require("../../../src/core/gen/Groups")
local Rand: any = require("../../../src/core/arc/math/Rand")
local Seq: any = require("../../../src/core/arc/struct/Seq")
local Team: any = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams")
local Time: any = require("../../../src/core/arc/util/Time")
local Units: any = require("../../../src/core/entities/Units")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local busyworld = require("../../roblox/busyworld")
local heap = require("../../../tools/memory/heap")
local keep = require("../../keep")

local KINDS = { "dagger", "flare", "mace", "nova" }

-- A client's world, in which run() has units of two teams at hand.
local function world(run: (units: { any }, add: (team: any, x: number, y: number) -> any) -> ())
	keep({ Core, Vars }, {
		play = function()
			local busy = busyworld.new(0, 900, 400)
			local delta = Time.delta
			local units: { any } = {}
			local function add(team: any, x: number, y: number): any
				local unit = Vars.content:unit(KINDS[#units % #KINDS + 1]):spawn(team, x, y)
				table.insert(units, unit)
				return unit
			end
			for i = 1, 40 do
				add(if i % 3 == 0 then Team.sharded else Team.crux, 100 + i * 12, 150 + i % 5 * 30)
			end
			local clientOf = rawget(Vars.net, "client")
			function Vars.net.client(): boolean
				return true
			end
			-- Whom a snapshot may still name.
			Vars.netClient = { addRemovedEntity = function() end }
			Time.delta = 1
			local ok, why = pcall(run, units, add)
			Vars.net.client, Time.delta = clientOf, delta
			busy.close()
			if not ok then
				error(why, 0)
			end
		end,
	}).play()
end

local function ids(units: any): { number }
	local out = {}
	for _, unit in units do
		table.insert(out, unit.id)
	end
	table.sort(out)
	return out
end

local function tick()
	Vars.state.tick += 1
	Vars.state.teams:updateTeamStats()
end

return keep({ Core, Vars }, {
	["a unit that comes or goes is counted at once, and who asks for a team's finds them where they are"] = function()
		world(function(units: { any }, add: (team: any, x: number, y: number) -> any)
			local chance = Rand.new(0, 3)
			local found = 0
			for frame = 1, 120 do
				for _, unit in units do
					unit.x += chance:range(6)
					unit.y += chance:range(6)
				end
				if frame % 7 == 0 then
					add(if frame % 2 == 0 then Team.crux else Team.malis, 300, 200)
				end
				if frame % 5 == 0 then
					table.remove(units, chance:randomInt(#units - 1) + 1):remove()
				end
				if frame % 11 == 0 then
					-- One for another, in one frame.
					units[1]:remove()
					table.remove(units, 1)
					add(Team.sharded, 250, 180)
				end
				tick()
				local x, y = 100 + chance:random(400), 100 + chance:random(150)
				local teams = Vars.state.teams
				for _, team in { Team.crux, Team.sharded, Team.malis } do
					local data = team:data()
					local own: { any }, near = {}, {}
					for _, unit in units do
						if unit.team == team then
							table.insert(own, unit)
							if unit.x > x and unit.x < x + 90 and unit.y > y and unit.y < y + 90 then
								table.insert(near, unit)
							end
						end
					end
					assert.equal(ids(data.units), ids(own), `{team.name}, frame {frame}`)
					assert.equal(data.unitCount, #own, `{team.name}, frame {frame}, {data.units.size}`)
					assert.equal(
						teams.present:contains(data),
						#own > 0 or data.cores.size > 0 or data.buildings.size > 0
					)
					-- Not asked in each frame.
					if frame % 3 ~= 0 then
						local out = Seq.new()
						data:tree():intersect(x - 20, y - 20, 130, 130, out)
						local seen = ids(out)
						for _, unit in near do
							found += 1
							assert.truthy(table.find(seen, unit.id) ~= nil, `{team.name}, frame {frame}: {unit.id}`)
						end
						assert.equal(data:tree().totalObjects, #own)
					end
				end
			end
			assert.truthy(found > 100, `{found}`)
		end)
	end,

	["it counts seldom while they stay, and fills the trees of those who are asked alone"] = function()
		world(function(units: { any })
			local crux, sharded = Team.crux:data(), Team.sharded:data()
			tick()
			local counts, clear = 0, crux.units.clear
			function crux.units.clear(self: any)
				counts += 1
				clear(self)
			end
			for _ = 1, 100 do
				tick()
			end
			assert.equal(counts, 100 / Teams.COUNT)
			assert.equal({ crux.unitTree == nil, sharded.unitTree == nil }, { true, true })
			Units.nearbyEnemies(Team.sharded, 0, 0, 700, 700, function() end)
			assert.equal({ crux.unitTree == nil, sharded.unitTree == nil }, { false, true })
			units[1].team = Team.sharded
			tick()
			assert.truthy(sharded.units:contains(units[1]) and not crux.units:contains(units[1]))
			assert.truthy(sharded:tree().totalObjects == sharded.units.size)
			-- A boss comes late, but it comes.
			local bosses = Vars.state.teams.bosses
			units[2].team = Vars.state.rules.waveTeam
			tick()
			units[2].isBoss = function(): boolean
				return true
			end
			for _ = 1, Teams.COUNT do
				tick()
			end
			assert.equal(bosses.size, 1)
			-- What a clock that is set back can't hold up.
			units[2].isBoss = nil
			Vars.state.tick = 0
			tick()
			assert.equal(bosses.size, 0)
			-- On a server each is there at once.
			function Vars.net.client(): boolean
				return false
			end
			units[1].team = Team.crux
			tick()
			assert.truthy(crux.units:contains(units[1]))
			assert.equal(sharded.unitTree.totalObjects, sharded.units.size)
		end)
	end,

	["the first few looks for a team's units are answered from their list, with whom its tree would give"] = function()
		world(function(units: { any })
			local before, chance = Teams.LOOKS, Rand.new(0, 5)
			Teams.LOOKS = 3
			local crux, found = Team.crux:data(), 0
			local ok, why = pcall(function()
				for frame = 1, 40 do
					tick()
					for _, unit in units do
						unit.x += chance:range(6)
						unit.y += chance:range(6)
					end
					for look = 1, 5 do
						local x, y, size = 100 + chance:random(400), 100 + chance:random(150), 40 + chance:random(100)
						local want, got = {}, {}
						for _, unit in units do
							local half = unit.hitSize / 2
							if
								unit.team == Team.crux
								and math.abs(unit.x - x - size / 2) < size / 2 + half
								and math.abs(unit.y - y - size / 2) < size / 2 + half
							then
								table.insert(want, unit)
							end
						end
						Units.nearbyEnemies(Team.sharded, x, y, size, size, function(unit: any)
							table.insert(got, unit)
						end)
						assert.equal(ids(got), ids(want), `frame {frame}, look {look}`)
						assert.equal(crux.unitTree == nil, look <= 3, `frame {frame}, look {look}: the tree`)
						found += #got
					end
				end
				assert.truthy(found > 200, `{found}`)
				-- On a server the tree has all of them.
				function Vars.net.client(): boolean
					return false
				end
				tick()
				assert.equal(crux:look(0, 0, 900, 900, error), false)
			end)
			Teams.LOOKS = before
			assert.truthy(ok, tostring(why))
		end)
	end,

	["a bullet hits whom nobody has asked for yet"] = function()
		world(function(units: { any })
			local shot = BulletType.new(1, 1)
			shot.lifetime, shot.collidesGround = 60, true
			for _, unit in units do
				unit:updateLastPosition()
			end
			local hits = 0
			for i, unit in units do
				tick()
				assert.equal(unit.team:data().unitTree, nil)
				local enemy = if unit.team == Team.crux then Team.sharded else Team.crux
				local bullet = shot:create(nil, enemy, unit.x, unit.y, 0)
				bullet:updateLastPosition()
				function bullet.collision()
					hits += 1
				end
				Groups.bullet:collide()
				bullet:remove()
				assert.truthy(hits >= i, `{unit.type.name} {i}`)
			end
		end)
	end,

	["nothing holds a unit that is gone, though nobody asks for its team again"] = function()
		local probe: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
		world(function(units: { any })
			-- What holds them is in registers of this function, which are gone when it returns.
			local function fight()
				tick()
				Groups.unit:fillTree()
				Groups.unit:tree()
				for _, team in { Team.crux, Team.sharded } do
					Units.nearbyEnemies(team, 0, 0, 900, 900, function() end)
				end
				assert.truthy(Team.crux:data().unitTree ~= nil and Team.sharded:data().unitTree ~= nil)
				-- Their trees are put aside with this.
				tick()
				assert.truthy(Team.crux:data().spareTree ~= nil and Team.sharded:data().spareTree ~= nil)
				for _, unit in units do
					probe[unit] = true
					unit:remove()
				end
				table.clear(units)
			end
			fight()
			Groups.unit:fillTree()
			-- A client's physics looks every 60 updates for who is gone.
			for _ = 1, 70 do
				tick()
				Vars.unitPhysics:begin()
			end
			heap.collect()
			local left = 0
			for _ in probe do
				left += 1
			end
			assert.equal(left, 0)
		end)
	end,

	["nothing holds the teams of a world that was left"] = function()
		local probe: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
		local function open(): any
			return Api.createWorld({ map = { width = 40, height = 40 }, mode = "sandbox", seed = 1 })
		end
		keep({ Core, Vars }, {
			leave = function()
				local game = open()
				tick()
				probe[Team.sharded:data()] = "sharded"
				game:close()
			end,
		}).leave()
		local empty = open()
		heap.collect()
		empty:close()
		assert.truthy(next(probe) == nil)
	end,
})
