--!strict
-- Rodustry: original file (GPL-3.0).
-- Angles (src/core/arc/math/Angles.luau) against what Arc's Angles answered (data/upstream/vectors/angles.json, from
-- tools/extract/Vectors.java), to the bit: what it returns, and every point it hands its consumers, in order.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local json = require("../../../../tools/json")
local Angles = require("../../../../src/core/arc/math/Angles")
local Core = require("../../../../src/core/arc/Core")
local Num = require("../../../../src/core/java/Num")
local Rand = require("../../../../src/core/arc/math/Rand")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/angles.json"))

-- Runs a function that hands points to a consumer, and returns them in one array, as the vectors hold them.
local function collect(run: ((...number) -> ()) -> ()): { number }
	local out = {}
	run(function(...: number)
		for _, v in { ... } do
			table.insert(out, v)
		end
	end)
	return out
end

-- Each method that takes a consumer, as one that returns the points: its arguments, then the consumer.
local function collecting(fn: (...any) -> ()): (...any) -> { number }
	return function(...: any): { number }
		local args = table.pack(...)
		return collect(function(cons)
			args[args.n + 1] = cons
			fn(table.unpack(args, 1, args.n + 1))
		end)
	end
end

local module = setmetatable({
	circleVectors = collecting(Angles.circleVectors),
	randVectors = collecting(Angles.randVectors),
	randLenVectors = collecting(Angles.randLenVectors),
	randLenVectorsParticle = collecting(Angles.randLenVectorsParticle),
}, { __index = Angles }) :: any

return {
	["every function gives Java's result, bit for bit"] = function()
		local failures, covered = calls.replay(module, vectors.calls)
		assert.equal(#failures, 0, calls.summary(failures))

		local missing = {}
		for name in Angles do
			if not covered[name] and name ~= "mouseAngle" then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Angles names the vectors never call")
	end,

	["random vectors are the same whether their seed is new, was asked before, or for fewer of them"] = function()
		local chance = Rand.new(11)
		local rand, rv = Rand.new(), Vec2.new()
		-- upstream's loops, which draw all anew
		local plain = {
			function(length: number, _angle: number, cons: any)
				rv:trns(rand:random(360), rand:random(length))
				cons(rv.x, rv.y)
			end,
			function(length: number, _angle: number, cons: any)
				rv:trns(rand:random(360), Num.f32(3 + rand:random(length)))
				cons(rv.x, rv.y)
			end,
			function(length: number, angle: number, cons: any)
				rv:trns(Num.f32(angle + rand:range(40)), rand:random(length))
				cons(rv.x, rv.y)
			end,
			function(length: number, angle: number, cons: any)
				rv:trns(Num.f32(angle + rand:range(40)), rand:random(length))
				local x = Num.f32(rv.x + rand:range(5))
				cons(x, Num.f32(rv.y + rand:range(5)))
			end,
			function(length: number, _angle: number, cons: any)
				local l = rand:nextFloat()
				rv:trns(rand:random(360), Num.f32(Num.f32(length * l) * 0.25))
				cons(rv.x, rv.y, Num.f32(0.25 * l), Num.f32(0.75 * l))
			end,
			function(length: number, angle: number, cons: any)
				rv:trns(Num.f32(angle + rand:range(40)), rand:random(Num.f32(length * 0.25)))
				cons(rv.x, rv.y, Num.f32(0.25 * rand:nextFloat()), 0)
			end,
		}
		local asked = {
			function(seed: number, amount: number, length: number, _angle: number, cons: any)
				Angles.randLenVectors(seed, amount, length, cons)
			end,
			function(seed: number, amount: number, length: number, _angle: number, cons: any)
				Angles.randLenVectors(seed, amount, 3, length, cons)
			end,
			function(seed: number, amount: number, length: number, angle: number, cons: any)
				Angles.randLenVectors(seed, amount, length, angle, 40, cons)
			end,
			function(seed: number, amount: number, length: number, angle: number, cons: any)
				Angles.randLenVectors(seed, amount, length, angle, 40, 5, cons)
			end,
			function(seed: number, amount: number, length: number, _angle: number, cons: any)
				Angles.randLenVectorsParticle(seed, 0.25, amount, length, cons)
			end,
			function(seed: number, amount: number, length: number, angle: number, cons: any)
				Angles.randLenVectorsParticle(seed, 0.25, amount, length, angle, 40, cons)
			end,
		}
		-- The seeds move on, as effects' ids do, over more of them than are kept, and each is asked some ten times.
		for round = 1, 20000 do
			local seed = round // 10 + chance:randomInt(0, 40)
			if chance:randomInt(0, 20) == 0 then
				seed = chance:randomInt(0, 2100)
			end
			local kind, amount = chance:randomInt(1, 6), chance:randomInt(0, 9)
			local length, angle = chance:random(50), chance:random(360)
			local expected, got = {}, {}
			rand:setSeed(seed)
			for _ = 1, amount do
				plain[kind](length, angle, function(...: number)
					table.insert(expected, { ... })
				end)
			end
			-- An amount below 0 is none, and half a vector isn't drawn, as Java's loops have it.
			local said = if amount == 0 then -chance:randomInt(0, 3) else amount + chance:randomInt(0, 1) / 2
			asked[kind](seed, said, length, angle, function(...: number)
				table.insert(got, { ... })
			end)
			assert.equal(#got, amount)
			for i, one in expected do
				for k, value in one do
					if got[i][k] ~= value then
						error(`round {round}, kind {kind}, seed {seed}: {got[i][k]} for {value}`)
					end
				end
			end
		end
	end,

	["mouseAngle is the angle to the mouse from a point's place on screen"] = function()
		-- tests/core/arc/Input.spec.luau holds it to Java's results
		local camera, input = Core.camera, Core.input
		Core.camera = {
			project = function(_: any, x: number, y: number)
				return { x = x + 10, y = y + 20 }
			end,
		}
		Core.input = {
			mouseX = function()
				return 11
			end,
			mouseY = function()
				return 30
			end,
		}
		local up, right = Angles.mouseAngle(1, 0), Angles.mouseAngle(0, 10)
		Core.camera, Core.input = camera, input
		assert.equal({ up, right }, { Angles.angle(11, 20, 11, 30), Angles.angle(10, 30, 11, 30) })
	end,
}
