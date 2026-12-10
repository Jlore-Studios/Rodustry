--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Interp (src/core/arc/math/Interp.luau). Arc has no test of its own for it, so: the values Arc's Interps gave
-- (data/upstream/vectors/interp.json, from tools/extract/Vectors.java), replayed against the port, each the same
-- float to the bit. Every named Interp runs over a in and around 0 to 1, and each class over a range of its
-- constructor's arguments. Then the constructors' errors.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local json = require("../../../../tools/json")
local Interp = require("../../../../src/core/arc/math/Interp")

local vectors = json.decode(fs.readFile("data/upstream/vectors/interp.json"))

-- Each class's calls name the class and pass its constructor's arguments, then a; apply names a named Interp.
local function class(name: string): (...any) -> number
	local new = (Interp :: any)[name].new
	return function(...)
		local args = table.pack(...)
		local interp = new(table.unpack(args, 1, args.n - 1))
		return interp(args[args.n])
	end
end

local module: { [string]: any } = setmetatable({
	apply = function(name: string, start: number, end_: number, a: number): number
		return Interp.apply((Interp :: any)[name], start, end_, a)
	end,
}, { __index = Interp }) :: any
for _, name in { "Pow", "PowIn", "PowOut", "Exp", "ExpIn", "ExpOut", "Elastic", "ElasticIn", "ElasticOut" } do
	module[name] = class(name)
end
for _, name in { "Swing", "SwingIn", "SwingOut", "Bounce", "BounceIn", "BounceOut" } do
	module[name] = class(name)
end
-- Bounce[] and its kin are the (widths, heights) constructors.
for _, name in { "Bounce", "BounceIn", "BounceOut" } do
	module[name .. "[]"] = class(name)
end

return {
	["every Interp gives Java's value"] = function()
		local failures, covered = calls.replay(module, vectors.calls)
		assert.equal(#failures, 0, calls.summary(failures))
		local missing = {}
		for name in Interp do
			if not covered[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Interp names the vectors never call")
	end,

	["each named Interp is a function, and the aliases are the same one"] = function()
		for name, value in Interp do
			assert.truthy(type(value) == "function" or type(value) == "table", name)
		end
		assert.truthy(Interp.fade == Interp.smoother and Interp.slowFast == Interp.pow2In)
		assert.truthy(Interp.fastSlow == Interp.pow2Out)
		assert.equal(
			Interp.apply(function(a: number): number
				return a * a
			end, 10, 20, 0.5),
			12.5
		)
	end,

	["Bounce's constructors refuse what Java's refuse"] = function()
		for _, bounce in { Interp.Bounce, Interp.BounceIn, Interp.BounceOut } do
			assert.errors(function()
				bounce.new(1)
			end, "bounces cannot be < 2 or > 5: 1")
			assert.errors(function()
				bounce.new(6)
			end, "bounces cannot be < 2 or > 5: 6")
			assert.errors(function()
				bounce.new({ 1, 2 }, { 1 })
			end, "Must be the same number of widths and heights.")
		end
	end,
}
