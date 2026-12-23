--!strict
-- Rodustry: original file (GPL-3.0).
-- The order FlyingAI looks for targets in: its type's flags one by one, a null among them being the closest target. A
-- data patch can put a null anywhere or leave none (tests/core/mod/DataPatcher.spec.luau has the arrays from Java).
local assert = require("../../../assert")
local FlyingAI = require("../../../../src/core/ai/types/FlyingAI") :: any
local Vars = require("../../../../src/core/Vars") :: any

-- What a unit with these flags looks for, in order, until one is found, and what it then goes for.
local function look(flags: any, ground: boolean, found: string?): (string, any)
	local asked = {}
	local function try(name: string): any
		table.insert(asked, name)
		return if name == found then name else nil
	end
	-- Too far off to be shot at now.
	local core = {
		getX = function()
			return 1000
		end,
		getY = function()
			return 0
		end,
	}
	local ai = setmetatable({
		unit = { type = { targetFlags = flags } },
		targetFlagActive = function(_: any, _: number, _: number, flag: string): any
			return try(flag)
		end,
		targetFlag = function(): any
			return core
		end,
		target = function(): any
			return try("closest")
		end,
	}, FlyingAI)
	local state = Vars.state
	Vars.state = { rules = { randomWaveAI = false } }
	local ok, result = pcall(ai.findMainTarget, ai, 0, 0, 10, true, ground)
	Vars.state = state
	assert.truthy(ok, tostring(result))
	return table.concat(asked, " "), if result == core then "core" else result
end

local function check(flags: any, ground: boolean, found: string?, asked: string, target: string)
	local gotAsked, gotTarget = look(flags, ground, found)
	assert.equal(gotAsked, asked)
	assert.equal(gotTarget, target)
end

return {
	["a null is the closest target, where it stands"] = function()
		check({ [1] = "a", [2] = "b", n = 3 }, true, nil, "a b closest", "core")
		check({ [2] = "b", n = 2 }, true, nil, "closest b", "core")
		check({ [2] = "b", n = 4 }, true, nil, "closest b closest closest", "core")
		check({ [2] = "b", n = 2 }, true, "closest", "closest", "closest")
		check({ [1] = "a", n = 2 }, true, "a", "a", "a")
	end,

	["without a null, or a flag, it goes for the core"] = function()
		check({ "a", "b" }, true, nil, "a b", "core")
		check({}, true, nil, "", "core")
	end,

	["one that can't shoot at the ground only takes the closest"] = function()
		check({ [1] = "a", [3] = "b", n = 4 }, false, nil, "closest closest", "core")
		check({ "a" }, false, "a", "", "core")
	end,
}
