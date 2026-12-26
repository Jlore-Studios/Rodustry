--!strict
-- Rodustry: original file (GPL-3.0).
-- A server's block snapshots and a client's buildings that rest (src/core/entities/IdleSync.luau): bytes that say nothing new
-- wake nobody, whatever else they say is read, and what waits for the building hears of it.
local Api = require("../../../src/api")
local ByteArrayOutputStream: any = require("../../../src/core/java/ByteArrayOutputStream")
local DataInputStream: any = require("../../../src/core/java/DataInputStream")
local DataOutputStream: any = require("../../../src/core/java/DataOutputStream")
local Idle: any = require("../../../src/core/entities/Idle")
local IdleSync = require("../../../src/core/entities/IdleSync")
local Num = require("../../../src/core/java/Num")
local Reads: any = require("../../../src/core/arc/util/io/Reads")
local ReusableByteInStream: any = require("../../../src/core/arc/util/io/ReusableByteInStream")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local Writes: any = require("../../../src/core/arc/util/io/Writes")
local assert = require("../../assert")
local keep = require("../../keep")

-- What a server sends of a building as it is now.
local function sent(build: any): buffer
	local stream = ByteArrayOutputStream.new()
	build:writeSync(Writes.new(DataOutputStream.new(stream)))
	return stream:toByteArray()
end

-- Has a building read a snapshot in which it stands between others. Whether it was read, and not passed over.
local function get(build: any, bytes: buffer): boolean
	local size = buffer.len(bytes)
	local data = buffer.create(size + 11)
	buffer.fill(data, 0, 7)
	buffer.copy(data, 5, bytes)
	local input = ReusableByteInStream.new()
	input:setBytes(data)
	input:skip(5)
	local read, readSync = false, build.readSync
	build.readSync = function(...: any)
		read = true
		readSync(...)
	end
	IdleSync.read(build, Reads.new(DataInputStream.new(input)), build:version(), input, data)
	build.readSync = nil
	assert.equal(input:position(), 5 + size)
	return read
end

local f32 = Num.f32

-- A container, a turret, and an unloader that waits for both. And a mender with little power, and a mixer beside a tank.
local function base(run: (step: (ticks: number) -> (), at: (x: number, y: number) -> any) -> ())
	keep({ Idle, Time, Vars }, {
		run = function()
			Idle.on = true
			local world = Api.createWorld({
				map = {
					width = 40,
					height = 40,
					blocks = {
						{ block = "core-shard", x = 30, y = 30, team = "sharded" },
						{ block = "container", x = 5, y = 5, team = "sharded" },
						{ block = "unloader", x = 7, y = 5, team = "sharded" },
						{ block = "duo", x = 8, y = 5, team = "sharded" },
						{ block = "mender", x = 15, y = 15, team = "sharded" },
						{ block = "solar-panel", x = 15, y = 18, team = "sharded" },
						{ block = "power-node", x = 13, y = 17, team = "sharded" },
						{ block = "cryofluid-mixer", x = 10, y = 25, team = "sharded" },
						{ block = "liquid-tank", x = 13, y = 25, team = "sharded" },
					},
				} :: any,
				mode = "survival",
				seed = 1,
			})
			local ok, err = pcall(run, function(ticks: number)
				world:step(ticks)
			end, function(x: number, y: number): any
				return Vars.world:build(x, y)
			end)
			world:close()
			assert.truthy(ok, err)
		end,
	}).run()
end

