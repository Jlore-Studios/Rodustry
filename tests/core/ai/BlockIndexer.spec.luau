--!strict
-- Rodustry: original file (GPL-3.0).
-- BlockIndexer (src/core/ai/BlockIndexer.luau) against Java's: pathindexer.json has everything it holds and what it
-- answers to random searches, as a world loads and after each of a run of operations on it.

local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local pathworlds = require("../../pathworlds")
local Blocks = require("../../../src/core/content/Blocks") :: any
local BlockFlag = require("../../../src/core/world/meta/BlockFlag")
local BlockIndexer = require("../../../src/core/ai/BlockIndexer")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local QuadTree = require("../../../src/core/arc/math/geom/QuadTree") :: any
local Rand = require("../../../src/core/arc/math/Rand")
local Rect = require("../../../src/core/arc/math/geom/Rect")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars")

local worlds: any = json.decode(fs.readFile("data/upstream/vectors/pathindexer.json"))

-- Where the buildings of a Seq are.
local function builds(list: any): { number }
	local out = {}
	for _, b in list do
		table.insert(out, b.tile:array())
	end
	return out
end

local function at(b: any): number
	return if b == nil then -1 elseif b.tile ~= nil then b.tile:array() else b:array()
end

local function quadrants(indexer: any, ores: any): { any }
	local out = {}
	for id = 0, indexer.oreCount - 1 do
		local quads = ores[id + 1]
		if quads ~= nil then
			for i = 0, indexer.quadWidth * indexer.quadHeight - 1 do
				local list = quads[i]
				if list ~= nil then
					local x = i // indexer.quadHeight
					table.insert(out, { id, x, i % indexer.quadHeight, list:toArray() } :: { any })
				end
			end
		end
	end
	return out
end

