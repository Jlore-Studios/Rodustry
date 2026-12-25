--!strict
-- Rodustry: original file (GPL-3.0).
-- A small part of tools/agree: worlds made up from a seed, with orders at random, go the same way with every shortcut as with every building, unit
-- and bullet updated in full, field by field, and go on so after they were saved and loaded. `lune run tools/agree` plays more and larger ones, and
-- makes one that differs smaller.
local assert = require("./assert")
local compare = require("../tools/agree/compare")
local crowd = require("../tools/agree/crowd")
local run = require("../tools/agree/run")

local function settings(updates: number, save: number): run.Settings
	return {
		updates = updates,
		length = "uneven",
		look = 20,
		hash = 10,
		save = save,
		more = 0,
		without = { rest = true, units = true, bullets = true, kept = true },
		fresh = false,
		from = "",
		as = "native",
		ignore = {},
		say = print,
	}
end

local function same(seed: number, themes: { string }, updates: number, save: number, processors: boolean?)
	local result = run.play(crowd.make(seed, 1, themes, 80, updates, nil, processors), settings(updates, save))
	if result.at ~= nil then
		compare.print(result.compared :: any)
		error(
			`they differ after update {result.at}: lune run tools/agree crowd={seed} across=1 more=80 updates={updates} length=uneven{if processors
				then " processors=1"
				else ""} themes={table.concat(themes, ",")}`
		)
	end
end

return {
	["a world at war is the same with every shortcut as with none"] = function()
		same(3, { "turrets" }, 100, 0)
	end,
	["works are the same with every shortcut as with none, and after they were loaded"] = function()
		same(4, { "mix" }, 100, 50)
	end,
	["works whose power comes and goes are the same with every shortcut as with none"] = function()
		same(2, { "dim" }, 150, 0)
	end,
	["belts that run empty and wake are the same when orders come in bursts, and without the net under a forgotten wake"] = function()
		local played = settings(200, 0)
		played.bare = true
		local result = run.play(crowd.make(3, 1, { "trickle" }, 250, 200, nil, false, true), played)
		if result.at ~= nil then
			compare.print(result.compared :: any)
			error(
				`they differ after update {result.at}: lune run tools/agree crowd=3 across=1 more=250 updates=200 length=uneven net=0 bursts=1 themes=trickle`
			)
		end
	end,
	["world processors that meddle in the middle of an update do it alike to those that rest"] = function()
		same(5, { "units" }, 100, 0, true)
	end,
	["a player who joins is still there to do what they are told"] = function()
		local scene, joined = nil, 0
		for seed = 1, 20 do
			-- a player is in about half of the worlds
			scene, joined = crowd.make(seed, 1, { "items" }, 0, 10), 0
			for _, orders in scene.orders do
				for _, what in orders do
					joined += if what["do"] == "player" and what.player == nil then 1 else 0
				end
			end
			if joined > 0 then
				break
			end
		end
		assert.truthy(joined > 0)
		local there = -1
		local played = settings(10, 0)
		played.meddle = function(update: number, load: (path: string) -> any)
			if update == 10 then
				there = load("src/core/gen/Groups").player:size()
			end
		end
		run.play(scene, played)
		assert.equal(there, joined)
	end,
	["what differs is found, and where"] = function()
		local played = settings(40, 0)
		played.meddle = function(update: number, load: (path: string) -> any)
			if update == 25 then
				local build = load("src/core/Vars").state.rules.defaultTeam:core()
				build.health -= 1
			end
		end
		local result = run.play(crowd.make(4, 1, { "items" }, 0, 40), played)
		assert.equal(result.at, 30)
		assert.equal(result.good, 20)
	end,
}
