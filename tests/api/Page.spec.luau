--!strict
-- Rodustry: original file (GPL-3.0).
-- docs/API.md, from "The API by itself" on: who builds a host on the API alone reads that. So what is there it names, what it names is
-- there, and each of its scripts runs as it stands and does what the page says.

local assert = require("../assert")
local Api = require("../../src/api") :: any
local CallData = require("../../src/core/gen/CallData") :: any
local Campaign = require("../../src/api/Campaign") :: any
local fs = require("@lune/fs")
local hostcampaign = require("../hostcampaign")
local keep = require("../keep")
local luau = require("@lune/luau")
local Core = require("../../src/core/arc/Core") :: any
local Vars = require("../../src/core/Vars") :: any

local whole = fs.readFile("docs/API.md")
local page = string.sub(whole, string.find(whole, "\n## The API by itself\n", 1, true) :: number)

-- What stands under a heading, up to the next one.
local function under(heading: string): string
	local _, from = string.find(page, `\n{heading}\n`, 1, true)
	assert.truthy(from ~= nil, heading)
	local out, code = {}, false
	for _, line in string.split(string.sub(page, from :: number + 1), "\n") do
		code = code ~= (string.sub(line, 1, 3) == "```")
		if not code and string.match(line, "^#+ ") ~= nil then
			break
		end
		table.insert(out, line)
	end
	return table.concat(out, "\n")
end

-- A section's scripts, in order. What precedes the first heading is under none.
local function scripts(of: string, language: string): { string }
	local out = {}
	for code in string.gmatch(of, "```" .. language .. "\n(.-)\n```") do
		table.insert(out, code)
	end
	return out
end

local function sorted(names: { [string]: any }): { string }
	local out = {}
	for name in names do
		table.insert(out, name)
	end
	table.sort(out)
	return out
end

-- The names in the first column of a section's tables, each a `name` or a `name(what it takes)`.
local function rows(of: string): { string }
	local out: { [string]: any } = {}
	for first in string.gmatch(of, "\n| ([^|]+) |") do
		for name in string.gmatch(first, "`(%w+)[^`]*`") do
			out[name] = true
		end
	end
	return sorted(out)
end