local function checkQuery(indexer: any, q: any, where: string)
	local team, x, y, range = Team.get(q.team), q.x, q.y, q.range
	local found = Seq.new()
	local function add(b: any)
		found:add(b)
	end
	local function pred(b: any): boolean
		return b.block.size ~= q.size
	end
	local got: { any }
	if q.kind == 0 then
		got = { indexer:eachBlock(team, x, y, range, pred, add), builds(found) }
	elseif q.kind == 1 then
		got = { indexer:eachBlock(nil, x, y, range, pred, add), builds(found) }
	elseif q.kind == 2 then
		local rect = Rect.new(x, y, range, range // 2)
		got = { indexer:eachBlock(team, rect, pred, add), builds(found) }
	elseif q.kind == 3 then
		indexer:allBuildings(x, y, range, add)
		got = { builds(found) }
	elseif q.kind == 4 then
		got = {
			at(indexer:findTile(team, x, y, range, pred, q.yes)),
			at(indexer:findTile(team, x, y, range, pred, q.yes, team)),
			at(indexer:findTile(team, x, y, range, pred)),
		}
	elseif q.kind == 5 then
		got = { at(indexer:findEnemyTile(team, x, y, range, pred)) }
	elseif q.kind == 6 then
		local function size(b: any): number
			return b.block.size
		end
		got = { at(indexer:findEnemyTile(team, x, y, range, size, pred, if q.yes then Team.get(2) else nil)) }
	elseif q.kind == 7 then
		got = { at(indexer:findClosestOre(x, y, Vars.content:items():get(q.item))) }
	elseif q.kind == 8 then
		got = { at(indexer:findClosestWallOre(x, y, Vars.content:items():get(q.item))) }
	elseif q.kind == 9 then
		got = { at(indexer:findClosestFlag(x, y, team, BlockFlag.all[q.flag + 1])) }
	else
		if team:data().turretTree ~= nil then
			team:data().turretTree:intersect(x, y, 1, 1, found)
		end
		got = { builds(found) }
	end
	assert.equal(got, q.result, `{where}, kind {q.kind}`)
end

local function check(indexer: any, want: any, where: string)
	local content = Vars.content
	local present = {}
	for _, item in indexer:getAllPresentOres() do
		table.insert(present, item.id)
	end
	assert.equal(present, want.present, `{where}: present ores`)
	for _, item in content:items() do
		local counts = { indexer.allOres:get(item), indexer.allWallOres:get(item) }
		assert.equal(counts, want.counts[item.id + 1], `{where}: {item.name}`)
		assert.equal(indexer:hasOre(item), counts[1] > 0)
		assert.equal(indexer:hasWallOre(item), counts[2] > 0)
	end
	assert.equal(quadrants(indexer, indexer.ores), want.ores, `{where}: ores`)
	assert.equal(quadrants(indexer, indexer.wallOres), want.wallOres, `{where}: wall ores`)

	local active = {}
	for _, team in indexer.activeTeams do
		table.insert(active, team.id)
	end
	assert.equal(active, want.active, `{where}: active teams`)
	local blocks = {}
	for _, block in content:blocks() do
		if indexer:isBlockPresent(block) then
			table.insert(blocks, block.id)
		end
	end
	assert.equal(blocks, want.blocks, `{where}: blocks present`)
	local vents = {}
	for _, tile in indexer:getFlaggedFloors(BlockFlag.steamVent) do
		table.insert(vents, tile:array())
	end
	assert.equal(vents, want.vents, `{where}: vents`)

	for _, t in want.teams do
		local team = Team.get(t.id)
		local data = team:data()
		local name = `{where}, team {t.id}`
		assert.equal(data.unitCap, t.unitCap, `{name}: unit cap`)
		assert.equal(builds(data.buildings), t.buildings, `{name}: buildings`)
		for i, b in data.buildings.items do
			assert.equal({ b.indexerBuildIndex, b.indexerBuildTypeIndex }, t.at[i], `{name}: indices of {i}`)
		end
		local flags = {}
		for _, flag in BlockFlag.all do
			local list = indexer:getFlagged(team, flag)
			if list:any() then
				table.insert(flags, { flag.ordinal, builds(list) } :: { any })
			end
		end
		assert.equal(flags, t.flags, `{name}: flags`)
		local types = {}
		for _, block in content:blocks() do
			local list = data.buildingTypes:get(block)
			if list ~= nil and list:any() then
				table.insert(types, { block.name, builds(list) } :: { any })
			end
		end
		assert.equal(types, t.types, `{name}: types`)
		local tree, turrets = Seq.new(), Seq.new()
		if data.buildingTree ~= nil then
			data.buildingTree:intersect(-50, -50, 900, 900, tree)
		end
		if data.turretTree ~= nil then
			data.turretTree:intersect(-50, -50, 900, 900, turrets)
		end
		assert.equal(builds(tree), t.tree, `{name}: tree`)
		assert.equal(builds(turrets), t.turrets, `{name}: turret tree`)
		assert.equal(builds(indexer:getDamaged(team)), t.damaged, `{name}: damaged`)
	end

	for i, q in want.queries do
		checkQuery(indexer, q, `{where}, query {i}`)
	end
	local function one(): number
		return 1
	end
	local function any(): boolean
		return true
	end
	for i, mine in want.mine do
		local source = if i == 1 then nil else Team.get(i - 1)
		local found = indexer:findEnemyTile(Team.get(2), 96, 96, 3, one, any, source)
		assert.equal(at(found), mine, `{where}: the mine, from {i - 1}`)
	end
	assert.equal({
		at(indexer:findClosestWallOre(0, 0, content:item("beryllium"))),
		at(indexer:findClosestWallOre(0, 0, content:item("thorium"))),
	}, want.corner, `{where}: wall ores from the corner`)
	assert.equal(at(indexer:findClosestOre(160, 200, content:item("scrap"))), want.scrap, `{where}: scrap`)

	local teams = Vars.state.teams
	for pass = 0, 1 do
		teams.present:clear()
		if pass == 1 then
			for _, id in { 6, 1, 0, 2 } do
				teams.present:add(Team.get(id):data())
			end
		end
		for _, enemy in want.enemies do
			if enemy[1] == pass then
				local got = builds(indexer:getEnemy(Team.get(enemy[2]), BlockFlag.all[enemy[3] + 1]))
				assert.equal(got, enemy[4], `{where}: pass {pass}, enemies of {enemy[2]} with flag {enemy[3]}`)
			end
		end
	end
	teams.present:clear()
end

-- A 40x40 world of stone, loaded.
local function empty()
	pathworlds.load({
		w = 40,
		h = 40,
		floors = { "stone" },
		floor = table.create(40 * 40, 0),
		wall = table.create(40 * 40, 0),
		wallBlock = "stone-wall",
		spawns = {},
		builds = {},
	})
	pathworlds.loaded()
end

local function put(block: any, x: number, y: number, team: any): any
	local tile = Vars.world:tile(x, y)
	tile:setBlock(block, team)
	return tile.build
end

return pathworlds.tests({
	["holds and answers what Java's does, as loaded and after every operation"] = function()
		for i, w in worlds do
			pathworlds.load(w)
			pathworlds.loaded()
			local indexer = Vars.indexer
			check(indexer, w.snapshots[1], `world {i}, loaded`)
			for j, op in w.ops do
				pathworlds.apply(op)
				check(indexer, w.snapshots[j + 1], `world {i}, operation {j}`)
			end
			if #w.snapshots > #w.ops + 1 then
				Events.fire(EventType.WorldLoadEvent.new())
				check(indexer, w.snapshots[#w.snapshots], `world {i}, loaded again`)
			end
		end
	end,

	["the overloads with a unit or a building take its team and position"] = function()
		pathworlds.load(worlds[1])
		pathworlds.loaded()
		local indexer = Vars.indexer
		local copper = Vars.content:item("copper")
		local core = Vars.world:tile(5, 6).build
		local wanted, got = Seq.new(), Seq.new()
		local function any(): boolean
			return true
		end
		assert.truthy(indexer:eachBlock(core.team, core.x, core.y, 60, any, function(b: any)
			wanted:add(b)
		end))
		assert.truthy(indexer:eachBlock(core, 60, any, function(b: any)
			got:add(b)
		end))
		assert.truthy(wanted.size > 1)
		assert.equal(builds(got), builds(wanted))
		assert.equal(indexer:findClosestOre(core, copper), indexer:findClosestOre(core.x, core.y, copper))
		local beryllium = Vars.content:item("beryllium")
		local wall = indexer:findClosestWallOre(core.x, core.y, beryllium)
		assert.truthy(wall ~= nil)
		assert.equal(indexer:findClosestWallOre(core, beryllium), wall)
		assert.equal(indexer:eachBlock(nil, Rect.new(0, 0, 100, 100), any, any), false, "no null teams with a Rect")
		assert.equal(indexer:eachBlock(Team.get(9), 0, 0, 100, any, any), false, "a team with nothing")
		assert.equal(indexer:eachBlock(Team.get(9), Rect.new(0, 0, 100, 100), any, any), false)
	end,

	["a team's tree is walked when a search reaches one of its buildings, and only then"] = function()
		pathworlds.load(worlds[1])
		pathworlds.loaded()
		local indexer = Vars.indexer
		local rect = Rect.new()
		local walks = 0
		local function any(): boolean
			return true
		end
		-- Counts how often a tree is walked. Its nodes are trees of their own, so this is the whole one's.
		local function watch(tree: any)
			function tree.intersect(self: any, ...: any)
				walks += 1
				return QuadTree.intersect(self, ...)
			end
		end
		local function edges(tree: any): (number, number, number, number)
			local all = Seq.new()
			tree:getObjects(all)
			local left, bottom, right, top = math.huge, math.huge, -math.huge, -math.huge
			for _, b in all do
				b:hitbox(rect)
				left, bottom = math.min(left, rect.x), math.min(bottom, rect.y)
				right, top = math.max(right, rect.x + rect.width), math.max(top, rect.y + rect.height)
			end
			return left, bottom, right, top
		end
		local function searched(x: number, y: number, team: any): number
			walks = 0
			local found = indexer:findTile(team, x, y, 16, any)
			local once = walks
			local all, plain = Seq.new(), Seq.new()
			indexer:allBuildings(x, y, 16, function(b: any)
				all:add(b)
			end)
			-- without the reaches, every tree is walked, and the answers are the same
			local reaches = indexer.reaches
			indexer.reaches = {}
			walks = 0
			assert.equal(indexer:findTile(team, x, y, 16, any), found)
			assert.equal(walks, 1)
			indexer:allBuildings(x, y, 16, function(b: any)
				plain:add(b)
			end)
			indexer.reaches = reaches
			assert.equal(builds(all), builds(plain))
			return once
		end
		local function around(team: any)
			local left, bottom, right, top = edges(team:data().buildingTree)
			local x, y = (left + right) / 2, (bottom + top) / 2
			assert.equal(searched(x, y, team), 1)
			for _, side in
				{ { left - 16, y, 1, 0 }, { right + 16, y, -1, 0 }, { x, bottom - 16, 0, 1 }, { x, top + 16, 0, -1 } }
			do
				assert.equal(searched(side[1], side[2], team), 0, "just out of reach")
				assert.equal(searched(side[1] + side[3], side[2] + side[4], team), 1, "just in it")
			end
		end

		local teams = 0
		for _, team in indexer.activeTeams do
			watch(team:data().buildingTree)
			around(team)
			teams += 1
		end
		assert.truthy(teams > 1)
		-- allBuildings asks each team, and walks the trees of those it reaches
		walks = 0
		indexer:allBuildings(-500, -500, 16, any)
		assert.equal(walks, 0)

		-- one more building widens its team's reach
		local core = Vars.world:tile(5, 6).build
		local tree = core.team:data().buildingTree
		local _, _, right = edges(tree)
		local far = nil
		for _, tile in Vars.world.tiles do
			if tile.build == nil and tile.x * 8 > right + 16 and tile:block() == Blocks.air then
				far = tile
			end
		end
		assert.truthy(far ~= nil)
		far:setBlock(Blocks.copperWall, core.team)
		around(core.team)
		-- a tree that something else filled is always walked, and so is one that it adds to
		local other = QuadTree.new(tree.bounds)
		other:insert(core)
		watch(other)
		core.team:data().buildingTree = other
		assert.equal(searched(-500, -500, core.team), 1)
		far:setBlock(Blocks.air)
		far:setBlock(Blocks.copperWall, core.team)
		assert.equal(searched(-500, -500, core.team), 1)
		-- as one that it never made is
		indexer.reaches = {}
		far:setBlock(Blocks.air)
		far:setBlock(Blocks.copperWall, core.team)
		assert.equal(searched(-500, -500, core.team), 1)
		-- and a world that's loaded begins again
		Events.fire(EventType.WorldLoadEvent.new())
		around(core.team)
	end,

	["what a building was in, it leaves"] = function()
		empty()
		local indexer = Vars.indexer
		local team = Team.get(1)
		local data = team:data()
		-- A block with one flag.
		assert.equal(Blocks.battery.flags.size, 1)
		local battery = put(Blocks.battery, 5, 5, team)
		assert.equal(builds(indexer:getFlagged(team, BlockFlag.battery)), builds({ battery }))
		Vars.world:tile(5, 5):setBlock(Blocks.air)
		assert.equal(indexer:getFlagged(team, BlockFlag.battery).size, 0)

		-- A building whose index is another's, or past the end, is looked for.
		local walls = {}
		for i = 1, 5 do
			walls[i] = put(Blocks.copperWall, i * 3, 9, team)
		end
		for _, index in { 0, 99 } do
			local wall = table.remove(walls, 3)
			wall.indexerBuildIndex, wall.indexerBuildTypeIndex = index, index
			wall.tile:setBlock(Blocks.air)
			for _, list in { data.buildings, data:getBuildings(Blocks.copperWall) } do
				assert.equal(list.size, #walls)
				for _, other in walls do
					assert.truthy(list:contains(other, true), `index {index}`)
				end
			end
		end
		-- One that is in neither list takes nothing else with it.
		local lost = table.remove(walls, 1)
		data.buildings:clear()
		data:getBuildings(Blocks.copperWall):clear()
		data.buildings:add(walls[1])
		data:getBuildings(Blocks.copperWall):add(walls[1])
		lost.tile:setBlock(Blocks.air)
		assert.equal(data.buildings.size, 1)
		assert.equal(data:getBuildings(Blocks.copperWall).size, 1)
	end,

	["a building that is damaged, healed and damaged again is in the list once"] = function()
		empty()
		local team = Team.get(1)
		local wall = put(Blocks.copperWall, 9, 9, team)
		for _, health in { 20, wall.maxHealth, 30 } do
			wall.health = health
			Vars.indexer:notifyHealthChanged(wall)
		end
		assert.equal(builds(Vars.indexer:getDamaged(team)), builds({ wall }))
		-- A team with nothing damaged has a list of its own, and keeps it.
		local fifth = Vars.indexer:getDamaged(Team.get(5))
		for id = 2, 7 do
			assert.equal(rawequal(Vars.indexer:getDamaged(Team.get(id)), fifth), id == 5, `team {id}`)
		end
	end,

	["a search keeps nothing of what it found"] = function()
		empty()
		local indexer = Vars.indexer
		local team = Team.get(1)
		for i = 1, 3 do
			put(Blocks.copperWall, i * 3, 9, team)
		end
		local function any(): boolean
			return true
		end
		local function searches(): { () -> () }
			local function none() end
			return {
				function()
					assert.truthy(indexer:eachBlock(team, 40, 72, 100, any, none))
				end,
				function()
					assert.truthy(indexer:eachBlock(team, Rect.new(0, 0, 300, 300), any, none))
				end,
				function()
					indexer:allBuildings(40, 72, 100, none)
				end,
			}
		end
		for i, search in searches() do
			search()
			assert.equal(indexer.breturnArray.size, 0, `search {i}`)
			assert.equal(next(indexer.breturnArray.items), nil, `search {i}: they'd be kept from being collected`)
		end
	end,

	["of two targets the one whose edge is nearer is found, and of two as near the first"] = function()
		empty()
		local indexer = Vars.indexer
		local function any(): boolean
			return true
		end
		local function same(): number
			return 1
		end
		local x, y = 20 * 8, 20 * 8
		-- 24 away and 4 to its edge, so 20; and 32 away and 12 to its edge, so 20.
		local one = put(Blocks.copperWall, 23, 20, Team.get(3))
		local large = put(Blocks.thoriumReactor, 16, 20, Team.get(4))
		assert.equal({ one.x - x, x - large.x, large:hitSize() }, { 24, 32, 24 })
		local function find(): any
			return indexer:findEnemyTile(Team.get(1), x, y, 100, same, any)
		end
		assert.equal(find(), one, "the first team's")
		-- A little nearer, though its middle is further: 22.6 away and 12 to its edge, to 16 and 4.
		large.tile:setBlock(Blocks.air)
		large = put(Blocks.thoriumReactor, 18, 18, Team.get(4))
		local near = put(Blocks.copperWall, 22, 20, Team.get(3))
		assert.equal(find(), large)
		near.tile:setBlock(Blocks.air)
		large.tile:setBlock(Blocks.air)

		-- And of one team's.
		put(Blocks.copperWall, 17, 20, Team.get(3))
		assert.equal(indexer:findTile(Team.get(3), x, y, 100, any), one)
		assert.equal(indexer:findTile(Team.get(3), x, y, 100, any, true), one)
	end,

	["an ore in the last quadrant is found, and a world's sizes are its own"] = function()
		empty()
		local indexer = Vars.indexer
		local copper = Vars.content:item("copper")
		assert.equal(indexer:findClosestOre(0, 0, copper), nil)
		Vars.world:tile(38, 39):setOverlay(Blocks.oreCopper)
		Events.fire(EventType.WorldLoadEvent.new())
		assert.equal({ indexer.quadWidth, indexer.quadHeight }, { 2, 2 })
		assert.equal(indexer:findClosestOre(0, 0, copper), Vars.world:tile(38, 39))

		local turret = put(Blocks.duo, 3, 3, Team.get(5))
		local data = turret.team:data()
		for _, tree in { data.buildingTree, data.turretTree } do
			local b = tree.bounds
			assert.equal({ b.x, b.y, b.width, b.height }, { 0, 0, 320, 320 })
		end
		assert.equal(data.buildingTree.tileSize, 8)
	end,

	["an enemy's building isn't found until its team has discovered it"] = function()
		pathworlds.load(worlds[1])
		pathworlds.loaded()
		local core = Vars.world:tile(5, 6).build
		local viewers = {}
		local function any(): boolean
			return true
		end
		local function find(): any
			return Vars.indexer:findEnemyTile(Team.get(2), core.x, core.y, 5, any)
		end
		assert.equal(find(), core)
		core.isDiscovered = function(_self: any, viewer: any): boolean
			table.insert(viewers, viewer)
			return false
		end
		assert.equal(find(), nil)
		assert.equal(viewers, { Team.get(2) })
	end,

	["the turret tree finds the turrets whose range's square covers a place, however deep they are"] = function()
		local rand = Rand.new(8)
		local tree = BlockIndexer.TurretQuadtree.new(Rect.new(0, 0, 4000, 4000))
		local turrets = {}
		for i = 1, 60 do
			local range = rand:randomInt(20, 300)
			local turret = {
				x = rand:randomInt(0, 4000),
				y = rand:randomInt(0, 4000),
				range = function(_self: any): number
					return range
				end,
			}
			turrets[i] = turret
			tree:insert(turret)
		end
		assert.equal(tree.leaf, false)
		local total = 0
		for _ = 1, 200 do
			local x, y = rand:randomInt(0, 4000), rand:randomInt(0, 4000)
			local found = Seq.new()
			tree:intersect(x, y, 1, 1, found)
			for i, turret in turrets do
				local range = turret:range()
				local covers = turret.x - range < x + 1
					and turret.x + range > x
					and turret.y - range < y + 1
					and turret.y + range > y
				assert.equal(found:contains(turret, true), covers, `turret {i} at {x}, {y}`)
				total += if covers then 1 else 0
			end
		end
		assert.truthy(total > 50)
	end,
})
