--!strict
-- Rodustry: original file (GPL-3.0).
-- TimedKillComp (src/core/entities/comp/TimedKillComp.luau): it kills once its lifetime ends, where TimedComp removes.
-- Its time's arithmetic is TimedComp's, which EffectState's spec holds to Java.

local assert = require("../../../assert")
local entities = require("../../../entities")
local EntityProcess = require("../../../../src/core/entities/EntityProcess")
local TimedKillComp = require("../../../../src/core/entities/comp/TimedKillComp")

return {
	["it kills at the end of its lifetime"] = function()
		local killed = 0
		local Bomb = EntityProcess.define({ name = "Bomb", value = { TimedKillComp }, excludeGroups = { "all" } })
		local kill = Bomb.killed
		function Bomb.killed(self: any)
			killed += 1
			kill(self)
		end
		local bomb = Bomb.create()
		bomb.lifetime = 5
		bomb.health = 10
		bomb:add()
		entities.withDelta(2, function()
			bomb:update()
			bomb:update()
			assert.equal({ bomb.time, bomb.dead, bomb:isAdded() }, { 4, false, true } :: { any })
			assert.near(bomb:fin(), 0.8, 1e-7)
			bomb:update()
			-- the time stops at the lifetime, and the entity dies once
			assert.equal({ bomb.time, bomb.dead, bomb:isAdded(), bomb.health }, { 5, true, false, 0 } :: { any })
			bomb:update()
		end)
		assert.equal(killed, 1)
	end,
}
