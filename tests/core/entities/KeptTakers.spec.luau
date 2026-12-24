--!strict
-- Rodustry: original file (GPL-3.0).
-- What a building keeps of which items its neighbors take and give (BuildingComp's itemsWanted) is never out of date: a world of
-- unloaders, gates and crafters whose neighbors come, go, are replaced, change their team, are loaded from a save and are patched
-- goes as one does that keeps nothing and asks acceptItem each time, as upstream does.
local assert = require("../../assert")
local keep = require("../../keep")
local Api = require("../../../src/api")
local BuildingComp: any = require("../../../src/core/entities/comp/BuildingComp")
local Groups: any = require("../../../src/core/gen/Groups")
local Team: any = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars")

-- What asks its neighbors, by method.
local ASKING = { "acceptItem", "getTileTarget", "updateTile", "dump" }

local function play(keeps: boolean): { string }
	local blocks: { any } = { { block = "core-shard", x = 40, y = 40, team = "sharded" } }
	local function place(block: string, x: number, y: number, rotation: number?)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded", rotation = rotation })
	end
	-- A container whose unloaders give to a turret, a crafter and two gates, with more turrets behind those.
	place("container", 10, 10)
	place("unloader", 12, 10)
	place("duo", 13, 10)
	place("unloader", 10, 12)
	place("silicon-smelter", 10, 14)
	place("unloader", 10, 9)
	place("overflow-gate", 10, 8)
	place("duo", 9, 8)
	place("router", 11, 8)
	place("conveyor", 10, 7, 3)
	place("unloader", 12, 11)
	place("underflow-gate", 13, 11)
	place("hail", 13, 12)
	place("vault", 15, 13)
	-- A crafter that dumps.
	place("graphite-press", 20, 20)
	place("duo", 22, 20)
	place("container", 20, 22)
	place("hail", 19, 20)
	-- One beside the core, which then holds what the core does.
	place("container", 42, 40)
	place("unloader", 44, 40)
	place("duo", 45, 40)
	local world = Api.createWorld({
		map = { width = 50, height = 50, blocks = blocks } :: any,
		mode = "sandbox",
		seed = 5,
	})
	local lines = {}
	local undo: { () -> () } = {}
	local wanted = BuildingComp.itemsWanted
	local seen: { [any]: boolean } = {}
	local function without()
		BuildingComp.itemsWanted = function(): (any, any)
			return false, false
		end
		for _, build in Groups.build do
			local class = getmetatable(build)
			if not seen[class] then
				seen[class] = true
				for _, name in ASKING do
					local method, own = class[name], rawget(class, name)
					class[name] = function(self: any, ...: any): ...any
						self.near = false
						return method(self, ...)
					end
					table.insert(undo, function()
						class[name] = own
					end)
				end
			end
		end
	end
	local patched: { () -> () } = {}
	local ok, err = pcall(function()
		local function at(x: number, y: number): any
			local build = Vars.world:build(x, y)
			assert.truthy(build, `nothing stands at {x}, {y}`)
			return build
		end
		local function set(name: string, x: number, y: number, rotation: number?)
			Vars.world:tile(x, y):setNet(Vars.content:block(name), Team.sharded, rotation or 0)
		end
		local function fill(build: any, name: string, amount: number)
			build.items:set(Vars.content:item(name), amount)
		end
		for tick = 1, 400 do
			if tick % 40 == 1 then
				for _, name in { "copper", "graphite", "sand", "coal", "silicon", "titanium" } do
					fill(at(10, 10), name, 40)
				end
				fill(at(20, 20), "coal", 10)
				fill(at(40, 40), "graphite", 500)
			end
			if tick == 40 then
				at(13, 10).tile:remove()
				at(22, 20).tile:remove()
			elseif tick == 60 then
				set("hail", 13, 10)
				set("ripple", 23, 20)
			elseif tick == 80 then
				-- in place of one that takes little, one that takes anything, and the other way round
				set("container", 8, 8)
				set("lancer", 23, 20)
				at(42, 40).tile:remove()
			elseif tick == 100 then
				at(11, 8).tile:remove()
				set("silicon-smelter", 12, 7)
				set("container", 42, 40)
			elseif tick == 130 then
				at(13, 12):changeTeam(Team.crux)
				at(13, 10):changeTeam(Team.crux)
				at(20, 22):changeTeam(Team.crux)
			elseif tick == 150 then
				at(13, 12):changeTeam(Team.sharded)
				at(13, 10):changeTeam(Team.sharded)
				at(20, 22):changeTeam(Team.sharded)
			elseif tick == 170 then
				-- those that keep go, and come back
				at(10, 9).tile:remove()
				at(13, 11).tile:remove()
			elseif tick == 180 then
				set("unloader", 10, 9)
				set("overflow-gate", 13, 11)
			elseif tick == 200 then
				at(10, 9):configured(nil, Vars.content:item("sand"))
			elseif tick == 210 then
				at(10, 9):configured(nil, nil)
			elseif tick == 220 then
				local saved = world:save()
				world:close()
				world = Api.loadWorld(saved, { seed = 5 })
			elseif tick == 260 then
				-- Patches, as DataPatcher ends one: a crafter that holds more and one that takes less, a turret that has other
				-- ammo, and one whose ammo is no more among what it consumes.
				local press, smelter = Vars.content:block("graphite-press"), Vars.content:block("silicon-smelter")
				local capacity, consumers = smelter.itemCapacity, table.clone(press.consumeBuilder.items)
				local hail, duo = Vars.content:block("hail"), Vars.content:block("duo")
				local graphite = Vars.content:item("graphite")
				local shell = hail.ammoTypes:get(graphite)
				local eats = table.clone(duo.consumeBuilder.items)
				table.insert(patched, function()
					smelter.itemCapacity = capacity
					press.consumeBuilder:clear():addAll(consumers)
					duo.consumeBuilder:clear():addAll(eats)
					hail.ammoTypes:remove(Vars.content:item("titanium"))
					hail.ammoTypes:put(graphite, shell)
				end)
				for _, name in { "graphite-press", "silicon-smelter", "hail", "duo" } do
					table.insert(patched, function()
						Vars.content:block(name):afterPatch()
					end)
				end
				smelter.itemCapacity = capacity + 20
				press.consumeBuilder:clear()
				duo.consumeBuilder:clear()
				hail.ammoTypes:remove(graphite)
				hail.ammoTypes:put(Vars.content:item("titanium"), shell)
				for i = 2, #patched do
					patched[i]()
				end
			elseif tick == 330 then
				for i = 1, #patched do
					patched[i]()
				end
				table.clear(patched)
			end
			-- so that there is room for more
			for _, build in Groups.build do
				if build.totalAmmo ~= nil and tick % 15 == 0 then
					build.ammo:clear()
					build.totalAmmo = 0
				end
			end
			if not keeps then
				without()
			end
			world:step()
			local line = { if tick % 10 == 0 then world:hash() else "" }
			for _, build in Groups.build do
				if build.items ~= nil or build.totalAmmo ~= nil then
					table.insert(
						line,
						`{build.block.name} {build.tile.x} {build.tile.y} {if build.items
							then build.items:total()
							else "-"} {build.totalAmmo or "-"} {build.cdump} {build.rotations or "-"}`
					)
				end
			end
			lines[tick] = table.concat(line, "\n")
		end
	end)
	for _, back in undo do
		back()
	end
	BuildingComp.itemsWanted = wanted
	for _, back in patched do
		back()
	end
	world:close()
	assert.truthy(ok, err)
	return lines
end

return keep({ Vars }, {
	["items go where they would if every neighbor was asked"] = function()
		local asked, kept = play(false), play(true)
		for tick, line in asked do
			assert.equal(kept[tick], line, `after {tick} ticks`)
		end
	end,
})
