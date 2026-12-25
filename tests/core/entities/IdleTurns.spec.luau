--!strict
-- Rodustry: original file (GPL-3.0).
-- The walk over all buildings passes over one that rests by `turns` alone (EntityGroup.updateAwake), which whoever writes `untils` or `draws` makes 0
-- (Idle.touch). One write without that, and a building may stand still for good. So each write in src/ is looked for here, and a world in which
-- rests begin, end and are broken off is what it would be if the walk looked at everybody.
local Api = require("../../../src/api")
local Groups: any = require("../../../src/core/gen/Groups")
local Idle: any = require("../../../src/core/entities/Idle")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local assert = require("../../assert")
local fs = require("@lune/fs")
local keep = require("../../keep")

-- Whether a line gives `untils` or `draws` of a place another value. Nil is for a place that is no more.
local function writes(line: string, after: string): boolean
	local to, value = string.match(line, "^%s*([%w_%.%[%], ]-) =(.*)$")
	if to == nil or string.find(value :: string, "^=") or string.find(to, "^local ") or string.find(to, "^for ") then
		return false
	elseif not string.find(`.{to}`, "[%.%s]untils%[") and not string.find(`.{to}`, "[%.%s]draws%[") then
		return false
	end
	return not string.find(if value == "" then after else value :: string, "^%s*nil")
end

-- The numbers of the lines that write one of them and have no Idle.touch, or Idle.room, after that in the same block. And how many write.
local function untouched(lines: { string }): ({ number }, number)
	local missing, found = {}, 0
	for i, line in lines do
		if writes(line, lines[i + 1] or "") then
			found += 1
			local depth = #(string.match(line, "^\t*") :: string)
			local touched = false
			for j = i + 1, #lines do
				local tabs, code = string.match(lines[j], "^(\t*)(.*)$")
				if code ~= "" and #(tabs :: string) < depth then
					break
				elseif
					#(tabs :: string) == depth
					and (
						string.find(code :: string, "^touch%(")
						or string.find(code :: string, "^Idle%.touch%(")
						or string.find(code :: string, "^Idle%.room%(")
					)
				then
					touched = true
					break
				end
			end
			if not touched then
				table.insert(missing, i)
			end
		end
	end
	return missing, found
end

local function modules(folder: string, into: { string })
	for _, name in fs.readDir(folder) do
		local path = `{folder}/{name}`
		if fs.isDir(path) then
			modules(path, into)
		elseif string.find(name, "%.luau$") then
			table.insert(into, path)
		end
	end
end

-- What of the group the walk would look at too late, if anything.
local function late(): string?
	local idle = Groups.build.idle
	for place = 1, Groups.build.array.size do
		local turn, till = buffer.readf64(idle.turns, place * 8), idle.untils[place]
		if turn > idle.clock and (turn > till or idle.draws[place]) then
			return `{Groups.build.array.items[place].block.name} at place {place}: looked at from {turn} on, and rests until {till}`
		end
	end
	return nil
end

local function open(): any
	local blocks: { any } = { { block = "core-shard", x = 50, y = 50, team = "sharded" } }
	local function place(block: string, x: number, y: number, rotation: number?)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded", rotation = rotation })
	end
	-- belts that fill up and are emptied
	for y = 4, 12, 4 do
		place("container", 5, y)
		place("unloader", 7, y)
		for x = 8, 18 do
			place("conveyor", x, y, 0)
		end
		place("router", 19, y)
		place("duo", 20, y)
	end
	-- boosts, some that end, and what draws from the random source while it rests
	place("overdrive-projector", 26, 6)
	place("power-source", 26, 9)
	place("mender", 30, 5)
	place("rtg-generator", 30, 9)
	place("graphite-press", 34, 5)
	place("silicon-smelter", 34, 9)
	place("combustion-generator", 23, 6)
	for x = 5, 12 do
		place("liquid-router", x, 20)
	end
	for x = 13, 18 do
		place("conduit", x, 20, 0)
	end
	return Api.createWorld({ map = { width = 60, height = 60, blocks = blocks } :: any, mode = "sandbox", seed = 3 })
end

