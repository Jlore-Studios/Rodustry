--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player sees of belts while things happen to them: they are placed, broken, turned, replaced, fed from the side, stopped and started, sent by
-- a server, and left standing as the view goes along (Idle.lower). Each picture of those that rest (BeltRest.luau) and of those in lists (BeltFlow.luau)
-- is held, to the bit, to that of belts of which nothing is worked out ahead: upstream's or, as that has none that stand still, belts woken before
-- each tick.
local assert = require("../../../../assert")
local keep = require("../../../../keep")
local Api = require("../../../../../src/api")
local BeltFlow: any = require("../../../../../src/core/world/blocks/distribution/BeltFlow")
local ByteArrayOutputStream = require("../../../../../src/core/java/ByteArrayOutputStream")
local Conveyor: any = require("../../../../../src/core/world/blocks/distribution/Conveyor")
local DataOutputStream = require("../../../../../src/core/java/DataOutputStream")
local Groups: any = require("../../../../../src/core/gen/Groups")
local Idle: any = require("../../../../../src/core/entities/Idle")
local IdleSync = require("../../../../../src/core/entities/IdleSync")
local LAccess: any = require("../../../../../src/core/logic/LAccess")
local Num = require("../../../../../src/core/java/Num")
local ReusableByteInStream: any = require("../../../../../src/core/arc/util/io/ReusableByteInStream")
local DataInputStream: any = require("../../../../../src/core/java/DataInputStream")
local Reads: any = require("../../../../../src/core/arc/util/io/Reads")
local Rand: any = require("../../../../../src/core/arc/math/Rand")
local Team: any = require("../../../../../src/core/game/Team")
local Time: any = require("../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../src/core/Vars")
local Writes = require("../../../../../src/core/arc/util/io/Writes")

local WIDTH, HEIGHT = 40, 20

-- Lines from left to right, one above the other: a plain one, one of two speeds that turns, one beside unloaders, and one through a sorter and
-- a gate, which others join from the side. Each has its source at x 2 and its end at x 34.
local function lines(): { any }
	local blocks: { any } = { { block = "core-shard", x = 37, y = 17, team = "sharded" } }
	local function put(block: string, x: number, y: number, rotation: number?)
		table.insert(blocks, { block = block, x = x, y = y, rotation = rotation or 0, team = "sharded" })
	end
	for _, y in { 2, 5, 9, 13 } do
		put("item-source", 2, y)
		put(if y == 13 then "router" else "item-void", 34, y)
	end
	for x = 3, 33 do
		put("titanium-conveyor", x, 2)
		put(if x < 18 then "conveyor" else "titanium-conveyor", x, 5)
		put(if x % 3 == 0 then "armored-conveyor" else "conveyor", x, 9)
		put(if x == 12 then "sorter" elseif x == 20 then "overflow-gate" else "conveyor", x, 13)
	end
	put("container", 10, 7)
	put("unloader", 12, 8)
	put("unloader", 9, 10)
	for _, x in { 7, 15, 27 } do
		put("item-source", x, 16)
		put("conveyor", x, 15, 3)
		put("titanium-conveyor", x, 14, 3)
	end
	return blocks
end

-- After so many ticks they have items to the end.
local WARM = 700

local ITEMS = { "copper", "lead", "sand", "coal" }

