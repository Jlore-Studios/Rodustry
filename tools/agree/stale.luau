--!strict
-- Rodustry: original file (GPL-3.0).
-- Finds who reads a building at rest without asking for what it has to be made current first (Idle.settled). What its rest leaves old is taken away
-- after every update, and whoever reads it is written down, with where from. So a fault shows here even if nothing came of it in the world played.
--
--   lune run tools/agree/stale <first>..<last> [themes=..] [across=..] [more=..] [updates=..] [processors=1] [scenario=<file or folder>] [sector=..]
--
-- A world is played twice: once to learn which fields each kind of building is behind with, and once with those taken away.
-- Not every read is a fault: one may do with what is old. Each is to be looked at.
local fs = require("@lune/fs")
local process = require("@lune/process")
local crowd = require("./crowd") :: any
local run = require("./run") :: any
local side = require("./side") :: any

local options: { [string]: string } = {
	themes = "",
	across = "2",
	more = "200",
	updates = "300",
	processors = "",
	length = "uneven",
	sector = "",
	scenario = "",
	seed = "1",
}
local first, last = "1", nil :: string?
for _, arg in process.args do
	local key, value = string.match(arg, "^(%w+)=(.*)$")
	if key ~= nil then
		options[key :: string] = value :: string
	else
		first, last = string.match(arg, "^(%d+)%.%.(%d+)$")
		first = first or arg
	end
end
local updates = tonumber(options.updates) :: number

-- Idle counts down a boost itself.
local NOT = { timeScaleDuration = true, timeScale = true }

-- Reads that do with what is old, by field and where: each looked at.
local KNOWN = {
	-- a rest of a loading dock ends before that says otherwise
	"^cooldown  world/blocks/distribution/StackConveyor:%d+ < .*",
	-- which way a turret's block points to, which only its unit's turning writes, matters to nobody it stands beside
	"^rotation  world/blocks/Autotiler",
	-- a projector rests once its shield is as large as it will be, but for a hair
	"^phaseHeat  world/blocks/defense/ForceProjector:%d+ < world/blocks/defense/ForceProjector:%d+ < world/Tile",
	"^radscl  world/blocks/defense/ForceProjector:%d+ < world/blocks/defense/ForceProjector:%d+ < world/Tile",
}

-- Plays it and calls `each` with every building that rests, after every update.
local function play(scene: any, seed: number, each: (one: any, build: any) -> ())
	local lengths = run.lengths(options.length, seed)
	local opened, one = pcall(side, scene, { root = "", as = "none", without = {} })
	if not opened then
		print(`  {one}`)
		return
	end
	local group = one.load("src/core/gen/Groups").build
	local ok, problem = xpcall(function()
		for update = 1, updates do
			for _, what in scene.orders[update] or {} do
				one.order(what)
			end
			one.step(lengths(update))
			local idle, items = group.idle, group.array.items
			for place = 1, group.array.size do
				local rests = (idle.untils[place] or 0) > 0 and not idle.flows[place] and not idle.pours[place]
				-- one that has just come to rest is behind with nothing yet
				if rests and idle.since[place] < idle.pass then
					each(one, items[place])
				end
			end
		end
	end, debug.traceback)
	one.close()
	if not ok then
		print("  " .. tostring(problem))
	end
end

local function sceneOf(seed: number): any
	if options.scenario ~= "" then
		local file = options.scenario
		if fs.isDir(file) then
			-- the seed counts them
			local files = fs.readDir(file)
			table.sort(files)
			file = `{file}/{files[seed]}`
		end
		return crowd.make(seed, 1, nil, 0, updates, file)
	elseif options.sector ~= "" then
		return { sector = options.sector, mode = "survival", seed = seed, first = {}, orders = {} }
	end
	local themes = if options.themes == "" then nil else string.split(options.themes, ",")
	return crowd.make(
		seed,
		tonumber(options.across),
		themes,
		tonumber(options.more),
		updates,
		nil,
		options.processors ~= ""
	)
end

local Belt = require("../../src/core/world/blocks/distribution/BeltRest") :: any

-- By kind: the fields that a rest leaves old.
local old: { [string]: { [string]: boolean } } = {}
-- By field and place: how many times it was read, and by which kinds of building.
local reads: { [string]: { count: number, kinds: { [string]: boolean }, told: boolean } } = {}

