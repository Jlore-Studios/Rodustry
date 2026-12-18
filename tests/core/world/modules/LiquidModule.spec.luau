--!strict
-- Rodustry: original file (GPL-3.0).
-- LiquidModule (src/core/world/modules/LiquidModule.luau): storage, the current liquid's rules, flow, and the
-- read/write pair saves use. Float amounts are held to Java's float results, to the bit.

local assert = require("../../../assert")
local DataInputStream = require("../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../src/core/java/DataOutputStream")
local LiquidModule = require("../../../../src/core/world/modules/LiquidModule")
local Liquids = require("../../../../src/core/content/Liquids")
local Reads = require("../../../../src/core/arc/util/io/Reads")
local ReusableByteInStream = require("../../../../src/core/arc/util/io/ReusableByteInStream")
local ReusableByteOutStream = require("../../../../src/core/arc/util/io/ReusableByteOutStream")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")
local Writes = require("../../../../src/core/arc/util/io/Writes")

local function build()
	Vars.init()
	Vars.content:createBaseContent()
end

local function stocked(): any
	build()
	local m = LiquidModule.new()
	m:add(Liquids.water, 10)
	m:add(Liquids.slag, 2.5)
	return m
end

-- A write into bytes, read back by a fresh module.
local function roundTrip(m: any, legacy: boolean?): any
	local out = ReusableByteOutStream.new()
	local w = Writes.new(DataOutputStream.new(out))
	m:write(w)
	local bytes = out:toByteArray()
	local instream = ReusableByteInStream.new()
	instream:setBytes(bytes)
	local back = LiquidModule.new()
	back:read(Reads.new(DataInputStream.new(instream)), legacy)
	return back
end

-- Bytes written by hand, the way a save holds them.
local function readBytes(legacy: boolean?, fill: (any) -> ()): any
	local out = ReusableByteOutStream.new()
	local w = Writes.new(DataOutputStream.new(out))
	fill(w)
	local bytes = out:toByteArray()
	local instream = ReusableByteInStream.new()
	instream:setBytes(bytes)
	local m = LiquidModule.new()
	m:read(Reads.new(DataInputStream.new(instream)), legacy)
	return m
end