local opened: any = nil
local function open(blocks: { any }?): any
	opened = Api.createWorld({
		map = { width = WIDTH, height = HEIGHT, blocks = blocks or lines() } :: any,
		mode = "sandbox",
		seed = 5,
	})
	local at = 0
	for _, build in Groups.build do
		if build.block.name == "item-source" then
			at += 1
			build:configured(nil, Vars.content:item(ITEMS[at % #ITEMS + 1]))
		end
	end
	return opened
end

local function belts(): { any }
	local found = {}
	for x = 0, WIDTH - 1 do
		for y = 0, HEIGHT - 1 do
			local build = Vars.world:build(x, y)
			if build ~= nil and Conveyor.instanceOf(build.block) then
				table.insert(found, build)
			end
		end
	end
	return found
end

local function bits(value: any): string
	return if type(value) == "number" then tostring(Num.floatToIntBits(value)) else tostring(value)
end

-- What somebody does to one belt, and what that answers. Each looks at another part of it.
local DEEDS: { (build: any, rand: any) -> string } = {
	function(build)
		return `len {build.len}`
	end,
	function(build)
		local out = { `ys {build.len}` }
		for i = 1, build.len do
			table.insert(out, bits(build.ys[i]) .. bits(build.xs[i]) .. build.ids[i].name)
		end
		return table.concat(out, " ")
	end,
	function(build)
		return `mid {build.mid} minitem {bits(build.minitem)} heat {bits(build.clogHeat)} sleeps {bits(build.sleepTime)}`
	end,
	function(build)
		return `holds {build.items:total()} {build.items:get(Vars.content:item("sand"))} {build.items:first()}`
	end,
	function(build)
		return `senses {build:sense(LAccess.totalItems)} {bits(build:sense(LAccess.progress))}`
	end,
	function(build)
		local item = Vars.content:item("lead")
		return `accepts {build:acceptItem(Vars.world:build(build.tile.x - 1, build.tile.y) or build, item)} {build:acceptStack(
			item,
			3,
			nil
		)}`
	end,
	function(build, rand)
		return `loses {build:removeStack(Vars.content:item(ITEMS[rand:randomInt(3) + 1]), 1 + rand:randomInt(2))}`
	end,
	function(build)
		build:handleStack(Vars.content:item("coal"), build:acceptStack(Vars.content:item("coal"), 2, nil), nil)
		return "given"
	end,
	function(build)
		build:applyBoost(1.5, 25)
		return "faster"
	end,
	function(build)
		build:applySlowdown(0.5, 20)
		return "slower"
	end,
	function(build)
		-- one of another team takes nothing of this one, which knows it as its next all the same
		build:changeTeam(if build.team == Team.crux then Team.sharded else Team.crux)
		return "another team"
	end,
	function(build)
		build:control(LAccess.enabled, if build.enabled then 0 else 1)
		return "switched"
	end,
	function(build)
		-- as a unit's or a mod's code may, that goes by the fields
		Idle.wake(build)
		build.ys[1], build.xs[1] = 0.25, 0.5
		for side = 0, 3 do
			local other = build:nearby(side)
			if other ~= nil then
				Idle.wake(other)
			end
		end
		return "written to"
	end,
	function(build)
		local tile, block, rotation = build.tile, build.block, build.rotation
		tile:remove()
		tile:setBlock(block, Team.sharded, rotation)
		return "built anew"
	end,
	function(build)
		build.rotation = (build.rotation + 2) % 4
		build:updateProximity()
		return "turned"
	end,
	function(build, rand)
		-- a player builds a faster or a slower one over it, as the server sends it
		local tile, name = build.tile, if rand:randomInt(1) == 0 then "conveyor" else "titanium-conveyor"
		tile:setBlock(Vars.content:block(name), build.team, rand:randomInt(3))
		return `now {name}`
	end,
	function(build)
		-- one that comes from the side, or goes there
		local beside = Vars.world:tile(build.tile.x, build.tile.y + 1)
		if beside ~= nil and beside.build == nil then
			beside:setBlock(Vars.content:block("conveyor"), Team.sharded, 3)
			beside.build:handleStack(Vars.content:item("lead"), 3, nil)
		elseif beside ~= nil and Conveyor.instanceOf(beside.build.block) then
			beside:remove()
		end
		return "beside"
	end,
	function(build)
		local unit = { x = build.x + 2, y = build.y - 1, pushed = "" }
		function unit.impulse(self: any, x: number, y: number)
			self.pushed = bits(x) .. " " .. bits(y)
		end
		build:unitOn(unit)
		return `pushes {unit.pushed}`
	end,
}

-- What a server sends of a belt.
local function sent(build: any): buffer
	local stream = ByteArrayOutputStream.new()
	build:writeSync(Writes.new(DataOutputStream.new(stream)))
	return stream:toByteArray()
end

local function hear(build: any, bytes: buffer)
	local input = ReusableByteInStream.new()
	input:setBytes(bytes)
	IdleSync.read(build, Reads.new(DataInputStream.new(input)), build:version(), input, bytes)
end

-- Stands in for the renderer, which walls and menders tell when they change.
local RENDERER = { blocks = { recacheBuilding = function() end } }

-- Plays the lines with deeds, snapshots and, with `stands`, a view that goes along, and tells each picture. How many were drawn from the lists. `how` is
-- "upstream", "awake", "rests" or "lists".
local function play(how: string, seed: number, ticks: number, stands: boolean): ({ string }, number)
	local rand, told, there = Rand.new(seed), {}, 0
	local ConveyorBuild = Conveyor.ConveyorBuild
	local enter, drawHeld = BeltFlow.enter, ConveyorBuild.drawHeld
	local headless, renderer = Vars.headless, Vars.renderer
	local world: any = nil
	local ok, err = pcall(function()
		Idle.on = how ~= "upstream"
		if how ~= "lists" then
			BeltFlow.enter = function(): boolean
				return false
			end
		end
		local line = {}
		ConveyorBuild.drawHeld = function(self: any, heat: number, len: number, xs: vector, ys: vector, ...: any)
			local items: { any }, x, y = { ... }, { xs.x, xs.y, xs.z }, { ys.x, ys.y, ys.z }
			table.insert(line, `{self.tile.x},{self.tile.y} {bits(heat)} x{self.timeScale} {self.blendbits}`)
			for i = 1, len do
				table.insert(line, `{items[i].name} {bits(y[i])} {bits(x[i])}`)
			end
		end
		world = open()
		headless, renderer = Vars.headless, Vars.renderer
		world:step(WARM)
		local idle = Groups.build.idle
		if stands then
			Idle.limit(idle, true)
			for _, build in Groups.build do
				Idle.raise(idle, build)
			end
		end
		-- What the server sent, some of it late.
		local late: { any } = {}
		Time.setDeltaProvider(function(): number
			return if rand == nil then 1 else ({ 1, 1, 0.5, 2.1, 1.3 })[(#told % 5) + 1]
		end)
		for tick = 1, ticks do
			if tick % 5 == 0 then
				local all = belts()
				local build = all[rand:randomInt(#all - 1) + 1]
				local kind = rand:randomInt(#DEEDS + 5)
				Idle.settled(build)
				if kind < #DEEDS then
					table.insert(
						told,
						`tick {tick}, {build.tile.x},{build.tile.y}, {kind + 1}: {DEEDS[kind + 1](build, rand)}`
					)
				elseif kind < #DEEDS + 3 then
					table.insert(late, {
						x = build.tile.x,
						y = build.tile.y,
						build = build,
						rotation = build.rotation,
						team = build.team,
						bytes = sent(build),
					})
					local first = if #late > 6 then table.remove(late, 1) else nil
					local now = if first ~= nil then Vars.world:build(first.x, first.y) else nil
					-- what it sent before it was turned or built anew comes before that
					if
						first ~= nil
						and now == first.build
						and now.rotation == first.rotation
						and now.team == first.team
					then
						Idle.settled(now)
						hear(now, first.bytes)
						table.insert(told, `tick {tick}, {first.x},{first.y} was sent`)
					end
				elseif stands then
					-- The view goes along the lines: what it leaves stands still.
					local from = rand:randomInt(25)
					for _, one in all do
						-- it has moved up to now, as one that is drawn has
						Idle.settled(one)
						one:draw()
						if one.tile.x >= from and one.tile.x < from + 14 then
							Idle.raise(idle, one)
						else
							Idle.lower(idle, one)
						end
					end
					table.insert(told, `tick {tick}, sees {from}`)
				end
			end
			if how == "awake" then
				-- Nothing is worked out ahead: each that is live has its update in each tick.
				for _, one in belts() do
					if not Idle.stands(one) then
						Idle.wake(one)
						if one.belt ~= nil then
							one.belt = 0
						end
					end
				end
			end
			Vars.headless, Vars.renderer = false, RENDERER
			local fine, why = pcall(world.step, world)
			if fine and tick % 2 == 0 then
				fine, why = pcall(function()
					for _, build in belts() do
						there += if BeltFlow.within(build) then 1 else 0
						line = {}
						build:draw()
						table.insert(line, `heard {build:shouldAmbientSound()} hurt {build:damaged()}`)
						table.insert(
							told,
							`tick {tick}: {table.concat(line, " ")} {if stands and Idle.stands(build)
								then "stands"
								else "lives"}`
						)
					end
				end)
			end
			Vars.headless, Vars.renderer = headless, renderer
			assert.truthy(fine, why)
		end
	end)
	BeltFlow.enter, ConveyorBuild.drawHeld = enter, drawHeld
	Vars.headless, Vars.renderer = headless, renderer
	Idle.on = true
	if world ~= nil then
		world:close()
	end
	assert.truthy(ok, err)
	return told, there
end

local function same(hows: { string }, seed: number, ticks: number, stands: boolean)
	local all = play(hows[1], seed, ticks, stands)
	for at = 2, #hows do
		local some, there = play(hows[at], seed, ticks, stands)
		assert.truthy(if hows[at] == "lists" then there > 2000 else there == 0, `{there} drawn from the lists`)
		local deed = ""
		for i, was in all do
			if some[i] == was then
				deed = if string.find(was, "heard", 1, true) then deed else was
			else
				assert.equal(some[i], was, `{hows[at]}, world {seed}, after {deed}`)
			end
		end
	end
end

local tests: { [string]: () -> () } = {
	["with all in view they are upstream's"] = function()
		same({ "upstream", "rests", "lists" }, 1, 350, false)
	end,

	-- In these two an item ran into those of a belt that stood still, and one was lost.
	["with a view that goes along they are those that have each update, 104"] = function()
		same({ "awake", "rests", "lists" }, 104, 350, true)
	end,

	["with a view that goes along they are those that have each update, 109"] = function()
		same({ "awake", "rests", "lists" }, 109, 350, true)
	end,
}

for name, test in table.clone(tests) do
	tests[name] = function()
		local ok, err = pcall(test)
		if opened ~= nil and not opened:isClosed() then
			opened:close()
		end
		opened = nil
		assert.truthy(ok, err)
	end
end
return keep({ Idle, Vars, BeltFlow, Conveyor.ConveyorBuild, Time }, tests)
