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