-- Has a world go on for a while, in which this and that is done to it. `each` is called between any two updates.
local function play(each: (tick: number) -> ()): string
	local world = open()
	local ok, err = pcall(function()
		local content = Vars.content
		local function at(x: number, y: number): any
			return Vars.world:build(x, y)
		end
		for tick = 1, 900 do
			if tick % 150 == 1 then
				for y = 4, 12, 4 do
					at(5, y).items:add(content:item("graphite"), 20)
				end
				at(34, 5).items:add(content:item("coal"), 4)
				at(23, 6).items:add(content:item("coal"), 2)
				at(30, 9).items:add(content:item("thorium"), 1)
				at(5, 20).liquids:add(content:liquid("water"), 15)
			end
			if tick == 200 then
				-- one in the middle leaves, and the last one gets its place
				at(12, 4).tile:remove()
			elseif tick == 320 then
				Vars.world:tile(12, 4):setBlock(content:block("conveyor"), at(5, 4).team, 0)
			elseif tick == 400 then
				at(26, 9).tile:remove()
			elseif tick == 500 then
				at(34, 9):applyBoost(1.5, 90)
				at(12, 8):applyBoost(0.5, 40)
			elseif tick == 600 then
				Idle.wakeAll()
			end
			world:step()
			each(tick)
		end
	end)
	local hash = if ok then world:hash() else ""
	world:close()
	if not ok then
		error(err, 0)
	end
	return hash
end

return keep({ Idle, Time, Vars }, {
	["each write of untils or draws in src/ is followed by a touch"] = function()
		local paths: { string } = {}
		modules("src", paths)
		local all, touches = 0, 0
		for _, path in paths do
			local text = fs.readFile(path)
			if not string.find(text, "untils", 1, true) then
				continue
			end
			local lines = string.split(text, "\n")
			local missing, found = untouched(lines)
			assert.equal(#missing, 0, `{path}:{missing[1]} writes what the walk goes by, without Idle.touch`)
			all += found
			-- and this would have seen it if one of them weren't there
			for i, line in lines do
				if string.find(line, "^\t+touch%(") or string.find(line, "^\t+Idle%.touch%(") then
					touches += 1
					lines[i] = ""
					assert.truthy(#untouched(lines) > 0, `{path}:{i} could be left out, and nobody would notice`)
					lines[i] = line
				end
			end
		end
		assert.truthy(all >= 20 and touches >= 20, `{all} writes, {touches} touches`)
	end,

	["nobody is looked at too late, and the world is what it is if everybody is looked at"] = function()
		local passed, drew, ended = 0, 0, 0
		local before: { [any]: number } = {}
		local hash = play(function(tick)
			local wrong = late()
			assert.equal(wrong, nil, `update {tick}: {wrong}`)
			local idle = Groups.build.idle
			local now = {}
			for place = 1, Groups.build.array.size do
				local build, turn = Groups.build.array.items[place], buffer.readf64(idle.turns, place * 8)
				if turn > idle.clock then
					passed += 1
					now[build] = turn
				elseif idle.untils[place] > idle.clock and idle.draws[place] then
					drew += 1
				end
				if before[build] ~= nil and before[build] <= idle.clock then
					ended += 1
				end
			end
			before = now
		end)
		-- many are passed over, some rest and draw, and some rests end by the clock alone
		assert.truthy(passed > 10000 and drew > 100 and ended > 20, `{passed} passed over, {drew} drew, {ended} ended`)
		local all = play(function()
			local turns = Groups.build.idle.turns
			buffer.fill(turns, 0, 0)
		end)
		assert.equal(hash, all)
	end,

	["it has room for as many as there were at once, however many came and went"] = function()
		local world = open()
		local ok, err = pcall(function()
			local team, conveyor = Vars.world:build(5, 4).team, Vars.content:block("conveyor")
			local function room(): number
				return buffer.len(Groups.build.idle.turns) / 8
			end
			local before = room()
			for _ = 1, 400 do
				Vars.world:tile(30, 40):setBlock(conveyor, team, 0)
				Vars.world:build(30, 40).tile:remove()
			end
			assert.equal(room(), before)
			for x = 1, 40 do
				for y = 30, 45 do
					Vars.world:tile(x, y):setBlock(conveyor, team, 0)
				end
			end
			local size = Groups.build.array.size
			assert.truthy(size > before and room() > size and room() <= 2 * (size + 1), `{room()} for {size}`)
			world:step(5)
			assert.equal(late(), nil)
		end)
		world:close()
		assert.truthy(ok, tostring(err))
	end,
})
