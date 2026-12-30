--!strict
-- Rodustry: original file (GPL-3.0).
-- tools/states: what is said of two runs is what can be said of them, a result comes back from the text it is printed as, and the place that
-- plays the states is the demo's.
local assert = require("../assert")
local fs = require("@lune/fs")
local json = require("../../tools/json") :: any
local project = require("../../tools/states/project")
local Results = require("../../tools/states/Results")
local encode = require("../../tools/states/beside").encode

-- A state's rounds, which have these frames in ms, with pulses of so many. Everything else goes by the frame.
local function row(frames: { number }, pulse: number, variant: string?): Results.Row
	local rounds, costs = {}, {}
	for i, ms in frames do
		costs[i] = { ms / 2, pulse }
		rounds[i] = { 1000 / ms, ms, ms, ms, ms, ms, ms, ms, pulse, 100, 10, 1000 }
	end
	return { state = "small world", variant = variant or "a", first = { 1, 2, 3, 4 }, rounds = rounds, costs = costs }
end
local function verdict(a: Results.Row, b: Results.Row): string
	local all = Results.compare({ a }, { b })
	assert.equal(#all, #Results.COMPARED)
	return all[1].verdict
end

return {
	["how likely chance alone is, by the exact rank test"] = function()
		-- Of the 252 ways to choose 5 of 10, two are as far apart as these; and with one pair the other way around four.
		assert.near(Results.chance({ 1, 2, 3, 4, 5 }, { 6, 7, 8, 9, 10 }), 2 / 252, 1e-12)
		assert.near(Results.chance({ 6, 7, 8, 9, 10 }, { 1, 2, 3, 4, 5 }), 2 / 252, 1e-12)
		assert.near(Results.chance({ 1, 2, 3, 4, 6 }, { 5, 7, 8, 9, 10 }), 4 / 252, 1e-12)
		-- 3 and 3 are never enough, 4 and 4 just.
		assert.near(Results.chance({ 1, 2, 3 }, { 4, 5, 6 }), 0.1, 1e-12)
		assert.near(Results.chance({ 1, 2, 3, 4 }, { 5, 6, 7, 8 }), 2 / 70, 1e-12)
		-- All alike, as the frames of a screen that is waited for.
		assert.equal(Results.chance({ 16, 16, 16, 16 }, { 16, 16, 16, 16 }), 1)
	end,
	["the middle, and the middle half"] = function()
		local middle, low, high = Results.spread({ 5, 1, 100, 3, 4 })
		assert.equal(middle, 4)
		assert.equal(low, 3)
		assert.equal(high, 5)
	end,
	["better and worse, if the times and the pulses both say so"] = function()
		local before = row({ 20, 20.5, 21, 20.2, 20.8 }, 2)
		assert.equal(verdict(before, row({ 15, 15.5, 16, 15.2, 15.8 }, 2)), "better")
		assert.equal(verdict(before, row({ 25, 25.5, 26, 25.2, 25.8 }, 2)), "worse")
		-- A computer that was slower by as much: the frames are longer, and the pulses too.
		assert.equal(verdict(before, row({ 25, 25.625, 26.25, 25.25, 26 }, 2.5)), "can't tell")
		-- Frames as long as ever beside pulses that were longer, as at 60 a second on any computer.
		assert.equal(verdict(before, row({ 20, 20.5, 21, 20.2, 20.8 }, 2.5)), "can't tell")
		-- Within the spread, by less than a share that matters, and of too few rounds.
		assert.equal(verdict(row({ 20, 30, 25, 22, 28 }, 2), row({ 21, 18, 27, 23, 24 }, 2)), "can't tell")
		assert.equal(
			verdict(row({ 20, 20.1, 20.2, 20.1, 20 }, 2), row({ 20.3, 20.4, 20.5, 20.4, 20.3 }, 2)),
			"can't tell"
		)
		assert.equal(verdict(row({ 20, 21, 20 }, 2), row({ 10, 11, 10 }, 2)), "can't tell")
	end,
	["a round's numbers, from its frames"] = function()
		local frames, scripts = {}, {}
		for i = 1, 200 do
			frames[i], scripts[i] = 10, 4
		end
		frames[7], frames[8], frames[9], scripts[9] = 20, 20, 60, 44
		local round = Results.round(
			frames,
			scripts,
			{ cpu = 800, gpu = 200, draws = 2000, guis = 400, instances = 20000 },
			{ 2, 9, 2, 2 }
		)
		assert.equal(table.concat(round, " "), "96.618 10.35 20 60 4.2 4 4 1 2 10 2 100")
	end,
	["what a frame costs is told over the empty place, and held to another's"] = function()
		local empty = row({ 16, 16 }, 2)
		empty.state = "empty"
		local own, other = row({ 30, 31, 32, 33 }, 2), row({ 22, 23, 24, 25 }, 2)
		local text = Results.text({ about = { burn = 14 }, failed = {}, rows = { empty, own } }, encode)
		assert.truthy(string.find(text, "| cost (burn 14) | over empty |", 1, true), text)
		-- The middle of 15, 15.5, 16 and 16.5, and that less 8.
		assert.truthy(string.find(text, "| 15.8 (15.4 to 16.1) | 7.8 |", 1, true), text)
		local said = Results.compare({ own }, { other })
		assert.equal({ said[#said].column, said[#said].verdict }, { "cost", "better" })
		-- A result of before there was one.
		other.costs = nil
		assert.equal(#Results.compare({ own }, { other }), #Results.COMPARED - 1)
		assert.truthy(#Results.text({ about = {}, failed = {}, rows = { other } }, encode) > 0)
	end,
	["late frames are said with when they came, the longest of them"] = function()
		local slow, frames, scripts = {}, {}, {}
		for i = 1, 100 do
			frames[i], scripts[i] = 10, 4
		end
		frames[11], scripts[11], frames[21] = 80, 60, 26
		Results.late(slow, 0, frames, scripts)
		assert.equal(slow, { { 0, 0.1, 80, 60 }, { 0, 0.27, 26, 4 } })
		for i = 1, 40 do
			frames[i] = 30 + i
		end
		Results.late(slow, 1, frames, scripts)
		assert.equal(#slow, 2 + Results.KEPT)
		assert.equal(slow[3][3], 71 - Results.KEPT)
		local one = row({ 10 }, 2)
		one.slow = slow
		local text = Results.text({ about = {}, failed = {}, rows = { one } }, encode)
		assert.truthy(string.find(text, "| small world | 0 | 0.10 s: 80 (60), 0.27 s: 26 (4) |", 1, true), text)
	end,
	["a result comes back from a log that it was printed in"] = function()
		local result: Results.Result = {
			about = { label = "x", viewport = "911x416" },
			failed = { "menu, round 1: {why}" },
			rows = { row({ 20, 21 }, 2), row({ 30, 31 }, 2, "b") },
		}
		local text = Results.text(result, encode)
		assert.truthy(
			string.find(text, "| small world [b] | 32.8 (32.5 to 33.1) | 30.50 (30.25 to 30.75) |", 1, true),
			text
		)
		assert.truthy(string.find(text, "FAILED menu, round 1", 1, true), text)
		assert.truthy(string.find(text, "b after a:", 1, true), text)
		local log = "12:00:01  something else\n"
			.. string.gsub(text, "\n", "  -  Client\n20:00:00.1  ")
			.. "\r\nmore {}"
		local back = Results.read(log, json.decode)
		assert.equal(back.about.viewport, "911x416")
		assert.equal(back.failed[1], result.failed[1])
		assert.equal(#back.rows, 2)
		assert.equal(back.rows[2].variant, "b")
		assert.equal(back.rows[2].rounds[2][2], 31)
		assert.equal(back.rows[1].first ~= nil, true)
	end,
	["the place is the demo's, with another server and the states beside its client"] = function()
		local demo = json.decode(fs.readFile("demo.project.json"))
		local own, before = project(demo, nil, "x").tree, project(demo, "build/before", "x").tree
		-- Everything that the demo has is in it, but its entry on the server.
		local count = 0
		local function held(node: any, by: any, trail: string)
			for name, value in node do
				assert.truthy(by[name] ~= nil, `{trail}/{name}`)
				if type(value) == "table" then
					held(value, by[name], `{trail}/{name}`)
				elseif name == "$path" and trail ~= "/ServerScriptService/RodustryDemo" then
					count += 1
					assert.equal(by[name], "../" .. value)
				end
			end
		end
		held(demo.tree, own, "")
		assert.truthy(count >= 5, `{count} paths`)
		assert.equal(before.ReplicatedStorage.Rodustry["$path"], "../build/before/src")
		assert.equal(before.StarterPlayer.StarterPlayerScripts.RodustryClient["$path"], "../build/before/roblox/client")
		-- The place without the game is played before it begins.
		assert.equal(own.ReplicatedFirst.RodustryFirst["$properties"].Disabled, true)
		assert.equal(own.StarterPlayer.StarterPlayerScripts.RodustryClient["$properties"].Disabled, true)
		-- What measures is the same for both.
		for _, tree in { own, before } do
			local states = tree.ReplicatedStorage.RodustryStates
			for _, path in
				{
					states.States["$path"],
					states.Results["$path"],
					states.pulse["$path"],
					tree.ServerScriptService.RodustryScenes["$path"],
				}
			do
				assert.truthy(fs.isFile((string.gsub(path, "^%.%./", ""))), path)
			end
		end
	end,
}