-- What a list says of each `name` that it begins with, up to its next one. Two that are told of together may have a sentence each.
local function bullets(of: string): { [string]: string }
	local items: { string } = {}
	for _, line in string.split(of, "\n") do
		if string.sub(line, 1, 3) == "- `" then
			table.insert(items, line)
		elseif string.sub(line, 1, 2) == "  " and #items > 0 then
			items[#items] ..= " " .. line
		end
	end
	local out: { [string]: string } = {}
	for _, item in items do
		for name in string.gmatch(string.match(item, "^[^:]+") :: string, "`(%w+)`") do
			out[name] = item
		end
		for name in string.gmatch(item, "%. `(%w+)`: ") do
			out[name] = item
		end
	end
	return out
end

-- The keys of a table in a file's source, `local NAME = { key = true, ... }`.
local function keysIn(path: string, name: string): { string }
	local list = string.match(fs.readFile(path), `\nlocal {name}[^\n]-= (%b\{\})`) :: string
	local out: { [string]: any } = {}
	for key in string.gmatch(list, "(%w+) = ") do
		out[key] = true
	end
	return sorted(out)
end

-- The worlds that a test has made, itself or by a script.
local made: { any } = {}

local Rodustry = table.clone(Api)
for _, name in { "createWorld", "loadWorld" } do
	Rodustry[name] = function(...: any): any
		local world = Api[name](...)
		table.insert(made, world)
		return world
	end
end

-- Runs one of the page's scripts as it stands. `given` is what it takes to be there, and is what it leaves in globals after it,
-- and those of its own locals that are asked for.
local function run(code: string, given: { [string]: any }, locals: { string }?): { [string]: any }
	given.Rodustry = Rodustry
	given.require = function(path: string): any
		assert.equal(path, "path/to/src/api")
		return Rodustry
	end
	given.keepLocals = function(all: any)
		for name, value in all do
			given[name] = value
		end
	end
	local tail = {}
	for i, name in locals or {} do
		tail[i] = `{name} = {name}`
	end
	local bytes = luau.compile(`{code}\nkeepLocals(\{ {table.concat(tail, ", ")} \})`)
	luau.load(bytes, { debugName = "docs/API.md", environment = given })()
	return given
end

local function closing(body: () -> ()): () -> ()
	return function()
		local ok, err = xpcall(body, debug.traceback :: any)
		for _, world in made do
			world:close()
		end
		table.clear(made)
		if not ok then
			error(err, 0)
		end
	end
end

local SMALL = { map = { width = 40, height = 40, blocks = { { block = "core-shard", x = 10, y = 10 } } }, seed = 5 }

return keep({ Core, Vars }, {
	["the module's fields and a world's methods are the ones that the page has"] = closing(function()
		assert.equal(rows(under("## The module")), sorted(Api))
		local methods = {}
		for name, value in getmetatable(Rodustry.createWorld(SMALL)) do
			if type(value) == "function" then
				methods[name] = true
			end
		end
		-- The module's own, which stand in the same file.
		for _, name in { "create", "load", "mapSuits", "readMap", "useFiles", "banBlocks", "inGame" } do
			methods[name] = nil
		end
		assert.equal(rows(under("## A world")), sorted(methods))
	end),

	["each event is on the page with what it has, where it says that it comes, and none besides"] = function()
		for heading, path in
			{
				["## A world"] = "src/api/World.luau",
				["## Rounds: Hex PvP and Tower Defense"] = "src/api/Rounds.luau",
				["## The campaign"] = "src/api/Campaign.luau",
			}
		do
			-- A mode's and a campaign's come after what else they have, and after which of any world's don't come.
			local section, never = under(heading), nil :: string?
			if heading ~= "## A world" then
				never, section = string.match(section, "events, besides? those of any world %(but (.-)%)(.+)$")
				assert.truthy(never ~= nil, heading)
				local names = {}
				for name in string.gmatch(never :: string, "`(%w+)`") do
					table.insert(names, name)
				end
				assert.equal(names, { "teamOut", "roundOver" })
			end
			local said = bullets(section)
			local union = string.match(fs.readFile(path), "\nexport type Event =\n(.-)\n\n") :: string
			local count = 0
			for one in string.gmatch(union, "%b{}") do
				local kind = string.match(one, 'type: "(%w+)"') :: string
				count += 1
				assert.truthy(said[kind] ~= nil, kind)
				for field in string.gmatch(string.gsub(one, "type: ", ""), "(%w+): ") do
					local there = field == "tick"
						or string.find(said[kind], `%f[%w]{field}%f[%W]`) ~= nil
						-- "the same"
						or (string.match(kind, "^sector") ~= nil or kind == "saveBroken")
							and string.find(said.sectorStarted, `\`{field}\``, 1, true) ~= nil
					assert.truthy(there, `{kind}: {field}`)
				end
			end
			assert.truthy(count >= 7, heading)
			local known: { [string]: any } = {}
			for kind in string.gmatch(union, 'type: "(%w+)"') do
				known[kind] = true
			end
			assert.equal(sorted(said), sorted(known), heading)
		end
	end,

	["each option is on the page, and none besides"] = function()
		local options = under("## Options")
		local said: { [string]: any } = {}
		for name in bullets(options) do
			said[name] = true
		end
		for name in bullets(under("## Rounds: Hex PvP and Tower Defense")) do
			if table.find({ "config", "maps", "round" }, name) ~= nil then
				said[name] = true
			end
		end
		assert.equal(sorted(said), keysIn("src/api/World.luau", "OPTIONS"))
		local map: { [string]: any } = {}
		for names in string.gmatch(options, "\n  %- ([^:]+):") do
			for name in string.gmatch(names, "`(%w+)`") do
				map[name] = true
			end
		end
		assert.equal(sorted(map), keysIn("src/api/World.luau", "MAP"))
		local join: { [string]: any } = {}
		for list in string.gmatch(page, "world:join%((%b{})") do
			for name in string.gmatch(list, "(%w+)%??[ ,}=]") do
				join[name] = true
			end
		end
		join["true"] = nil
		for _, name in keysIn("src/api/World.luau", "JOIN") do
			assert.truthy(join[name], name)
			join[name] = nil
		end
		assert.equal(sorted(join), {})
	end,

	["each intent of the page is one, and has the fields that it says and no others"] = closing(function()
		local world = Rodustry.createWorld({ mode = "towerDefense", seed = 1 })
		world:join({ id = "1", name = "Ann", admin = true })
		-- One is only for who watches.
		world:join({ id = "2", name = "Ben", watches = { canStep = true } })
		world:step(60)
		-- What a field that isn't there gets, and one that is there but wrong doesn't.
		local function takes(name: string, field: string): boolean
			local ok, why = world:apply(if name == "watch" then "2" else "1", { type = name, [field] = print })
			assert.equal(ok, false)
			assert.truthy(string.find(why, "one of those in docs/API.md", 1, true) == nil, name)
			return why ~= `{name} has a field it can't have`
		end
		-- The server fills these in.
		local hidden = { snapshotID = true, unitID = true, dead = true, finalBatch = true }
		local count = 0
		local watch: { [string]: any } = {}
		for row in string.gmatch(under("## Intents"), "\n(| `[^\n]+ |)") do
			local first, fields = string.match(row, "^| ([^|]+) | (.*) |$")
			for name in string.gmatch(first :: string, "`(%w+)`") do
				if name == "type" or name == "packetsReceived" then
					-- The table's head, and one that is only for a client with deltas.
					continue
				end
				count += 1
				assert.equal(takes(name, "noSuchField"), false, name)
				for field in string.gmatch(fields :: string, "`(%w+)%?`") do
					assert.truthy(takes(name, field), `{name}: {field}`)
				end
				if name == "watch" then
					-- One of them has to be there, so none is said to be left out.
					for field in string.gmatch(string.split(fields :: string, ":")[1], "`(%w+)`") do
						assert.truthy(takes(name, field), `{name}: {field}`)
						watch[field] = true
					end
				end
				for _, param in if CallData[name] ~= nil then CallData[name][1].params else {} do
					local java, field = string.match(param, "^(%S+) (%S+)$")
					if java == "Player" and field ~= "other" or hidden[field :: string] then
						continue
					end
					assert.truthy(takes(name, field :: string), `{name}: {field}`)
					assert.truthy(string.find(fields :: string, "`" .. field :: string .. "%??`"), `{name}: {field}`)
				end
			end
		end
		assert.equal(count, 31)
		-- It is no call of upstream's, and says itself what it has.
		local _, has = world:apply("2", { type = "watch" })
		assert.equal(has, "watch has one of step, player and everything")
		assert.equal(sorted(watch), { "everything", "player", "step" })
		local _, whose = world:apply("1", { type = "watch", step = 1 })
		assert.truthy(whose ~= nil, "nobody who plays steps")
		for _, name in rows(under("## The campaign")) do
			assert.truthy(name == "type" or Campaign.takes(name), name)
		end
	end),

	["what one who watches may see has the fields that the page says and no others"] = closing(function()
		local world = Rodustry.createWorld(SMALL)
		world:join({ id = "1", name = "Ann" })
		world:join({ id = "2", name = "Ben", watches = {} })
		local fields = rows(under("## Watching"))
		for _, name in fields do
			assert.equal(
				(pcall(world.watch, world, "2", { [name] = if name == "player" then "1" else true })),
				true,
				name
			)
		end
		assert.equal((pcall(world.watch, world, "2", { noSuchField = true })), false)
		local list = string.match(fs.readFile("src/api/World.luau"), "\nlocal WATCHES[^\n]-= {(.-)}") :: string
		local taken = {}
		for name in string.gmatch(list, "(%w+) = ") do
			taken[name] = true
		end
		assert.equal(fields, sorted(taken))
	end),

	["each link goes to a heading of the page, and none says where on it that is"] = function()
		local slugs: { [string]: any } = {}
		local code = false
		for _, line in string.split(whole, "\n") do
			code = code ~= (string.match(line, "^%s*```") ~= nil)
			local heading = if code then nil else string.match(line, "^#+ (.+)$")
			if heading ~= nil then
				-- As GitHub makes them.
				local slug = string.gsub(string.gsub(string.lower(heading), "[^%w%- ]", ""), " ", "-")
				assert.equal(slugs[slug], nil, slug)
				slugs[slug] = true
			end
		end
		local count = 0
		for text, slug in string.gmatch(whole, "%[([^%]\n]+)%]%(#([^)]+)%)") do
			count += 1
			assert.truthy(slugs[slug], `{text}: {slug}`)
		end
		assert.truthy(count >= 60, `{count}`)
		-- Sections move.
		for _, way in { "above", "below" } do
			assert.equal(string.match(whole, `[%w%-]", {way}`), nil)
		end
	end,

	["the first script makes a world and closes it"] = closing(function()
		local said = {}
		run(string.match(page, "^.-```lua\n(.-)\n```") :: string, {
			print = function(...: any)
				table.insert(said, { ... })
			end,
		})
		assert.equal({ #made, made[1]:isClosed(), #said } :: any, { 1, true, 0 })
	end),

	["a game that a script wrote down is the same again"] = closing(function()
		local late, again = table.unpack(scripts(under("### Steps"), "lua"))
		local world = Rodustry.createWorld(SMALL)
		run(late, { world = world, ticksDue = 7, math = math })
		assert.equal(world:status().tick, 4)
		world:close()

		-- What stands above "Later" is one game, and what is under it the other.
		local later = string.find(again, "\n-- Later", 1, true) :: number
		local function begin(): any
			world = Rodustry.createWorld(SMALL)
			world:join({ id = "1", name = "Ann" })
			return { world = world, table = table }
		end
		local with = run(string.sub(again, 1, later), begin(), { "record", "step", "apply" })
		with.step(60, 4)
		assert.equal(with.apply("1", { type = "clientSnapshot", x = 90, y = 80 }), true)
		with.step(5)
		local hash = world:hash()
		world:close()
		local second = begin()
		assert.truthy(world:hash() ~= hash, "nothing has happened yet")
		second.record = with.record
		run(string.sub(again, later), second)
		assert.equal(world:hash(), hash)
	end),

	["the rounds' script plays both modes"] = closing(function()
		run(scripts(under("## Rounds: Hex PvP and Tower Defense"), "lua")[1], {})
		assert.equal({ #made, made[2]:status().round.mode } :: any, { 2, "towerDefense" })
	end),

	["the script for maps goes on with the save it made"] = hostcampaign.closing(closing(function()
		local map = buffer.fromstring(fs.readFile("upstream/mindustry/core/assets/maps/default/veins.msav"))
		local with = run(scripts(under("## Maps and saves"), "lua")[1], { data = map }, { "info", "why", "saved" })
		assert.equal({ with.info.name, tostring(with.why), #made } :: any, { "Veins", "nil", 2 })
		assert.equal(made[2]:isClosed(), false)
	end)),

	["the campaign's script is told what its owner can do, and keeps it"] = hostcampaign.closing(closing(function()
		local said: { any } = {}
		local with = run(scripts(under("## The campaign"), "lua")[1], {
			print = function(...: any)
				table.insert(said, { ... })
			end,
		}, { "world", "kept" })
		assert.equal(said, {
			{ false, "no base has the items that conveyor still needs" },
			{ false, "frozenForest can't be reached yet" },
		})
		-- What was kept is what the script begins with the next time.
		with.world:close()
		local again = Rodustry.createWorld({ campaign = { state = with.kept }, planets = { "serpulo" } })
		assert.equal(again:campaign().sector.name, "groundZero")
	end)),

	["the pack brings what it says"] = closing(function()
		local world = Rodustry.createWorld({
			map = { width = 20, height = 20, blocks = { { block = "dp-tin-wall", x = 5, y = 5 } } },
			packs = scripts(under("## Packs"), "json"),
			planets = { "serpulo" },
		})
		local pack = world:packs()[1]
		assert.equal({ pack.name, #pack.content, #pack.warnings } :: any, { "tin", 2, 0 })
	end),
})
