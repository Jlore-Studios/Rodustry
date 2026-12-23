--!strict
-- Rodustry: original file (GPL-3.0).
-- What a second reading of src/core/logic and src/core/ctype next to their Java found, against upstream's own answers
-- (tools/extract/VectorsProductionLogic.java, production-logic.json): the escapes and colors a program can hold, the rate
-- setrate gives a processor whose own rate a map's rules set below 1, what a world processor saves of its rate then, where the spawn instruction puts a unit, and
-- whether a mod's content starts unlocked.
local fs = require("@lune/fs")

local assert = require("../../assert")
local keep = require("../../keep")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local Core = require("../../../src/core/arc/Core")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local Groups: any = require("../../../src/core/gen/Groups")
local Item: any = require("../../../src/core/type/Item")
local json = require("../../../tools/json")
local LAssembler: any = require("../../../src/core/logic/LAssembler")
local LExecutor: any = require("../../../src/core/logic/LExecutor")
local LVar: any = require("../../../src/core/logic/LVar")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Reads = require("../../../src/core/arc/util/io/Reads")
local Settings = require("../../../src/core/arc/Settings")
local Team = require("../../../src/core/game/Team")
local Throwable = require("../../../src/core/java/Throwable")
local Writes = require("../../../src/core/arc/util/io/Writes")
local Vars: any = require("../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/production-logic.json"))

local scratch = buffer.create(8)

local function bits(x: number): string
	if x ~= x then
		return "7ff8000000000000"
	end
	buffer.writef64(scratch, 0, x)
	return string.format("%08x%08x", buffer.readu32(scratch, 4), buffer.readu32(scratch, 0))
end

local function double(text: string): number
	buffer.writeu32(scratch, 4, tonumber(string.sub(text, 1, 8), 16) :: number)
	buffer.writeu32(scratch, 0, tonumber(string.sub(text, 9), 16) :: number)
	return buffer.readf64(scratch, 0)
end

local function float(x: number): string
	buffer.writef32(scratch, 0, x)
	return string.format("%08x", buffer.readu32(scratch, 0))
end

local function num(value: number): any
	local v = LVar.new("v")
	v.numval = value
	return v
end

local function obj(value: any): any
	local v = LVar.new("v")
	v.isobj = true
	v.objval = value
	return v
end

local function hex(bytes: buffer): string
	return (string.gsub(buffer.tostring(bytes), ".", function(c)
		return string.format("%02x", string.byte(c))
	end))
end

local function withContent()
	Vars.init()
	Vars.headless = true
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.initWorld()
end

return keep({ Core, Vars, Mathf }, {
	["a string's escapes, and the errors of bad ones"] = function()
		assert.equal(#vectors.escapes, 18)
		for _, case in vectors.escapes do
			local ok, got = pcall(LAssembler.unescape, case[1])
			if case[3] == nil then
				assert.equal(ok, true, case[1])
				assert.equal(got, case[2], case[1])
			else
				assert.equal(ok, false, case[1])
				assert.equal(Throwable.of(got):toString(), case[3], case[1])
			end
		end
	end,

	["the errors of programs that can't be read"] = function()
		assert.equal(#vectors.broken, 5)
		for _, case in vectors.broken do
			local ok, thrown = pcall(LAssembler.read, case[1], false)
			assert.equal(ok, false, case[1])
			assert.equal(Throwable.of(thrown):toString(), case[2], case[1])
		end
	end,

	["a color's symbol, counted in Java's chars"] = function()
		assert.equal(#vectors.colors, 14)
		for _, case in vectors.colors do
			assert.equal(bits(LAssembler.new():parseDouble(case[1])), case[2], case[1])
		end
	end,

	["setrate on a processor whose own rate is below 1"] = function()
		assert.equal(#vectors.rates, 20)
		for _, case in vectors.rates do
			local build = { ipt = 0, block = { privileged = false, instructionsPerTick = case[1] } }
			local ipt = num(0)
			LExecutor.SetRateI.new(num(case[2])):run({ build = build, ipt = ipt })
			assert.equal(build.ipt, case[3], `{case[2]} of {case[1]}`)
			assert.equal(ipt.numval, case[3])
		end
	end,

	["a world processor's rate in a save, whatever the map's rules allow"] = function()
		withContent()
		local block = Vars.content:block("world-processor")
		assert.equal(#vectors.saved, 16)
		for _, case in vectors.saved do
			block.maxInstructionsPerTick = case[1]
			local build, read = block:newBuilding(), block:newBuilding()
			build.block, read.block = block, block
			build.ipt = case[2]
			local out = ByteArrayOutputStream.new()
			build:write(Writes.new(DataOutputStream.new(out)))
			local bytes = out:toByteArray()
			assert.equal(hex(bytes), case[3], `{case[2]} of {case[1]}`)
			read:read(Reads.new(DataInputStream.new(ByteArrayInputStream.new(bytes))), build:version())
			assert.equal(read.ipt, case[4], `{case[2]} of {case[1]}, read`)
		end
	end,

	["spawn puts a unit where Java does, to the bit"] = function()
		withContent()
		Vars.state.rules.disableUnitCap = true
		local dagger = Vars.content:unit("dagger")
		assert.equal(#vectors.spawns, 200)
		for i, case in vectors.spawns do
			Mathf.rand:setSeed(i - 1)
			local result = LVar.new("result")
			LExecutor.SpawnUnitI
				.new(obj(dagger), num(double(case[1])), num(double(case[2])), num(90), obj(Team.sharded), result, num(0))
				:run(nil)
			assert.equal({ float(result.objval.x), float(result.objval.y) }, { case[3], case[4] }, `spawn {i}`)
		end
		Groups.clear()
	end,

	["a mod's content is unlocked by the name it saves"] = function()
		Vars.init()
		for i, case in vectors.unlocked do
			Core.settings = Settings.new()
			for _, name in case[1] do
				Core.settings:put(name .. "-unlocked", true)
			end
			Vars.content:setCurrentMod({ name = "second-reading" })
			local item = Item.new(`thing{i - 1}`)
			Vars.content:setCurrentMod(nil)
			assert.equal({ item.name, item:isUnlocked() }, { case[2], case[3] }, `case {i}`)
		end
		assert.equal(#vectors.unlocked, 4)
	end,
})
