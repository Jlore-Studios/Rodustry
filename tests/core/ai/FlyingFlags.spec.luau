--!strict
-- Rodustry: original file (GPL-3.0).
-- FlyingAI.findMainTarget goes through its type's targetFlags in order, and a null among them is the closest target, as in
-- Java's loop: a type without one has no closest target, and one that can't hit the ground asks for that alone.
local assert = require("../../assert")
local keep = require("../../keep")
local BlockFlag = require("../../../src/core/world/meta/BlockFlag") :: any
local FlyingAI: any = require("../../../src/core/ai/types/FlyingAI")
local Rules = require("../../../src/core/game/Rules") :: any
local Vars: any = require("../../../src/core/Vars")

-- What it asks for with these flags, when it finds only the nth, and what it returns.
local function asks(flags: any, ground: boolean, found: number?): ({ string }, any)
	local asked = {}
	local function answer(what: string): any
		table.insert(asked, what)
		return if #asked == found then what else nil
	end
	local ai = {
		unit = { type = { targetFlags = flags } },
		targetFlag = function(): any
			return nil
		end,
		targetFlagActive = function(_: any, _x: number, _y: number, flag: any): any
			return answer(flag.name)
		end,
		target = function(): any
			return answer("closest")
		end,
	}
	return asked, FlyingAI.findMainTarget(ai, 0, 0, 100, true, ground)
end

return keep({ Vars }, {
	["a null is the closest target, in its place"] = function()
		Vars.state = { rules = Rules.new() }
		assert.equal((asks({ n = 1 }, true)), { "closest" })
		assert.equal((asks(table.pack(nil, BlockFlag.shield), true)), { "closest", "shield" })
		assert.equal((asks(table.pack(BlockFlag.core, nil, BlockFlag.drill, nil), true)), {
			"core",
			"closest",
			"drill",
			"closest",
		})
		assert.equal((asks({ BlockFlag.core, BlockFlag.drill }, true)), { "core", "drill" }, "none, so not at all")
		assert.equal((asks(table.pack(BlockFlag.core, nil), false)), { "closest" }, "nothing on the ground")
		local asked, found = asks(table.pack(BlockFlag.core, nil, BlockFlag.drill), true, 2)
		assert.equal({ #asked, found } :: { any }, { 2, "closest" })
	end,
})
