--!strict
-- Rodustry: original file (GPL-3.0).
-- A save that is written beside the game (SaveAhead) is of one tick, the one in which its writing ends: to the byte what is written of that tick in
-- one go. Here the game goes on in every rest that the writing takes, and buildings are hurt, killed, put, replaced, turned off, set anew, filled,
-- emptied and linked, units come and fight, build, carry and take, belts and crafters work, and each of that at another place of the map in each rest. With the
-- map as it is kept and without, so that nothing that is kept can be older than the rest either.
local BuildingComp: any = require("../../../src/core/entities/comp/BuildingComp")
local BuildPlan: any = require("../../../src/core/entities/units/BuildPlan")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local Call: any = require("../../../src/core/gen/Call")
local Core: any = require("../../../src/core/arc/Core")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local factory: any = require("../../../bench/scenarios/factory")
local Groups: any = require("../../../src/core/gen/Groups")
local Rand: any = require("../../../src/core/arc/math/Rand")
local SaveAhead = require("../../../src/core/io/SaveAhead")
local SaveIO: any = require("../../../src/core/io/SaveIO")
local stir = require("../../../tools/bases/stir")
local Team: any = require("../../../src/core/game/Team")
local Threads: any = require("../../../src/core/arc/util/Threads")
local Time: any = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local Writes = require("../../../src/core/arc/util/io/Writes")
local assert = require("../../assert")
local keep = require("../../keep")

-- A small one: every kind of hall, one core with its mines, and room for what furnish puts.
local base = factory.of({ about = "", width = 130, height = 160, cores = { 40 }, halls = 8, across = 2 })

-- A save says when it was made. No time passes here.
local function still(fn: () -> ()): () -> ()
	return function()
		local millis = Time.millis
		local now = millis()
		Time.millis = function(): number
			return now
		end
		local ok, err = pcall(fn)
		Time.millis = millis
		if not ok then
			error(err, 0)
		end
	end
end

local function item(name: string): any
	return Vars.content:item(name)
end

local function put(name: string, x: number, y: number, team: any?, rotation: number?): any
	Vars.world:tile(x, y):setNet(Vars.content:block(name), team or Team.sharded, rotation or 0)
	return Vars.world:build(x, y)
end

-- By the factory's lines: what a fight, a grid of nodes, storages and whatever makes or holds units and buildings has. All of it from (x, y) on.
local function furnish(x: number, y: number)
	for i = 0, 5 do
		put("duo", x + i * 2, y):handleStack(item("graphite"), 12, nil)
		put("mender", x + i * 2, y + 2)
		put("copper-wall", x + i * 2, y + 1)
		put("power-node", x + i * 4, y + 4)
		put("battery", x + i * 4 + 1, y + 4)
		put("combustion-generator", x + i * 4 + 2, y + 4).items:add(item("coal"), 3)
	end
	put("vault", x + 30, y + 2).items:set(item("lead"), 500)
	put("unloader", x + 32, y + 2):configure(item("lead"))
	for i = 0, 8 do
		put("titanium-conveyor", x + 33 + i, y + 2)
	end
	put("container", x + 43, y + 2)
	put("ground-factory", x + 30, y + 8)
	put("payload-conveyor", x + 34, y + 8)
	put("launch-pad", x + 40, y + 8)
	put("micro-processor", x + 44, y + 8)
	put("mechanical-pump", x + 46, y + 8)
	put("liquid-router", x + 47, y + 8)
	put("force-projector", x + 26, y + 8)
	for _, name in { "poly", "mega", "dagger" } do
		Vars.content:unit(name):spawn(Team.sharded, (x + 20) * 8, (y + 8) * 8)
	end
end

local function unitOf(name: string): any
	for _, unit in Groups.unit do
		if unit.type.name == name and unit.team == Team.sharded and not unit.dead then
			return unit
		end
	end
	return nil
end

-- What happens to those, on top of what stir does to the whole base, once in each rest.
local function trade(rand: any, x: number, y: number, beat: number)
	local nodes = {}
	for i = 0, 5 do
		nodes[i] = Vars.world:build(x + i * 4, y + 4)
	end
	local core, vault = Team.sharded:core(), Vars.world:build(x + 30, y + 2)
	local processor = Vars.world:build(x + 44, y + 8)
	if processor ~= nil and processor.block.name == "micro-processor" then
		-- What it runs is made small as it is written, which may rest, too.
		processor:updateCode(string.rep(`set a{beat} {beat}\nop add b b a\n`, 450))
	end
	local kind = beat % 9
	if kind == 0 then
		local from, to = nodes[rand:randomInt(5)], nodes[rand:randomInt(5)]
		if from ~= nil and to ~= nil and from ~= to and from.block.name == "power-node" then
			from:configure(to:pos())
		end
	elseif kind == 1 and vault ~= nil and vault.items ~= nil then
		local amount = math.min(vault.items:get(item("lead")), 7)
		vault.items:remove(item("lead"), amount)
		core.items:add(item("lead"), amount)
	elseif kind == 2 then
		local poly = unitOf("poly")
		if poly ~= nil then
			local bx, by = x + rand:randomInt(20), y + 10 + rand:randomInt(3)
			poly:addBuild(BuildPlan.new(bx, by, 0, Vars.content:block("copper-wall")))
			poly.updateBuilding = true
		end
	elseif kind == 3 then
		local mega = unitOf("mega")
		if mega ~= nil then
			local wall = Vars.world:build(x + rand:randomInt(5) * 2, y + 1)
			if mega:hasPayload() then
				mega:dropLastPayload()
			elseif wall ~= nil and mega:canPickup(wall) then
				mega:pickup(wall)
			end
		end
	elseif kind == 4 then
		local poly = unitOf("poly")
		if poly ~= nil and core.items:get(item("lead")) > 0 then
			Call.takeItems(core, item("lead"), 1, poly)
			Call.transferItemTo(poly, item("lead"), 1, poly.x, poly.y, Vars.world:build(x + 43, y + 2) or core)
		end
	elseif kind == 5 then
		local wall = Vars.world:tile(x + rand:randomInt(5) * 2, y + 1)
		wall:setNet(Vars.content:block("titanium-wall"), Team.sharded, 0)
	elseif kind == 6 then
		Vars.content:unit("flare"):spawn(Team.crux, (x + 8) * 8, (y + 4) * 8)
	elseif kind == 7 then
		local press = Vars.world:build(x + rand:randomInt(5) * 2, y)
		if press ~= nil then
			press:damage(3)
		end
	else
		Vars.world:tile(x + rand:randomInt(20), y + 14):setNet(Vars.content:block("router"), Team.sharded, 0)
	end