return {
	["new is empty and the current liquid is the first"] = function()
		build()
		local m = LiquidModule.new()
		assert.equal(#m.liquids, Vars.content:liquids().size)
		assert.equal(m:current(), Liquids.water)
		assert.equal(m:currentAmount(), 0)
		assert.equal(m:get(Liquids.water), 0)
		assert.truthy(LiquidModule.instanceOf(m))
		assert.equal(LiquidModule.flowWindowSize, 6)
		assert.equal(LiquidModule.flowPollInterval, 10)
		assert.equal(LiquidModule.flowVisualRefreshInterval, 15)
	end,

	["add takes the current liquid, and amounts are floats"] = function()
		local m = stocked()
		assert.equal(m:get(Liquids.water), 10)
		assert.equal(m:get(Liquids.slag), 2.5)
		assert.equal(m:current(), Liquids.slag)
		assert.equal(m:currentAmount(), 2.5)

		-- Java's float arithmetic: 0.1f + 0.2f, stored after each add.
		local wet = LiquidModule.new()
		wet:add(Liquids.water, 0.1)
		assert.equal(wet:get(Liquids.water), 0.10000000149011612)
		wet:add(Liquids.water, 0.2)
		assert.equal(wet:get(Liquids.water), 0.30000001192092896)
	end,

	["remove clamps at empty, and a negative removal adds"] = function()
		local m = stocked()
		m:remove(Liquids.water, 4)
		assert.equal(m:get(Liquids.water), 6)
		assert.equal(m:current(), Liquids.water, "remove goes through add")
		m:remove(Liquids.water, 100)
		assert.equal(m:get(Liquids.water), 0)
		m:remove(Liquids.water, -2)
		assert.equal(m:get(Liquids.water), 2, "max(-amount, -held) is 2")
	end,

	["set takes the current liquid only at or past its amount, reset clears the rest"] = function()
		local m = stocked()
		m:set(Liquids.water, 2.5)
		assert.equal(m:current(), Liquids.water, "2.5 >= the current slag's 2.5")
		assert.equal(m:get(Liquids.water), 2.5)
		m:set(Liquids.oil, 2.25)
		assert.equal(m:current(), Liquids.water, "2.25 < 2.5 keeps the current")
		assert.equal(m:get(Liquids.oil), 2.25)

		m:reset(Liquids.oil, 7)
		assert.equal(m:current(), Liquids.oil)
		assert.equal(m:get(Liquids.oil), 7)
		assert.equal(m:get(Liquids.water), 0)
		assert.equal(m:get(Liquids.slag), 0)

		m:clear()
		assert.equal(m:get(Liquids.oil), 0)
		assert.equal(m:current(), Liquids.oil, "clear leaves the current liquid")
	end,

	["each and sum visit only what is held"] = function()
		local m = stocked()
		m:add(Liquids.oil, -1)

		local seen = {}
		m:each(function(liquid: any, amount: number)
			seen[liquid.name] = amount
		end)
		assert.equal(seen, { water = 10, slag = 2.5 })

		assert.equal(
			m:sum(function(_liquid: any, amount: number)
				return amount * 2
			end),
			25
		)
		assert.equal(
			m:sum(function(_liquid: any, _amount: number)
				return 1
			end),
			2,
			"one a held liquid"
		)
	end,

	["checkArrayCapacity grows, shrinks and stops the flow"] = function()
		local m = stocked()
		m:checkArrayCapacity(30)
		assert.equal(#m.liquids, 30)
		assert.equal(m:get(Liquids.water), 10)
		m:checkArrayCapacity(2)
		assert.equal(#m.liquids, 2)
		assert.equal(m:get(Liquids.water), 10)
		m:stopFlow()
		assert.equal(m:getFlowRate(Liquids.water), -1)
		assert.equal(m:hasFlowLiquid(Liquids.water), false)
	end,

	["flow rates run per second once the window fills"] = function()
		build()
		local oldTime = Time.time
		Time.time = 0
		local ok, err = pcall(function()
			local m = LiquidModule.new()
			local water = Liquids.water
			m:updateFlow()
			assert.equal(m.flow, nil)

			m:add(water, 5)
			Time.time = 10
			m:updateFlow()
			assert.truthy(m.flow ~= nil)
			assert.equal(m:getFlowRate(water), -60)

			m:add(water, 30)
			m:handleFlow(water, -3) -- only what is positive counts
			Time.time = 20
			m:updateFlow()
			assert.equal(m:hasFlowLiquid(water), true)
			assert.equal(m:getFlowRate(water), -60)

			for t = 30, 120, 10 do
				Time.time = t
				m:add(water, 30)
				m:updateFlow()
			end

			Time.time = 220
			m:add(water, 30)
			m:updateFlow()
			-- A full window of 30s: 30 a poll is 3 a tick displayed, 180 a second.
			assert.equal(m:getFlowRate(water), 180)

			m:stopFlow()
			assert.equal(m:getFlowRate(water), -1)
			assert.equal(m:hasFlowLiquid(water), false)
		end)
		Time.time = oldTime
		if not ok then
			error(err, 0)
		end
	end,

	["write and read round-trip, picking the fuller liquid as current"] = function()
		local m = stocked()
		local back: any = roundTrip(m)
		assert.equal(back:get(Liquids.water), 10)
		assert.equal(back:get(Liquids.slag), 2.5)
		assert.equal(back:current(), Liquids.water, "water's 10 is read before slag's 2.5 and stays ahead")

		-- The legacy form: byte counts and ids, float amounts.
		local legacy: any = readBytes(true, function(w: any)
			w:b(2)
			w:b(Liquids.slag.id)
			w:f(5)
			w:b(Liquids.water.id)
			w:f(9)
		end)
		assert.equal(legacy:get(Liquids.slag), 5)
		assert.equal(legacy:get(Liquids.water), 9)
		assert.equal(legacy:current(), Liquids.water, "9 passes the standing current's 5")

		-- Equal amounts never take the current liquid over: the comparison is a strict one, made after the slot
		-- is filled.
		local tied: any = readBytes(nil, function(w: any)
			w:s(2)
			w:s(Liquids.water.id)
			w:f(5)
			w:s(Liquids.slag.id)
			w:f(5)
		end)
		assert.equal(tied:current(), Liquids.water, "5 does not pass the standing 5")

		-- An unknown id is skipped, its amount still read.
		local skipped: any = readBytes(nil, function(w: any)
			w:s(2)
			w:s(999)
			w:f(4)
			w:s(Liquids.water.id)
			w:f(3)
		end)
		assert.equal(skipped:get(Liquids.water), 3)
		assert.equal(skipped:current(), Liquids.water)

		m:clear()
		local cleared: any = roundTrip(m)
		assert.equal(cleared:get(Liquids.water), 0)
		assert.equal(cleared:current(), Liquids.water)
	end,
}