-- Those that weren't there in the worlds before.
local function tell()
	local keys = {}
	for key, entry in reads do
		if not entry.told then
			entry.told = true
			table.insert(keys, key)
		end
	end
	table.sort(keys)
	for _, key in keys do
		local known = false
		for _, pattern in KNOWN do
			known = known or string.find(key, pattern) ~= nil
		end
		if not known then
			local kinds = {}
			for kind in reads[key].kinds do
				table.insert(kinds, kind)
			end
			table.sort(kinds)
			print(`  {reads[key].count} times {key}  ({table.concat(kinds, " ", 1, math.min(#kinds, 5))})`)
		end
	end
end

for seed = tonumber(first) :: number, tonumber(last or first) :: number do
	local made, scene = pcall(sceneOf, seed)
	if not made then
		print(`{seed} is no world for this: {scene}`)
		continue
	end
	play(scene, seed, function(one, build)
		if build.catchUp == nil then
			return
		end
		local parts = { [""] = build, ["unit "] = rawget(build, "unitField") }
		local before = {}
		for part, of in parts do
			before[part] = table.clone(of)
		end
		-- what there is of each item and liquid
		local modules = {}
		for _, module in { "items", "liquids" } do
			local own = rawget(build, module)
			if own ~= nil and own[module] ~= nil then
				modules[own[module]] = { field = module, was = table.clone(own[module]) }
			end
		end
		one.load("src/core/entities/Idle").settled(build)
		local name = build.block.name
		for part, of in parts do
			for field, value in next, before[part] :: any do
				local counts = type(field) == "string" and type(value) ~= "table" and not NOT[field]
				if counts and rawget(of, field) ~= value then
					old[name] = old[name] or {}
					old[name][part .. field] = true
				end
			end
		end
		for held, module in modules do
			for i, amount in module.was do
				if held[i] ~= amount and not old[name .. " " .. module.field] then
					old[name .. " " .. module.field] = {}
					print(`  a rest of {name} changes its {module.field}, which nobody watches here`)
				end
			end
		end
	end)

	local watched: { [any]: boolean } = {}
	local away: { [any]: { [string]: any } } = setmetatable({}, { __mode = "k" }) :: any
	local function back(build: any)
		for _, of in { build, rawget(build, "unitField") } do
			local held = away[of]
			if held ~= nil then
				away[of] = nil
				for field, value in held do
					if rawget(of, field) == nil then
						rawset(of, field, value)
					end
				end
			end
		end
	end
	local function watch(class: any)
		if watched[class] then
			return
		end
		watched[class] = true
		local catchUp = class.catchUp
		if catchUp ~= nil then
			class.catchUp = function(build: any, ...: any)
				back(build)
				return catchUp(build, ...)
			end
		end
		local index = class.__index
		class.__index = function(build: any, field: any): any
			local held = away[build]
			if held ~= nil and held[field] ~= nil then
				local value = held[field]
				local lines = {}
				for line in string.gmatch(debug.traceback(), "[^\n]+") do
					local at, by = string.match(line, 'src/core/(.-)%.luau"%]:(%d+)')
					if at ~= nil and #lines < 3 then
						table.insert(lines, `{at}:{by}`)
					end
				end
				rawset(build, field, value)
				held[field] = nil
				local key = `{field}  {table.concat(lines, " < ")}`
				local entry = reads[key] or { count = 0, kinds = {}, told = false }
				reads[key] = entry
				entry.count += 1
				entry.kinds[if build.block ~= nil then build.block.name else `the unit of {build.tile.block.name}`] =
					true
				return value
			end
			return if type(index) == "function" then index(build, field) else index[field]
		end
	end
	play(sceneOf(seed), seed, function(_one, build)
		local fields = old[build.block.name]
		if fields == nil then
			return
		end
		local belt = build.belt
		for part, of in { [""] = build, ["unit "] = rawget(build, "unitField") } do
			watch(getmetatable(of))
			local held = away[of] or {}
			away[of] = held
			for name in fields do
				local field = if string.sub(name, 1, 5) == "unit " then string.sub(name, 6) else name
				local value = if (field ~= name) == (part ~= "") then rawget(of, field) else nil
				-- a belt's last item moves only while it is free, and whoever asks for it looks at that first
				if value ~= nil and not (field == "minitem" and belt ~= Belt.FREE) then
					held[field] = value
					rawset(of, field, nil)
				end
			end
		end
	end)
	print(`played {seed}`)
	tell()
end