end

-- Runs what rests in a thread of its own, as a place's server does (roblox/server/Game), and the game goes on each time that it does. Returns what it
-- gives, and how often it rested.
local function beside(run: () -> any, go: () -> ()): (any, number)
	local result: any, rests = nil, 0
	local thread = coroutine.create(function()
		result = run()
	end)
	return Threads.restingBy(function()
		-- The game rests, too, where a place may show something meanwhile.
		if coroutine.running() == thread then
			coroutine.yield()
		end
	end, function(): (any, number)
		while true do
			local ok, err = coroutine.resume(thread)
			if not ok then
				error(err, 0)
			elseif coroutine.status(thread) == "dead" then
				return result, rests
			end
			rests += 1
			go()
		end
	end)
end

-- Where in two saves the first difference is, for a message.
local function same(a: buffer, b: buffer, what: string)
	if buffer.tostring(a) == buffer.tostring(b) then
		return
	end
	local at, last = 0, math.min(buffer.len(a), buffer.len(b))
	local many = 0
	for i = 0, last - 1 do
		if buffer.readu8(a, i) ~= buffer.readu8(b, i) then
			at = if many == 0 then i else at
			many += 1
		end
	end
	error(`{what}: {buffer.len(a)} and {buffer.len(b)} bytes, {many} are others, the first at {at}`, 0)
end

-- What a building's bytes are by upstream's own way of writing it.
local function slowly(build: any): string
	local out = ByteArrayOutputStream.new()
	local writes = Writes.new(DataOutputStream.new(out))
	writes:b(build:version())
	build:writeAll(writes)
	return buffer.tostring(out:toByteArray())
end

local function quickly(build: any): string
	local out = ByteArrayOutputStream.new()
	BuildingComp.writeAllTo(build, Writes.new(DataOutputStream.new(out)), out)
	return buffer.tostring(out:toByteArray())
end

-- A world with all that, and what goes on in it: go() is one tick with it all.
local function busy(seed: number, run: (world: any, go: () -> ()) -> ())
	local world = base.start(seed)
	local ok, err = pcall(function()
		local x, y = 20, 118
		furnish(x, y)
		local rand, beat = Rand.new(seed), 0
		local act = stir(function(path: string): any
			return (require :: any)(`../../../{path}`)
		end, seed)
		local function go()
			beat += 1
			act(beat)
			trade(rand, x, y, beat)
			world:step(1)
		end
		for _ = 1, 40 do
			go()
		end
		-- Lune can't load a module in a thread of the spec's own.
		SaveIO.capture(SaveAhead.write())
		run(world, go)
	end)
	world:close()
	if not ok then
		error(err, 0)
	end
end

local SEEDS, SAVES = { 3, 11, 2412 }, 3

local tests: { [string]: () -> () } = {
	["how a building is written at once is how upstream writes it"] = still(function()
		busy(5, function(_, go)
			for _ = 1, 3 do
				for _ = 1, 20 do
					go()
				end
				for _, tile in Vars.world.tiles do
					local build = tile.build
					if build ~= nil and build.tile == tile then
						local quick = quickly(build)
						if quick ~= slowly(build) or quick ~= quickly(build) then
							error(`{build.block.name} at {tile.x}, {tile.y}`, 0)
						end
					end
				end
			end
		end)
	end),
}

-- World.capture, for a host that keeps the world itself: a file, not only what is in it.
tests["what a host has written in pieces is, to the byte, the file that save() gives in that tick"] = still(function()
	busy(29, function(world, go)
		for save = 1, 2 do
			local began = world:status().tick
			local finish, rests = beside(function(): () -> buffer
				return world:capture(true)
			end, go)
			assert.truthy(rests > 40, `{rests} rests`)
			local what = `save {save}, from tick {began} to {world:status().tick}`
			local whole, file = world:capture(), world:save()
			-- The world goes on, and what was taken is what it was.
			go()
			same(finish(), file, what)
			same(whole(), file, `{what}, written in one go`)
		end
	end)
end)

for _, seed in SEEDS do
	tests[`a save written in pieces is, to the byte, the one of its last tick (seed {seed})`] = still(function()
		busy(seed, function(world, go)
			for save = 1, SAVES do
				local began = world:status().tick
				local pieces, rests = beside(function(): buffer
					local options = SaveAhead.write()
					assert.truthy(options.ahead ~= nil, "it was written ahead")
					return SaveIO.capture(options)
				end, go)
				assert.truthy(rests > 40, `{rests} rests`)
				local what = `save {save}, from tick {began} to {world:status().tick}`
				same(pieces, SaveIO.capture(), what)
				-- And with nothing kept of the map from before.
				Vars.world.tiles.kept = nil
				same(pieces, SaveIO.capture(), `{what}, the map written anew`)
				go()
			end
		end)
	end)
end

return keep({ Core, Vars }, tests)