-- Three belts in line, as a client has them, whose belts are in no flow.
local function belts(rests: boolean, run: (step: (ticks: number) -> (), at: (x: number, y: number) -> any) -> ())
	keep({ Idle, Time, Vars }, {
		run = function()
			Idle.on = rests
			local blocks: { any } = { { block = "core-shard", x = 30, y = 30, team = "sharded" } }
			for x = 5, 7 do
				table.insert(blocks, { block = "conveyor", x = x, y = 5, rotation = 0, team = "sharded" })
			end
			-- As many others that the net under a forgotten wake (Idle's tidy) doesn't come round to these within some ticks.
			for i = 0, 119 do
				table.insert(
					blocks,
					{ block = "conveyor", x = 2 + i % 24, y = 10 + i // 24, rotation = 0, team = "sharded" }
				)
			end
			local world = Api.createWorld(
				{ map = { width = 40, height = 40, blocks = blocks }, mode = "survival", seed = 1 } :: any
			)
			local headless = Vars.headless
			Vars.headless = false
			local ok, err = pcall(run, function(ticks: number)
				world:step(ticks)
			end, function(x: number, y: number): any
				return Vars.world:build(x, y)
			end)
			Vars.headless = headless
			world:close()
			assert.truthy(ok, err)
		end,
	}).run()
end

return {
	["bytes that say nothing new wake nobody, and are passed over from then on"] = function()
		base(function(step, at)
			local container, unloader, duo = at(5, 5), at(7, 5), at(8, 5)
			container.items:add(Vars.content:item("graphite"), 40)
			step(400)
			for _, build in { container, duo } do
				local bytes = sent(build)
				assert.truthy(Idle.rests(duo) and Idle.rests(unloader))
				assert.truthy(get(build, bytes), "the first is read")
				assert.truthy(Idle.rests(duo) and Idle.rests(unloader), "and wakes nobody")
				-- nobody would tell of the container, which has no updates
				assert.equal(get(build, bytes), build == container)
				step(60)
				assert.equal(get(build, bytes), build == container)
				assert.truthy(Idle.rests(duo) and Idle.rests(unloader))
			end
		end)
	end,

	["other bytes are read, and wake it and what waits for it"] = function()
		base(function(step, at)
			local container, unloader, duo = at(5, 5), at(7, 5), at(8, 5)
			local graphite = Vars.content:item("graphite")
			container.items:add(graphite, 40)
			step(400)
			local bytes, total = sent(container), container.items:total()
			for _ = 1, 3 do
				get(container, bytes)
				step(60)
			end
			-- the server's lost some
			container.items:remove(graphite, 5)
			local fewer = sent(container)
			container.items:add(graphite, 5)
			step(60)
			assert.truthy(Idle.rests(unloader))
			assert.truthy(get(container, fewer))
			assert.equal(container.items:total(), total - 5)
			assert.equal(Idle.rests(unloader), false)
			step(200)
			local full = sent(duo)
			for _ = 1, 3 do
				get(duo, full)
				step(60)
			end
			assert.equal(get(duo, full), false)
			-- one that shot since, for which it is awake, and rests again, reads the same bytes
			local ammo = duo.totalAmmo
			Idle.wake(duo)
			duo:useAmmo()
			container.items:clear()
			step(200)
			assert.truthy(Idle.rests(duo) and duo.totalAmmo < ammo)
			assert.truthy(get(duo, full))
			assert.equal(duo.totalAmmo, ammo)
		end)
	end,

	["one byte that differs is seen, before its boost and after it"] = function()
		base(function(step, at)
			local container, duo = at(5, 5), at(8, 5)
			container.items:add(Vars.content:item("graphite"), 40)
			step(400)
			duo:applyBoost(1.5, 400)
			step(20)
			Idle.settled(duo)
			local bytes = sent(duo)
			local health, amount = duo.health, duo.ammo:peek().amount
			duo.health -= 10
			local hurt = sent(duo)
			duo.health = health
			duo.ammo:peek().amount -= 3
			local shot = sent(duo)
			duo.ammo:peek().amount = amount
			for _, other in { hurt, shot } do
				for _ = 1, 3 do
					get(duo, bytes)
					step(60)
				end
				assert.truthy(Idle.rests(duo))
				assert.equal(get(duo, bytes), false)
				assert.truthy(get(duo, other), "other bytes are read")
				assert.equal(Idle.rests(duo), false)
			end
			assert.equal(duo.health, health)
			assert.equal(duo.ammo:peek().amount, amount - 3)
		end)
	end,

	["how long its boost lasts is taken over, and wakes it only when that is over"] = function()
		base(function(step, at)
			local container, duo = at(5, 5), at(8, 5)
			container.items:add(Vars.content:item("graphite"), 40)
			step(400)
			duo:applyBoost(1.5, 200)
			step(20)
			assert.truthy(Idle.rests(duo))
			-- the server's is boosted anew all the time
			Idle.settled(duo)
			local left = duo.timeScaleDuration
			duo.timeScaleDuration = 150
			local first = sent(duo)
			duo.timeScaleDuration = 90
			local second = sent(duo)
			duo.timeScaleDuration = left
			assert.truthy(get(duo, first), "the first is read")
			assert.equal(duo.timeScaleDuration, 150)
			assert.truthy(Idle.rests(duo))
			step(10)
			assert.equal(get(duo, second), false)
			assert.equal(duo.timeScaleDuration, 90)
			assert.truthy(Idle.rests(duo))
			step(80)
			Idle.settled(duo)
			assert.equal(duo.timeScale, 1.5)
			step(12)
			Idle.settled(duo)
			assert.equal(duo.timeScale, 1)
			-- one whose time is up on the server is boosted no more
			duo:applyBoost(1.5, 200)
			step(20)
			assert.truthy(Idle.rests(duo))
			duo.timeScaleDuration = 0
			local over = sent(duo)
			duo.timeScaleDuration = 100
			get(duo, over)
			step(2)
			assert.equal(duo.timeScale, 1)
		end)
	end,

	["one whose boost is over on the server only is read, and not remembered by bytes that are shorter than its own"] = function()
		base(function(step, at)
			for _, place in { { 8, 5 }, { 10, 25 } } do
				local build = at(place[1], place[2])
				step(200)
				build:applyBoost(1.5, 600)
				step(20)
				-- a server's, that has all as this one has but the boost
				Idle.settled(build)
				local scale, left = build.timeScale, build.timeScaleDuration
				assert.equal(scale, 1.5)
				build.timeScale = 1
				local bytes = sent(build)
				build.timeScale = scale
				assert.equal(buffer.len(sent(build)), buffer.len(bytes) + 8)
				assert.truthy(Idle.rests(build), build.block.name)
				for _ = 1, 3 do
					assert.truthy(get(build, bytes), "it is read each time")
					assert.truthy(Idle.rests(build), "and wakes nobody")
					-- as Java's, which keeps what the bytes don't have
					assert.equal({ build.timeScale, build.timeScaleDuration }, { scale, left })
				end
				-- with a boost in them they are known as ever
				local boosted = sent(build)
				assert.truthy(get(build, boosted))
				assert.equal(get(build, boosted), false)
				assert.truthy(get(build, bytes))
				assert.truthy(get(build, boosted))
			end
		end)
	end,

	["the same bytes are read again by one that changed since"] = function()
		base(function(step, at)
			local container, unloader = at(5, 5), at(7, 5)
			local graphite = Vars.content:item("graphite")
			container.items:add(graphite, 40)
			step(400)
			local bytes, total = sent(container), container.items:total()
			for _ = 1, 3 do
				get(container, bytes)
				step(60)
			end
			assert.truthy(Idle.rests(unloader))
			-- it changed here and not on the server, and rests again
			container.items:add(graphite, 7)
			step(200)
			assert.truthy(Idle.rests(unloader))
			assert.truthy(get(container, bytes))
			assert.equal(container.items:total(), total)
			assert.equal(Idle.rests(unloader), false, "what waits for it hears that it was put right")
		end)
	end,

	["one that rests keeps its efficiency, of which a snapshot has a byte"] = function()
		base(function(step, at)
			-- a third of the power that it needs
			local mender, node = at(15, 15), at(13, 17)
			node:configured(nil, mender:pos())
			node:configured(nil, at(15, 18):pos())
			step(900)
			local kept = 0
			for _ = 1, 8 do
				local bytes, efficiency = sent(mender), mender.efficiency
				assert.truthy(efficiency > 0.3 and efficiency < 0.4, `{efficiency}`)
				get(mender, bytes)
				step(20)
				if Idle.rests(mender) then
					get(mender, bytes)
					if Idle.rests(mender) then
						kept += 1
						assert.equal(mender.efficiency, efficiency)
					end
				end
				step(20)
			end
			assert.truthy(kept > 3, `{kept}`)
		end)
	end,

	["a mixer pours again after a snapshot that says nothing new, since its current liquid isn't in it"] = function()
		base(function(step, at)
			local mixer, tank = at(10, 25), at(13, 25)
			local water, cryofluid = Vars.content:liquid("water"), Vars.content:liquid("cryofluid")
			local most, room = tank.block.liquidCapacity, mixer.block.liquidCapacity
			-- Just so much less full than the mixer that what is poured is lost in both numbers.
			local held, there = f32(35.999), 0
			repeat
				held = f32(held - f32(0.00001))
				there = f32(f32(held / room) * most - f32(0.0001))
				local flow = f32(f32(f32(f32(held / room) - f32(there / most)) * room) / 2)
			until flow > 0 and f32(held - flow) == held and f32(there + flow) == there
			tank.liquids:set(cryofluid, there)
			mixer.liquids:set(cryofluid, held)
			mixer.liquids:set(water, room)
			step(400)
			assert.truthy(Idle.rests(mixer))
			assert.equal(mixer.liquids:get(cryofluid), held, "nothing shows what is poured")
			assert.equal(mixer.liquids:current().name, "cryofluid")
			for _ = 1, 3 do
				get(mixer, sent(mixer))
				-- as in Java, until it has had an update
				step(1)
				assert.equal(mixer.liquids:current().name, "cryofluid")
				step(60)
				assert.truthy(Idle.rests(mixer))
			end
		end)
	end,

	["a belt that reads that its item is at its end keeps it until its update, so that there is one of it whichever of two is read first"] = function()
		local function played(rests: boolean): { any }
			local out = {}
			belts(rests, function(step, at)
				local lead = Vars.content:item("lead")
				local first, second, last = at(5, 5), at(6, 5), at(7, 5)
				last:handleStack(lead, 3, nil)
				second:handleStack(lead, 1, nil)
				step(200)
				assert.equal(last.len, 3)
				assert.equal(Idle.rests(second), rests)
				-- the server's has one at its end
				first:handleStack(lead, 1, nil)
				first.ys[1] = 1
				local bytes = sent(first)
				first:removeStack(lead, 1)
				step(20)
				get(first, bytes)
				assert.equal({ first.len, second.len }, { 1, 1 })
				for _ = 1, 40 do
					step(1)
					Idle.settled(second)
					table.insert(out, table.concat(second.ys, " ", 1, second.len))
				end
				assert.equal({ first.len, second.len }, { 0, 2 })
			end)
			return out
		end
		assert.equal(played(true), played(false))
	end,

	["a belt whose items go on hears that the next one has read that it is full"] = function()
		local function played(rests: boolean): { any }
			local out = {}
			belts(rests, function(step, at)
				local lead = Vars.content:item("lead")
				local first, second, last = at(5, 5), at(6, 5), at(7, 5)
				last:handleStack(lead, 3, nil)
				second:handleStack(lead, 3, nil)
				step(200)
				local bytes = sent(second)
				second:removeStack(lead, 3)
				step(5)
				first:handleStack(lead, 2, nil)
				first.ys[2] = 0.45
				step(3)
				assert.equal(Idle.rests(first), rests)
				get(second, bytes)
				for _ = 1, 40 do
					step(1)
					Idle.settled(first)
					table.insert(out, table.concat(first.ys, " ", 1, first.len))
				end
			end)
			return out
		end
		assert.equal(played(true), played(false))
	end,
}
