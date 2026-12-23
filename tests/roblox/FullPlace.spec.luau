--!strict
-- Rodustry: original file (GPL-3.0).
-- A full place for a short while (tests/roblox/crowd.luau): players who come, build, shoot, write, send junk and too
-- much, leave in the middle of something and come back, over two rounds. tools/place runs it for an hour and measures.

local assert = require("../assert")
local collected = require("../collected")
local Core = require("../../src/core/arc/Core") :: any
local Crowd = require("./crowd")
local Groups = require("../../src/core/gen/Groups") :: any
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

return keep({ Core, Vars }, {
	["a full place runs on, whatever its players do, and keeps nothing of those who left"] = function()
		local crowd = Crowd.new({
			players = 14,
			seed = 5,
			arrive = 60 * 8,
			stay = { 60 * 6, 60 * 20 },
			away = { 30, 60 * 4 },
			army = 8,
			troll = 4,
			strangers = true,
		})
		local machines = setmetatable({}, { __mode = "k" }) :: any
		local closed = false
		local ok, err = xpcall(function()
			local most, builds = 0, 0
			for tick = 1, 60 * 40 do
				crowd:tick()
				for _, visitor in crowd.visitors do
					if visitor.machine ~= nil then
						machines[visitor.machine.player] = true
					end
				end
				most = math.max(most, crowd:inside())
				if tick == 60 * 20 then
					builds = Groups.build:size()
					crowd:endRound()
				end
			end
			assert.equal(crowd.failures, {})
			assert.equal(crowd.place.server.warnings, {})
			assert.truthy(most >= 10, tostring(most))
			assert.truthy(builds > 25, tostring(builds))
			assert.truthy(crowd.visits > 20, tostring(crowd.visits))
			assert.equal(crowd.round, 2)
			for _, name in
				{ "WorldStream", "entitySnapshot", "blockSnapshot", "beginPlace", "tileConfig", "pingLocation" }
			do
				assert.truthy(crowd.sent[name] ~= nil, name)
			end
			assert.truthy(crowd.peak > 5000 and crowd.peak < 45000, tostring(crowd.peak))
			assert.truthy(crowd.refused > 0)
			closed = true
			crowd:close()
			assert.truthy(crowd.closed)
			assert.equal(crowd.failures, {})
			assert.equal(crowd.place.server.warnings, {})
		end, debug.traceback)
		if not closed then
			crowd:drop()
		end
		if not ok then
			error(err, 0)
		end
		-- The server is still there, and none of its players.
		collected()
		assert.equal(next(machines), nil)
		assert.truthy(crowd.game ~= nil)
	end,
})
