--!strict
-- Rodustry: original file (GPL-3.0).
-- Looks for units and buildings where there are many teams (src/core/entities/Squares): each finds what Java's finds, in the same order,
-- whatever happened to the units and the buildings since they were noted. The specs compare them with trees of their own, which are filled as Java
-- fills them, and with searches written after the Java ones, which go through all that such a tree gives.
local Api = require("../../../src/api")
local BulletType: any = require("../../../src/core/entities/bullet/BulletType")
local Groups: any = require("../../../src/core/gen/Groups")
local LAccess: any = require("../../../src/core/logic/LAccess")
local Num = require("../../../src/core/java/Num")
local QuadTree: any = require("../../../src/core/arc/math/geom/QuadTree")
local Rand: any = require("../../../src/core/arc/math/Rand")
local Rect: any = require("../../../src/core/arc/math/geom/Rect")
local Seq: any = require("../../../src/core/arc/struct/Seq")
local Squares: any = require("../../../src/core/entities/Squares")
local Team: any = require("../../../src/core/game/Team")
local Teams: any = require("../../../src/core/game/Teams")
local UnitSorts: any = require("../../../src/core/entities/UnitSorts")
local Units: any = require("../../../src/core/entities/Units")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local keep = require("../../keep")

local f32 = Num.f32
local SIZE, TEAMS = 100, 8
local KINDS = { "dagger", "flare", "mace", "fortress", "crawler", "zenith" }

local function teamOf(i: number): any
	return Team.all[i + 1]
end

local function world(seed: number, run: (world: any, chance: any) -> ())
	local it = Api.createWorld({
		map = {
			width = SIZE,
			height = SIZE,
			blocks = { { block = "core-shard", x = 8, y = 92, team = "sharded" } },
		} :: any,
		rules = { waveTimer = false, coreCapture = false, disableUnitCap = true },
		mode = "sandbox",
		seed = seed,
	})
	local many = Teams.MANY
	local ok, why = pcall(run, it, Rand.new(0, seed))
	Teams.MANY = many
	it:close()
	if not ok then
		error(why, 0)
	end
end

--#region units

-- The teams' trees, as Java's Teams fills them.
local function trees(): { [any]: any }
	local out = {}
	for _, data in Vars.state.teams.present do
		out[data.team] = QuadTree.new(Vars.world:getQuadBounds(Rect.new()))
	end
	for _, unit in Groups.unit do
		out[unit.team]:insert(unit)
	end
	return out
end

-- Java's Units.nearbyEnemies.
local function around(all: { [any]: any }, team: any, x: number, y: number, width: number, height: number): { any }
	local out = Seq.new()
	for _, data in Vars.state.teams.present do
		if data.team ~= team then
			all[data.team]:intersect(x, y, width, height, out)
		end
	end
	return table.move(out.items, 1, out.size, 1, {})
end

-- Java's Units.closestEnemy and bestEnemy.
local function search(near: { any }, team: any, x: number, y: number, range: number, pred: any, sort: any): any
	local result, cdist, cpriority = nil, 0, -99999
	for _, e in near do
		if e.dead or not pred(e) or e.team == Team.derelict or not e:targetable(team) or e:inFogTo(team) then
			continue
		end
		local cost
		if sort == nil then
			cost = f32(e:dst2(x, y) - f32(e.hitSize * e.hitSize))
			if not (cost < f32(range * range)) then
				continue
			end
		else
			if not e:within(x, y, f32(range + f32(e.hitSize / 2))) then
				continue
			end
			cost = sort(e, x, y)
		end
		local priority = e.type.targetPriority
		if (result == nil or cost < cdist or priority > cpriority) and priority >= cpriority then
			result, cdist, cpriority = e, cost, priority
		end
	end
	return result
end

local function id(unit: any): number
	return if unit == nil then -1 else unit.id
end

-- What may happen to a unit between two looks.
local CHANGES: { (unit: any, chance: any) -> () } = {
	function(unit, chance)
		unit:move(chance:range(60), chance:range(60))
	end,
	function(unit, chance)
		unit:set(chance:randomInt(99) * 8, chance:randomInt(99) * 8)
	end,
	function(unit, chance)
		unit:setProp(LAccess.x, chance:randomInt(99))
	end,
	function(unit, chance)
		unit:setProp(LAccess.y, chance:randomInt(99))
	end,
	function(unit)
		unit:setType(Vars.content:unit("scepter"))
	end,
	function(unit)
		unit:remove()
	end,
	function(unit)
		unit.dead = true
	end,
	function(unit, chance)
		unit.team = teamOf(chance:randomInt(TEAMS - 1) + 1)
	end,
}

