--!strict
-- Rodustry: original file (GPL-3.0).
-- A few minutes of tools/soak, whose hours are run by hand (docs/lanes/soak.md): a place's server and two players' clients, who
-- do something at random from a seed. Nothing may go wrong anywhere, and once the players pause, each client has the
-- world that the server has.
local assert = require("../assert")
local loader = require("../../bench/loader")
local Soak = require("../../tools/soak/Soak")

-- Each side's modules, for both tests: they take longer to load than the tests to run.
local loads: { any } = {}
for i = 1, 3 do
	loads[i] = loader.new("server")
end

local function clean(soak: Soak.Soak)
	local wrong = {}
	for _, problem in soak.problems do
		table.insert(wrong, problem.text)
	end
	for what, all in soak.differences or {} do
		for key, one in all.by do
			table.insert(wrong, `{what}, {key}: {one.first}`)
		end
	end
	assert.equal(wrong, {})
end

return {
	["two players' clients keep up with a server for some minutes, and into the next round"] = function()
		local soak = Soak.new({ mode = "survival", players = 2, seed = 2, length = 4, loads = loads })
		soak:run(3600)
		assert.truthy(soak:hold(), "nothing was compared")
		soak:rests(10)
		local rounds = soak.rounds
		soak:lose()
		soak:run(60 * 20)
		assert.truthy(soak.rounds > rounds, "no round follows")
		assert.truthy(soak:hold(), "nothing was compared")
		clean(soak)
		soak:close()
	end,
}
