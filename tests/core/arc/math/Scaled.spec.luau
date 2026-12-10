--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's Scaled (src/core/arc/math/Scaled.luau). Arc has no test of its own for it, so: what its default methods gave on
-- a Scaled of each fin() (data/upstream/vectors/scaled.json, from tools/extract/Vectors.java), replayed against the
-- port, each the same float to the bit.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local json = require("../../../../tools/json")
local Interp = require("../../../../src/core/arc/math/Interp")
local Scaled = require("../../../../src/core/arc/math/Scaled")

local vectors = json.decode(fs.readFile("data/upstream/vectors/scaled.json"))

-- A Scaled whose fin() is f.
local function scaled(f: number): Scaled.Scaled
	return {
		fin = function(_self: any): number
			return f
		end,
	}
end

-- Each call's first argument is fin(); an Interp is named by its field.
local module: { [string]: any } = {}
for name, method in Scaled do
	module[name] = function(f: number, ...: any): number
		local args = table.pack(...)
		if name == "foutInterp" or name == "finInterp" then
			args[1] = (Interp :: any)[args[1]]
		end
		return (method :: any)(scaled(f), table.unpack(args, 1, args.n))
	end
end

return {
	["every default method gives Java's value"] = function()
		local failures, covered = calls.replay(module, vectors.calls)
		assert.equal(#failures, 0, calls.summary(failures))
		local missing = {}
		for name in Scaled do
			if not covered[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Scaled methods the vectors never call")
	end,
}