--#endregion

return keep({ Vars }, {
	["a look finds the unit that Java's finds, wherever the units went since they were noted"] = function()
		local found, none, ties = 0, 0, 0
		for seed = 1, 3 do
			world(seed, function(_, chance)
				local function spawn()
					-- in rows, so that many are equally far from a place between them
					local x, y = chance:randomInt(12) * 64, chance:randomInt(12) * 64
					Vars.content
						:unit(KINDS[chance:randomInt(#KINDS - 1) + 1])
						:spawn(teamOf(chance:randomInt(TEAMS - 1) + 1), x, y)
				end
				for _ = 1, 90 do
					spawn()
				end
				Vars.state.teams:updateTeamStats()
				for tick = 1, 120 do
					Vars.state.teams:updateTeamStats()
					local all = trees()
					for k = 1, 6 do
						local units = {}
						for _, unit in Groups.unit do
							table.insert(units, unit)
						end
						local x, y = chance:randomInt(24) * 32, chance:randomInt(24) * 32
						local unit = units[chance:randomInt(#units - 1) + 1]
						if k > 1 then
							CHANGES[chance:randomInt(#CHANGES - 1) + 1](unit, chance)
							if chance:chance(0.4) then
								-- beside the one that changed
								x, y = unit.x + chance:range(40), unit.y + chance:range(40)
							elseif chance:chance(0.5) then
								-- halfway between it and one of its kind
								local other = units[chance:randomInt(#units - 1) + 1]
								if other ~= unit and not other.dead and not unit.dead then
									other:setType(unit.type)
									other:set(unit.x + chance:randomInt(8) * 16, unit.y + chance:randomInt(8) * 16)
									x, y = (unit.x + other.x) / 2, (unit.y + other.y) / 2
								end
							end
						end
						local team = teamOf(chance:randomInt(TEAMS - 1) + 1)
						local range = ({ 24, 60, 90, 200, 500 })[chance:randomInt(4) + 1]
						local size = f32(range * 2)
						local near = around(all, team, x - range, y - range, size, size)
						local pred = if k % 2 == 0
							then function(): boolean
								return true
							end
							else function(e: any): boolean
								return e:isGrounded()
							end
						local where = `seed {seed}, tick {tick}, look {k}`
						local closest = search(near, team, x, y, range, pred, nil)
						assert.equal(id(Units.closestEnemy(team, x, y, range, pred)), id(closest), where)
						for _, sort in { "closest", "farthest", "strongest", "weakest" } do
							assert.equal(
								id(Units.bestEnemy(team, x, y, range, pred, UnitSorts[sort])),
								id(search(near, team, x, y, range, pred, UnitSorts[sort])),
								`{where}, {sort}`
							)
						end
						-- all of them, in the order of the trees. This one fills them, so not at every look.
						if k % 3 == 0 then
							local order = {}
							Units.nearbyEnemies(team, x - range, y - range, size, size, function(e: any)
								table.insert(order, id(e))
							end)
							local want = {}
							for _, e in near do
								table.insert(want, id(e))
							end
							assert.equal(order, want, where)
						end
						if closest == nil then
							none += 1
						else
							found += 1
							for _, e in near do
								if e ~= closest and e:dst2(x, y) == closest:dst2(x, y) then
									ties += 1
									break
								end
							end
						end
					end
					while Groups.unit:size() < 90 do
						spawn()
					end
				end
				assert.equal(Vars.state.teams.number, Squares.owned(), "they were noted")
			end)
		end
		assert.truthy(found > 500 and none > 200 and ties > 30, `{found} {none} {ties}`)
	end,

	["whatever moves a unit or makes it grow tells the squares"] = function()
		local changes: { [string]: (unit: any) -> () } = {
			set = function(unit)
				unit:set(600, 200)
			end,
			move = function(unit)
				unit:move(400, 0)
			end,
			["logic's x"] = function(unit)
				unit:setProp(LAccess.x, 50)
			end,
			["logic's y"] = function(unit)
				unit:setProp(LAccess.y, 75)
			end,
			["a new type"] = function(unit)
				unit:setType(Vars.content:unit("eclipse"))
				assert.truthy(unit.hitSize > 50)
			end,
		}
		world(2, function(_, _)
			for i = 1, TEAMS do
				Vars.content:unit("dagger"):spawn(teamOf(i), 700, 700)
			end
			local teams = Vars.state.teams
			teams:updateTeamStats()
			for name, change in changes do
				local unit = Vars.content:unit("flare"):spawn(teamOf(3), 200, 232)
				-- One that is alone in its team's tree is found wherever it is.
				for _, other in teamOf(3):data().units:list() do
					other:remove()
				end
				teams:updateTeamStats()
				change(unit)
				assert.equal(Squares.owned(), teams.number)
				local x, y = unit.x, unit.y + unit.hitSize / 2 + 1
				local function any(e: any): boolean
					return e == unit
				end
				assert.truthy(rawequal(Units.closestEnemy(teamOf(1), x, y, 4, any), unit), name)
				assert.truthy(rawequal(Units.bestEnemy(teamOf(1), x, y, 4, any, UnitSorts.closest), unit), name)
				local met = 0
				Units.nearbyEnemies(teamOf(1), x - 4, y - 4, 8, 8, function()
					met += 1
				end)
				assert.equal(met, 1, name)
				unit:remove()
			end
		end)
	end,

	["nobody beyond the trees' edges is found"] = function()
		world(6, function(_, _)
			for i = 1, TEAMS do
				Vars.content:unit("flare"):spawn(teamOf(i), 700, 700)
			end
			local bounds = Vars.world:getQuadBounds(Rect.new())
			local unit = Vars.content:unit("flare"):spawn(teamOf(3), bounds.x - 100, 200)
			local teams = Vars.state.teams
			teams:updateTeamStats()
			teams:updateTeamStats()
			assert.equal(Squares.owned(), teams.number)
			local function any(): boolean
				return true
			end
			assert.equal(Units.closestEnemy(teamOf(1), unit.x, unit.y, 50, any), nil)
			assert.equal(#around(trees(), teamOf(1), unit.x - 50, unit.y - 50, 100, 100), 0)
		end)
	end,

	["of two that are as good the tree's first is found, and a bullet hits it first"] = function()
		local results = {}
		for _, many in { math.huge, Teams.MANY } do
			world(3, function(_, _)
				Teams.MANY = many
				local teams = Vars.state.teams
				for i = 1, TEAMS do
					Vars.content:unit("dagger"):spawn(teamOf(i), 60, 740)
				end
				-- in one node each, on both sides of the map's middle, and the first of the group is the last of the tree
				local bounds = Vars.world:getQuadBounds(Rect.new())
				local x, y = bounds.x + bounds.width / 2, bounds.y + bounds.height / 2
				local one = Vars.content:unit("dagger"):spawn(teamOf(3), x + 6, y - 6)
				local two = Vars.content:unit("dagger"):spawn(teamOf(3), x - 6, y + 6)
				for i = 1, 6 do
					Vars.content:unit("dagger"):spawn(teamOf(3), 80 + i * 30, 60)
				end
				teams:updateTeamStats()
				teams:updateTeamStats()
				assert.equal(Squares.owned() == teams.number, many ~= math.huge)
				local function any(): boolean
					return true
				end
				local out = {}
				table.insert(out, Units.closestEnemy(teamOf(1), x, y, 50, any) == two)
				for _, sort in { "closest", "strongest", "weakest" } do
					table.insert(out, Units.bestEnemy(teamOf(1), x, y, 50, any, UnitSorts[sort]) == two)
				end
				assert.equal(out, { true, true, true, true }, `{many}`)
				local shot = BulletType.new(0, 5)
				shot.lifetime, shot.collidesGround, shot.hitSize = 60, true, 20
				for _, unit in Groups.unit do
					unit:updateLastPosition()
				end
				shot:create(nil, teamOf(1), x, y, 0):updateLastPosition()
				Groups.bullet:collide()
				table.insert(results, { one.health < one.maxHealth, two.health < two.maxHealth })
			end)
		end
		assert.equal(results[1], { false, true })
		assert.equal(results[2], results[1])
	end,

	["a fight of many teams goes as it goes with every tree filled at once"] = function()
		local hashes = {}
		for _, many in { Teams.MANY, math.huge } do
			world(5, function(it, chance)
				Teams.MANY = many
				local noted = 0
				for i = 1, TEAMS do
					local at = 20 + i * 7
					for k = 1, 5 do
						Vars.content:unit(KINDS[k]):spawn(teamOf(i), (at + k) * 8, (20 + chance:randomInt(50)) * 8)
					end
					Vars.world:tile(at, 75):setNet(Vars.content:block("duo"), teamOf(i), 0)
					Vars.world:build(at, 75):handleItem(nil, Vars.content:item("graphite"))
				end
				for _ = 1, 240 do
					it:step()
					noted += if Squares.owned() == Vars.state.teams.number then 1 else 0
				end
				assert.truthy(if many == math.huge then noted == 0 else noted > 200, `{noted}`)
				assert.truthy(Groups.unit:size() < 5 * TEAMS, "some fell")
				table.insert(hashes, it:hash())
			end)
		end
		assert.equal(hashes[1], hashes[2])
	end,

	["what a turret found among the buildings holds until one comes or goes, and is what a new search finds"] = function()
		local same, none = 0, 0
		for seed = 1, 3 do
			world(seed, function(_, chance)
				local indexer = Vars.indexer
				local wall, router = Vars.content:block("copper-wall"), Vars.content:block("conveyor")
				local keepers = {}
				for i = 1, 12 do
					local x, y = chance:randomInt(90) + 4, chance:randomInt(90) + 4
					Vars.world:tile(x, y):setNet(Vars.content:block("duo"), teamOf(i % 3 + 1), 0)
					table.insert(keepers, Vars.world:build(x, y))
				end
				local function walls(b: any): boolean
					return not b.block.underBullets
				end
				for round = 1, 250 do
					local x, y = chance:randomInt(97) + 1, chance:randomInt(97) + 1
					local tile = Vars.world:tile(x, y)
					if tile.build == nil then
						tile:setNet(if chance:chance(0.8) then wall else router, teamOf(chance:randomInt(3) + 1), 0)
					elseif tile.build.block == wall and chance:chance(0.5) then
						tile.build:changeTeam(teamOf(chance:randomInt(3) + 1))
					elseif tile.build.block == wall then
						tile:setNet(Vars.content:block("air"))
					end
					if round % 5 == 0 then
						-- two that are as near to a turret, on both sides of it
						local middle = keepers[round // 5 % #keepers + 1].tile
						local dx, dy, team =
							chance:randomInt(3) + 1, chance:randomInt(3) + 1, teamOf(chance:randomInt(3) + 1)
						for side = -1, 1, 2 do
							local beside = Vars.world:tile(middle.x + side * dx, middle.y + side * dy)
							if beside ~= nil and (beside.build == nil or beside.build.block == wall) then
								beside:setNet(wall, team, 0)
							end
						end
					end
					if round % 60 == 0 then
						-- a block is another than it was, as a patch makes it
						wall.priority = if wall.priority == Vars.content:block("duo").priority
							then router.priority
							else Vars.content:block("duo").priority
						require("../../../src/core/entities/comp/BuildingComp").forgetKept()
					end
					for i, b in keepers do
						local range = if (i + round // 40) % 2 == 0 then 110 else 220
						local new = Units.findEnemyTile(b.team, b.x, b.y, range, walls)
						local kept = Units.findEnemyTile(b.team, b.x, b.y, range, walls, b)
						assert.truthy(rawequal(new, kept), `seed {seed}, round {round}, {i}`)
						if new == nil then
							none += 1
						else
							same += 1
						end
					end
				end
				-- Nobody is kept that isn't there any more.
				for _, b in keepers do
					assert.truthy(indexer.kept[b] ~= nil)
					b.tile:setNet(Vars.content:block("air"))
				end
				assert.equal(next(indexer.kept), nil)
			end)
		end
		assert.truthy(same > 2000 and none > 100, `{same} {none}`)
	end,

	["of two buildings that are as near, the tree's first is found, also after the tree changed far away"] = function()
		world(4, function(_, _)
			local wall = Vars.content:block("copper-wall")
			local bounds = Vars.world:getQuadBounds(Rect.new())
			local x, y = (bounds.x + bounds.width / 2) // 8, (bounds.y + bounds.height / 2) // 8
			Vars.world:tile(x, y):setNet(Vars.content:block("duo"), teamOf(2), 0)
			local duo = Vars.world:build(x, y)
			Vars.world:tile(x + 4, y - 4):setNet(wall, teamOf(3), 0)
			Vars.world:tile(x - 4, y + 4):setNet(wall, teamOf(3), 0)
			local function walls(b: any): boolean
				return b.block == wall
			end
			local function both(range: number): any
				local kept = Units.findEnemyTile(duo.team, duo.x, duo.y, range, walls, duo)
				assert.truthy(rawequal(kept, Units.findEnemyTile(duo.team, duo.x, duo.y, range, walls)))
				return kept
			end
			local first = both(110)
			assert.truthy(first ~= nil and both(16) == nil and rawequal(both(110), first))
			for i = 1, 8 do
				Vars.world:tile(2 + i * 3, 3):setNet(wall, teamOf(3), 0)
			end
			assert.truthy(not rawequal(both(110), first), "now the other one is first")
			-- the one that was found goes, and then the last one in reach
			for left = 1, 0, -1 do
				local found = both(110)
				found.tile:setNet(Vars.content:block("air"))
				assert.truthy(not rawequal(both(110), found) and (both(110) ~= nil) == (left > 0))
			end
		end)
	end,

	["squares name every team that is there, and forget those that went"] = function()
		local squares = Squares.new()
		local chance = Rand.new(0, 9)
		local boxes: { any } = {}
		for round = 1, 3000 do
			if #boxes < 40 or chance:chance(0.5) then
				local x, y, size = chance:range(1500), chance:range(1500), chance:random(100)
				local box = { team = chance:randomInt(5), x = x, y = y, right = x + size, top = y + size }
				table.insert(boxes, box)
				squares:put(box.team, box.x, box.y, box.right, box.top, 1)
			else
				local box = table.remove(boxes, chance:randomInt(#boxes - 1) + 1) :: any
				squares:put(box.team, box.x, box.y, box.right, box.top, -1)
			end
			local team, x, y, size = chance:randomInt(5), chance:range(1500), chance:range(1500), chance:random(700)
			local others, look = squares:look(team, x, y, x + size, y + size)
			for _, box in boxes do
				if box.x < x + size and box.right > x and box.y < y + size and box.top > y then
					assert.truthy((squares.seen[box.team] or 0) >= look, `round {round}`)
					assert.truthy(others or box.team == team, `round {round}`)
				end
			end
		end
		for _, box in boxes do
			squares:put(box.team, box.x, box.y, box.right, box.top, -1)
		end
		assert.equal(squares:look(-1, -2000, -2000, 2000, 2000), true, "too wide a look can't say")
		assert.equal(squares:look(-1, -1300, -1300, 1300, 1300), false)
		-- holds: one of team 2 was found at 100 from here, with priority 1
		local function kept(change: (squares: any) -> ()): (boolean, boolean)
			local puts = squares.puts
			change(squares)
			return squares:holds(puts, 1, 0, 0, 200, 77, 1, 100), squares:holds(puts, 1, 0, 0, 200, nil, 0, 0)
		end
		local function both(name: string, found: boolean, nobody: boolean, change: (squares: any) -> ())
			assert.equal({ kept(change) }, { found, nobody }, name)
		end
		both("nothing", true, true, function() end)
		both("an own building", true, true, function(it)
			it:changed(1, 1, 50, 0, 4, 1, 80)
		end)
		both("a nearer one", false, false, function(it)
			it:changed(1, 2, 50, 0, 4, 1, 80)
		end)
		both("one farther away", true, false, function(it)
			it:changed(1, 3, 150, 0, 4, 1, 80)
		end)
		both("one farther away that comes first", false, false, function(it)
			it:changed(1, 3, 150, 0, 4, 2, 80)
		end)
		both("a nearer one that comes later", true, false, function(it)
			it:changed(1, 3, 50, 0, 4, 0, 80)
		end)
		both("one out of reach", true, true, function(it)
			it:changed(1, 3, 250, 0, 4, 2, 80)
		end)
		both("another one goes", true, true, function(it)
			it:changed(-1, 2, 50, 0, 4, 1, 80)
		end)
		both("this one goes", false, true, function(it)
			it:changed(-1, 2, 104, 0, 4, 1, 77)
		end)
		both("more than the log has", false, false, function(it)
			for _ = 1, 257 do
				it:changed(1, 1, 50, 0, 4, 1, 80)
			end
		end)
		both("a patch", false, false, function(it)
			it:expire()
		end)
	end,
})
