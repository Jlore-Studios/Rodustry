--!strict
-- Rodustry: original file (GPL-3.0).
-- Worlds made at random for tools/agree: some of tools/parity/fuzz's side by side in one, each a little world of its own theme with what it needs and what
-- happens in it, and bridges, belts and nodes between them. Then `more` orders to whatever stands there. The same seed is the same world.
local loader = require("../../bench/loader")
local json = require("../json")
local Rand = require("../../src/core/arc/math/Rand") :: any

local crowd = {}

type Object = { [string]: any }

-- Java's null in an order, which each side has its own of (order.luau).
crowd.NULL = table.freeze({ null = true })

-- Those of fuzz that make small worlds with a map of their own.
crowd.THEMES = string.split(
	"stacks stacks2 lines lines2 flows flows2 paylines paylines2 paylines5 assembling building building2 booms fixing cargo cores walls "
		.. "items ducts liquids pipes power beams crafters heat drills support turrets turrets2 payloads payloads5 units pads placing placing2 "
		.. "towers carrying control logic mix",
	" "
)

-- What takes power, with its size, what it needs and how much power a tick.
local TAKERS: { { block: string, size: number, power: number, items: { string }, liquid: string? } } = {
	{ block = "laser-drill", size = 3, power = 1.1, items = {}, liquid = "water" },
	{ block = "laser-drill", size = 3, power = 1.1, items = {} },
	{ block = "blast-drill", size = 4, power = 3, items = {}, liquid = "water" },
	{ block = "cryofluid-mixer", size = 2, power = 1, items = { "titanium" }, liquid = "water" },
	{ block = "silicon-smelter", size = 2, power = 0.5, items = { "coal", "sand" } },
	{ block = "plastanium-compressor", size = 2, power = 3, items = { "titanium" }, liquid = "oil" },
	{ block = "multi-press", size = 3, power = 1.8, items = { "coal" }, liquid = "water" },
	{ block = "water-extractor", size = 2, power = 1.5, items = {} },
	{ block = "spore-press", size = 2, power = 0.7, items = { "spore-pod" } },
	{ block = "coal-centrifuge", size = 2, power = 0.7, items = {}, liquid = "oil" },
}
local SOLAR = 1.6

-- A world of works whose power is just about enough: four grids of drills and crafters in full work on solar panels, with batteries that are given a
-- little now and then and run empty again. fuzz has none, and what goes on as if there were power shows here first. Not among those that a crowd
-- takes by itself, so that its seeds stay what they were: themes=dim.
function crowd.dim(seed: number): Object
	local rand = Rand.new(seed * 17 + 3)
	local tiles: { Object }, blocks: { Object }, actions: { Object } = {}, {}, {}
	for grid = 0, 3 do
		local cx, cy = 10 + grid % 2 * 21, 10 + grid // 2 * 21
		local points: { any }, batteries: { Object }, needs = {}, {}, 0
		local slots: { { number } } = {}
		for slot = 0, 8 do
			if slot ~= 4 then
				table.insert(slots, { cx + (slot % 3 - 1) * 7, cy + (slot // 3 - 1) * 7 })
			end
		end
		local function take(): (number, number)
			local at = table.remove(slots, rand:randomInt(#slots - 1) + 1) :: { number }
			table.insert(points, { at[1] - cx, at[2] - cy })
			return at[1], at[2]
		end
		for _ = 1, rand:randomInt(2, 4) do
			local kind = TAKERS[rand:randomInt(#TAKERS - 1) + 1]
			local x, y = take()
			local left, right = if kind.size == 2 then 1 else 2, if kind.size == 4 then 3 else 2
			needs += kind.power
			table.insert(blocks, { block = kind.block, x = x, y = y })
			if string.find(kind.block, "drill") then
				table.insert(tiles, { x = x - 1, y = y - 1, x2 = x + 2, y2 = y + 2, overlay = "ore-copper" })
			end
			for i, item in kind.items do
				table.insert(blocks, { block = "item-source", x = x - left, y = y + i - 1, config = { item = item } })
			end
			if kind.liquid ~= nil then
				table.insert(
					blocks,
					{ block = "liquid-source", x = x + right, y = y, config = { liquid = kind.liquid } }
				)
			end
			table.insert(blocks, { block = "item-void", x = x, y = y - left })
			table.insert(blocks, { block = "liquid-void", x = x + 1, y = y - left })
			if rand:randomInt(1) == 0 then
				local at = rand:randomInt(20, 500)
				table.insert(actions, { tick = at, ["do"] = "switched", x = x, y = y })
				table.insert(actions, { tick = at + rand:randomInt(1, 90), ["do"] = "switched", x = x, y = y })
			end
		end
		for _ = 1, math.clamp(math.round(needs / SOLAR), 1, 3) do
			local x, y = take()
			table.insert(blocks, { block = "solar-panel-large", x = x, y = y })
		end
		for _ = 1, rand:randomInt(1, 2) do
			if #slots > 0 then
				local x, y = take()
				table.insert(batteries, { block = "battery", x = x, y = y, power = rand:randomInt(40) / 1000 })
			end
		end
		table.move(batteries, 1, #batteries, #blocks + 1, blocks)
		for _, battery in batteries do
			for _ = 1, rand:randomInt(3, 6) do
				local record = table.clone(battery)
				record.power = rand:randomInt(40) / 1000
				table.insert(actions, { tick = rand:randomInt(10, 600), ["do"] = "fill", record = record })
			end
		end
		table.insert(blocks, { block = "power-node-large", x = cx, y = cy, config = { points = points } })
	end
	return { map = { floor = "stone", tiles = tiles }, blocks = blocks, actions = actions }
end

-- What a trickle runs through: belts of a kind, what stands between them, and where they end.
local TRICKLES = {
	{ "conveyor titanium-conveyor", "junction router sorter overflow-gate", "container item-void duo vault" },
	{ "conveyor armored-conveyor titanium-conveyor", "junction bridge-conveyor", "item-void container incinerator" },
	{ "duct armored-duct", "duct-router overflow-duct", "reinforced-container item-void" },
	{ "titanium-conveyor", "router", "core-shard item-void" },
}

-- A world of long belts that are given an item or a few now and then, so that they run empty, fall asleep and wake: fuzz's have sources and are full
-- all the time. The lines wind, cross and run into each other. themes=trickle.
function crowd.trickle(seed: number): Object
	local rand = Rand.new(seed * 19 + 11)
	local SIZE = 40
	local taken: { [number]: boolean }, blocks: { Object }, actions: { Object } = {}, {}, {}
	local function pick(of: string): string
		local words = string.split(of, " ")
		return words[rand:randomInt(#words - 1) + 1]
	end
	local ITEMS = "copper lead sand coal"
	for _ = 1, 14 do
		local kind = TRICKLES[rand:randomInt(#TRICKLES - 1) + 1]
		local x, y, turn = rand:randomInt(2, SIZE - 3), rand:randomInt(2, SIZE - 3), rand:randomInt(3)
		local line: { { number } } = {}
		for step = 1, rand:randomInt(8, 34) do
			if x < 1 or y < 1 or x > SIZE - 2 or y > SIZE - 2 or taken[y * SIZE + x] then
				break
			end
			taken[y * SIZE + x] = true
			if step > 1 and rand:randomInt(5) == 0 then
				turn = (turn + (if rand:randomInt(1) == 0 then 1 else 3)) % 4
			end
			local between = step > 2 and rand:randomInt(14) == 0
			table.insert(
				blocks,
				{ block = pick(if between then kind[2] else kind[1]), x = x, y = y, rotation = turn, team = nil }
			)
			table.insert(line, { x, y })
			x += if turn == 0 then 1 elseif turn == 2 then -1 else 0
			y += if turn == 1 then 1 elseif turn == 3 then -1 else 0
		end
		-- another line may be there, which it runs into then
		local block = pick(kind[3])
		local far = if block == "vault" or block == "core-shard" then 1 else 0
		local free = #line > 0 and x - far >= 1 and y - far >= 1 and x + far + 1 < SIZE and y + far + 1 < SIZE
		for dx = -far, far + 1 do
			for dy = -far, far + 1 do
				free = free and not taken[(y + dy) * SIZE + x + dx]
			end
		end
		if free then
			for dx = -far, far + 1 do
				for dy = -far, far + 1 do
					taken[(y + dy) * SIZE + x + dx] = true
				end
			end
			table.insert(blocks, { block = block, x = x, y = y })
		end
		local at = rand:randomInt(1, 60)
		while #line > 0 and at < 4000 do
			local where = line[rand:randomInt(math.max(#line // 2, 1) - 1) + 1]
			table.insert(
				actions,
				{
					tick = at,
					["do"] = "given",
					x = where[1],
					y = where[2],
					item = pick(ITEMS),
					amount = rand:randomInt(1, 4),
				}
			)
			at += rand:randomInt(5, 160)
		end
	end
	return { map = { floor = "stone", tiles = {} }, blocks = blocks, actions = actions }
end

-- One world of fuzz's, as it would have written it to its file, or a parity scenario from its own.
function crowd.one(theme: string, seed: number): Object
	local text: string? = nil
	local fs = require("@lune/fs")
	if string.find(theme, "%.json$") then
		return json.decode(fs.readFile(theme), { null = crowd.NULL }) :: any
	end
	loader.new("native", nil, {
		["@lune/process"] = { args = { theme, tostring(seed), "1" }, env = {}, exit = function() end },
		["@lune/fs"] = {
			readFile = fs.readFile,
			writeDir = function() end,
			writeFile = function(_path: string, what: string)
				text = what
			end,
		},
	})("tools/parity/fuzz")
	return json.decode(text :: string, { null = crowd.NULL }) :: any
end

local SENSED = string.split(
	"progress efficiency totalItems totalLiquids totalPower copper sand water health enabled powerNetStored powerNetSatisfaction powerNetIn powerNetOut "
		.. "shooting timescale rotation heat firstItem payloadCount ammo shootX shootY range config controlled itemCapacity dead team x size maxHealth",
	" "
)
-- Rules that a processor may set, with what to. Those from buildSpeed on are a team's.
local SET: { { any } } = {
	{ "solarMultiplier", 0, 0.3, 1, 2 },
	{ "lighting", "true", "false" },
	{ "ambientLight", "%000000ff", "%00000000", "%00000080" },
	{ "unitCap", 0, 2, 20 },
	{ "dropZoneRadius", 0, 20 },
	{ "ban", "@dagger", "@flare", "@mono", "@duo", "@mace", "@poly" },
	{ "unban", "@dagger", "@flare", "@mono", "@duo", "@mace", "@poly" },
	{ "buildSpeed", 0.5, 1, 4 },
	{ "unitBuildSpeed", 0, 0.5, 1, 4 },
	{ "unitCost", 0, 0.5, 1, 2 },
	{ "unitDamage", 0.5, 1, 2 },
	{ "unitHealth", 0.5, 1, 2 },
	{ "blockHealth", 0.5, 1, 2 },
	{ "blockDamage", 0, 1, 2 },
	{ "unitMineSpeed", 0, 1, 3 },
}

local OWN = 8

-- Two to four world processors into one of fuzz's worlds, which look at its buildings, set their items, liquids, power and team, switch them,
-- change the rules and put blocks: all of it among the buildings' updates, where nothing else reaches. Their places in it are in < >, for shift().
local function ruling(one: Object, seed: number)
	local rand = Rand.new(seed * 31 + 7)
	local records = one.blocks or {}
	if #records == 0 then
		return
	end
	local function pick(from: { any }): any
		return from[rand:randomInt(#from - 1) + 1]
	end
	local function free(): (number?, number?)
		for _ = 1, 200 do
			local x, y = rand:randomInt(41), rand:randomInt(41)
			local near = false
			for _, r in records do
				near = near or (math.abs(r.x - x) <= 5 and math.abs(r.y - y) <= 5)
			end
			if not near then
				return x, y
			end
		end
		return nil, nil
	end
	local function item(): string
		return pick({
			"copper",
			"lead",
			"sand",
			"coal",
			"titanium",
			"silicon",
			"graphite",
			"scrap",
			"metaglass",
			"thorium",
		})
	end
	local made = {}
	for _ = 1, rand:randomInt(2, 4) do
		local x, y = free()
		if x == nil then
			break
		end
		local lines = { `setrate {pick({ 3, 10, 40 })}` }
		for _ = 1, rand:randomInt(8, 16) do
			local r = pick(records)
			table.insert(lines, `getblock building b <{r.x} {r.y}>`)
			for _ = 1, rand:randomInt(1, 3) do
				local what = rand:randomInt(17)
				if what <= 2 then
					table.insert(lines, `sensor r b @{pick(SENSED)}`)
					table.insert(lines, `op add sum sum r`)
				elseif what == 3 then
					-- what was read changes what goes on
					table.insert(lines, `sensor r b @{pick(SENSED)}`)
					table.insert(lines, `op mul r r 10`)
					table.insert(lines, `op mod r r 9`)
					table.insert(lines, `setprop @{item()} b r`)
				elseif what <= 5 then
					table.insert(lines, `setprop @{item()} b {pick({ 0, 1, 5, 20 })}`)
				elseif what == 6 then
					local liquid = pick({ "water", "slag", "oil", "cryofluid", "hydrogen", "ozone", "arkycite" })
					table.insert(lines, `setprop @{liquid} b {pick({ 0, 1, 10, 100 })}`)
				elseif what == 7 then
					table.insert(lines, `setprop @totalPower b {pick({ 0, 5, 500, 5000 })}`)
				elseif what == 8 then
					table.insert(lines, `setprop @health b {pick({ 20, 60, 100, 5000 })}`)
				elseif what == 9 then
					table.insert(lines, `control enabled b {rand:randomInt(1)} 0 0 0`)
				elseif what == 10 then
					table.insert(lines, `control config b @{pick({ item(), item(), "dagger", "water" })} 0 0 0`)
				elseif what == 11 or what == 12 then
					local of = rand:randomInt(#SET - 1) + 1
					local rule = SET[of]
					local to = rule[rand:randomInt(#rule - 2) + 2]
					table.insert(lines, `setrule {rule[1]} {to} {if of >= OWN then "@sharded" else 0} 0 0 0`)
				elseif what == 13 then
					local floor = pick({ "sand-floor", "stone", "hotrock", "shallow-water", "grass", "tar", "ice" })
					table.insert(lines, `setblock floor @{floor} <{r.x} {r.y}> @derelict 0`)
				elseif what == 14 then
					local ore = pick({ "ore-copper", "ore-lead", "ore-coal", "air" })
					table.insert(lines, `setblock ore @{ore} <{r.x} {r.y}> @derelict 0`)
				elseif what == 15 then
					local unit, team = pick({ "dagger", "flare", "poly", "nova" }), pick({ "sharded", "crux" })
					table.insert(lines, `spawn @{unit} <{r.x} {r.y}> 90 @{team} u`)
					table.insert(lines, `status false {pick({ "burning", "freezing", "overdrive" })} u 5`)
					table.insert(lines, `setprop @health u {pick({ 10, 200 })}`)
				elseif what == 16 then
					local team = pick({ "sharded", "crux", "derelict" })
					table.insert(lines, `explosion @{team} <{r.x} {r.y}> 3 {pick({ 5, 60 })} true true false`)
				elseif rand:randomInt(2) == 0 then
					local team = pick({ "sharded", "sharded", "crux" })
					table.insert(lines, `setblock block @{r.block} <{r.x} {r.y}> @{team} {rand:randomInt(3)}`)
				else
					table.insert(lines, `setprop @team b @{pick({ "sharded", "sharded", "crux" })}`)
				end
			end
			table.insert(lines, `wait {pick({ 0, 0.02, 0.1, 0.3 })}`)
		end
		table.insert(
			made,
			{ block = "world-processor", x = x, y = y, config = { code = table.concat(lines, "\n"), links = nil } }
		)
	end
	-- all found first, for they stand apart from the others and not from each other
	for _, r in made do
		table.insert(records, r)
	end
end

-- What moves with its world, in an order's arguments: tiles, places and the units and players that are counted.
type Offsets = { x: number, y: number, units: number, players: number, team: (string) -> string }

local function moved(value: any, by: Offsets): any
	if type(value) ~= "table" or value == crowd.NULL then
		return value
	end
	local kind, inner = next(value)
	if kind == "build" or kind == "tile" or kind == "vec" or kind == "unitOf" or kind == "pos" then
		return { [kind] = { inner[1] + by.x, inner[2] + by.y } }
	elseif kind == "positions" then
		local out = {}
		for i, at in inner do
			out[i] = { at[1] + by.x, at[2] + by.y }
		end
		return { positions = out }
	elseif kind == "placed" then
		return { placed = inner + by.units }
	elseif kind == "ids" then
		local out = {}
		for i, id in inner do
			out[i] = id + by.units
		end
		return { ids = out }
	elseif kind == "player" or kind == "playerUnit" then
		return { [kind] = inner + by.players }
	elseif kind == "team" then
		return { team = by.team(inner) }
	end
	return value
end

local WORLD_PLACES = { requestDropPayload = { 2, 3 } }

local function shift(record: Object, by: Offsets): Object
	local out: Object = table.clone(record)
	if out.x ~= nil and out.y ~= nil then
		out.x += by.x
		out.y += by.y
	end
	if out.x2 ~= nil then
		out.x2 += by.x
	end
	if out.y2 ~= nil then
		out.y2 += by.y
	end
	if out.block == "world-processor" and type(out.config) == "table" and out.config.code ~= nil then
		out.config = table.clone(out.config)
		out.config.code = string.gsub(out.config.code, "<(%d+) (%d+)>", function(x: string, y: string): string
			return `{(tonumber(x) :: number) + by.x} {(tonumber(y) :: number) + by.y}`
		end)
	end
	for _, field in { "mine", "moveTo" } do
		if out[field] ~= nil then
			out[field] = { out[field][1] + by.x, out[field][2] + by.y }
		end
	end
	if out.plans ~= nil then
		local plans = {}
		for i, plan in out.plans do
			plans[i] = shift(plan, by)
		end
		out.plans = plans
	end
	if out.args ~= nil then
		local args = {}
		local places = WORLD_PLACES[out.name]
		for i, arg in out.args do
			args[i] = if places ~= nil and i == places[1]
				then arg + by.x * 8
				elseif places ~= nil and i == places[2] then arg + by.y * 8
				else moved(arg, by)
		end
		out.args = args
	end
	if type(out.unit) == "number" then
		out.unit += by.units
	end
	if type(out.player) == "number" then
		out.player += by.players
	end
	if out.set ~= nil and out.set.x ~= nil and out.set.y ~= nil then
		out.set = table.clone(out.set)
		out.set.x += by.x * 8
		out.set.y += by.y * 8
	end
	out.config, out.p1, out.attack, out.on =
		moved(out.config, by), moved(out.p1, by), moved(out.attack, by), moved(out.on, by)
	out.team = if out.team ~= nil then by.team(out.team) else nil
	return out
end

-- Things that happen to what stands at a tile.
local COMMON = string.split(
	"hurt hurt healed killed filled filled filled emptied taken team boosted boosted slowed slowed switched switched drained turned suppressed carried away linked blast put",
	" "
)

export type Target = { x: number, y: number, block: string, team: string, size: number }

-- So many orders to those, in `updates` of them. With `bursts` a few at a time come to the same spot within a few updates, since what goes wrong
-- when two things happen to neighbors hardly ever does when each happens anywhere at any time.
function crowd.more(
	seed: number,
	targets: { Target },
	count: number,
	updates: number,
	width: number,
	height: number,
	bursts: boolean?
): { [number]: { Object } }
	local rand = Rand.new(seed * 31 + 7)
	local out: { [number]: { Object } } = {}
	local UNITS = string.split(
		"dagger flare horizon poly mono crawler fortress zenith nova mace atrax mega quasar elude stell merui locus oct quad",
		" "
	)
	local function add(at: number, what: Object)
		at = math.clamp(at, 1, updates)
		out[at] = out[at] or {}
		table.insert(out[at], what)
	end
	local function any(): Target
		return targets[rand:randomInt(#targets - 1) + 1]
	end
	local spot: { Target }, left, began = {}, 0, 0
	for _ = 1, count do
		local at, target
		if bursts then
			if left == 0 then
				local middle = any()
				spot, left, began = {}, rand:randomInt(3, 12), rand:randomInt(1, updates)
				for _, one in targets do
					if math.max(math.abs(one.x - middle.x), math.abs(one.y - middle.y)) <= 2 then
						table.insert(spot, one)
					end
				end
			end
			left -= 1
			at, target = began + rand:randomInt(40), spot[rand:randomInt(#spot - 1) + 1]
		else
			at, target = rand:randomInt(1, updates), any()
		end
		local what: Object = { x = target.x, y = target.y }
		if rand:randomInt(9) == 0 then
			-- somebody comes
			what["do"] = "come"
			what.type = UNITS[rand:randomInt(#UNITS - 1) + 1]
			what.team = if rand:randomInt(1) == 0 then "crux" else target.team
			what.x = math.clamp(target.x + rand:randomInt(-6, 6), 0, width - 1)
			what.y = math.clamp(target.y + rand:randomInt(-6, 6), 0, height - 1)
			if what.team == target.team and rand:randomInt(1) == 0 then
				what.type = "poly"
				local other = any()
				what.plan = if rand:randomInt(2) == 0
					then { x = target.x, y = target.y, breaking = true }
					else { x = target.x, y = target.y, rotation = rand:randomInt(3), block = other.block }
			end
		else
			local kind = COMMON[rand:randomInt(#COMMON - 1) + 1]
			what["do"] = kind
			if kind == "hurt" then
				what.part = rand:randomInt(1, 9) / 10
			elseif kind == "filled" then
				what.most = rand:randomInt(1, 30)
			elseif kind == "taken" then
				what.amount = rand:randomInt(1, 20)
			elseif kind == "team" then
				what.team = if rand:randomInt(1) == 0 then "derelict" else "crux"
				-- and back, for the most part
				if rand:randomInt(3) > 0 then
					add(at + rand:randomInt(1, 200), { ["do"] = "team", x = what.x, y = what.y, team = target.team })
				end
			elseif kind == "boosted" then
				what.by, what.ticks = rand:randomInt(3, 6) / 2, rand:randomInt(2, 200)
			elseif kind == "slowed" then
				what.by, what.ticks = rand:randomInt(9) / 10, rand:randomInt(2, 200)
			elseif kind == "switched" then
				if rand:randomInt(3) > 0 then
					add(at + rand:randomInt(1, 200), table.clone(what))
				end
			elseif kind == "drained" then
				what.amount = 10 ^ rand:randomInt(1, 5)
			elseif kind == "suppressed" then
				what.ticks = rand:randomInt(10, 300)
			elseif kind == "turned" then
				what.by = if rand:randomInt(1) == 0 then 1 else -1
			elseif kind == "carried" then
				add(at + rand:randomInt(1, 60), { ["do"] = "dropped" })
			elseif kind == "away" or kind == "killed" then
				if rand:randomInt(3) > 0 then
					add(at + rand:randomInt(1, 200), {
						["do"] = "put",
						x = what.x,
						y = what.y,
						block = target.block,
						team = target.team,
						rotation = rand:randomInt(3),
					})
				end
			elseif kind == "linked" then
				local to = any()
				what.to = { to.x, to.y }
				if rand:randomInt(3) > 0 then
					what.to = { what.x + rand:randomInt(-4, 4), what.y + rand:randomInt(-4, 4) }
				end
			elseif kind == "blast" then
				what.radius, what.amount = rand:randomInt(1, 5), 10 ^ rand:randomInt(1, 3)
			elseif kind == "put" then
				-- another one over it, or beside it
				what.block, what.team, what.rotation = any().block, target.team, rand:randomInt(3)
				if rand:randomInt(1) == 0 then
					what.x += target.size
				end
			end
		end
		add(at, what)
	end
	return out
end

local TEAMS = { "sharded", "crux", "malis", "green", "blue" }

-- `across` by `across` of fuzz's worlds, of these themes or any.
-- With `processors`, world processors meddle in each of them.
-- With `seed` alone and a `theme`, the one world that tools/parity/fuzz makes of them, which Java can be asked about.
function crowd.make(
	seed: number,
	across: number,
	themes: { string }?,
	more: number,
	updates: number,
	theme: string?,
	processors: boolean?,
	bursts: boolean?
): any
	local rand = Rand.new(seed)
	local from = themes or crowd.THEMES
	local ground: { Object }, blocks: { Object } = {}, {}
	local first: { Object }, orders: { [number]: { Object } } = {}, {}
	local rules: Object =
		{ waves = false, waveTimer = false, canGameOver = false, derelictRepair = true, pvpAutoPause = false }
	local names = {}
	-- with five teams or more others are asked for who is near (Teams.MANY)
	local many = rand:randomInt(3) == 0 and theme == nil
	across = if theme ~= nil then 1 else across
	local parts: { { name: string, one: Object } } = {}
	local CELL = 42
	for i = 0, across * across - 1 do
		local name = theme or from[rand:randomInt(#from - 1) + 1]
		local place = if theme ~= nil then seed else seed * 100 + i
		local one = if name == "dim"
			then crowd.dim(place)
			elseif name == "trickle" then crowd.trickle(place)
			else crowd.one(name, place)
		if processors then
			ruling(one, place)
			rules.allowEditWorldProcessors = true
		end
		table.insert(parts, { name = name, one = one })
		CELL = math.max(CELL, one.map.width or 0, one.map.height or 0)
	end
	local size = across * CELL
	local units: { Object } = {}
	local unitCount, playerCount = 0, 0
	for i = 0, across * across - 1 do
		local name, one = parts[i + 1].name, parts[i + 1].one
		if name == "dim" then
			-- from too little to a bit more than enough
			rules.solarMultiplier = 0.7 + (seed % 9) * 0.05
		end
		table.insert(names, name)
		if theme ~= nil then
			-- a scenario of parity has rules that no world begins with
			local later: Object = {}
			for rule, value in one.rules or {} do
				if type(value) == "table" or rule == "planet" then
					later[rule] = value
				else
					rules[rule] = value
				end
			end
			if next(later) ~= nil then
				table.insert(first, { ["do"] = "rules", rules = later })
			end
		end
		local own = if many then TEAMS[i % #TEAMS + 1] else "sharded"
		local by: Offsets = {
			x = i % across * CELL,
			y = i // across * CELL,
			units = unitCount,
			players = playerCount,
			team = function(of: string): string
				return if of == "sharded" then own else of
			end,
		}
		table.insert(ground, {
			x = by.x,
			y = by.y,
			x2 = by.x + CELL - 1,
			y2 = by.y + CELL - 1,
			floor = one.map.floor,
		})
		for _, tile in one.map.tiles or {} do
			local t = shift(tile, by)
			if t.block ~= nil then
				table.insert(blocks, { block = t.block, x = t.x, y = t.y, team = "derelict" })
			end
			table.insert(ground, { x = t.x, y = t.y, x2 = t.x2, y2 = t.y2, floor = t.floor, overlay = t.overlay })
		end
		for _, record in one.blocks or {} do
			local r = shift(record, by)
			r.team = r.team or own
			table.insert(blocks, { block = r.block, x = r.x, y = r.y, rotation = r.rotation, team = r.team })
			table.insert(first, { ["do"] = "fill", record = r })
		end
		for _, record in one.units or {} do
			local r = shift(record, by)
			r.team = r.team or own
			table.insert(units, { ["do"] = "unit-put", record = r })
			unitCount += 1
		end
		for _, action in one.actions or {} do
			-- The rules are everybody's: only a theme that is about them changes them.
			local left = action["do"] == "rules" and string.sub(name, 1, 5) ~= "ruled"
			if action["do"] == "reload" or left or action.name == "setMapArea" then
				continue
			end
			local a = shift(action, by)
			if a.record ~= nil then
				a.record = shift(a.record, by)
				a.record.team = a.record.team or own
			end
			if a["do"] == "player" and a.player == nil then
				a.team = own
				playerCount += 1
			elseif a["do"] == "place" then
				a.team = a.team or own
			end
			-- what holds four worlds goes on for longer than one
			local at = math.min(updates, a.tick)
			a.tick = nil
			orders[at] = orders[at] or {}
			table.insert(orders[at], a)
		end
	end
	table.move(units, 1, #units, #first + 1, first)
	local targets: { Target } = {}
	for _, record in blocks do
		if record.team ~= "derelict" then
			table.insert(targets, { x = record.x, y = record.y, block = record.block, team = record.team, size = 1 })
		end
	end
	for at, list in crowd.more(seed, targets, more, updates, size, size, bursts) do
		orders[at] = orders[at] or {}
		table.move(list, 1, #list, #orders[at] + 1, orders[at])
	end
	return {
		about = table.concat(names, " "),
		made = { width = size, height = size, floor = "stone", ground = ground, blocks = blocks },
		mode = "survival",
		rules = rules,
		seed = seed,
		first = first,
		orders = orders,
	}
end

-- Landing pads around the core of a sector, with water and belts or without, and what other sectors send there, which changes: orders for the
-- first update and those after it.
function crowd.pads(seed: number, updates: number): ({ Object }, { [number]: { Object } })
	local rand = Rand.new(seed * 13 + 5)
	local first: { Object }, orders: { [number]: { Object } } = {}, {}
	local ITEMS = { "copper", "lead", "sand", "coal" }
	local function item(): string
		return ITEMS[rand:randomInt(#ITEMS - 1) + 1]
	end
	local function put(block: string, x: number, y: number, rotation: number?, config: any?)
		table.insert(first, { ["do"] = "put", near = true, block = block, x = x, y = y, rotation = rotation or 0 })
		if config ~= nil then
			local record = { block = block, x = x, y = y, config = config }
			table.insert(first, { ["do"] = "fill", near = true, record = record })
		end
	end
	local function imports(): Object
		local rates: Object = {}
		for _, name in ITEMS do
			rates[name] = ({ 0, 5, 40, 200 })[rand:randomInt(3) + 1]
		end
		return { ["do"] = "imported", rates = rates }
	end
	table.insert(first, imports())
	local spots: { { number } } = {}
	for _, y in { -14, -8, 8, 14 } do
		for _, x in { -14, 0, 14 } do
			table.insert(spots, { x, y })
			put("landing-pad", x, y, 0, { item = item() })
			if rand:randomInt(4) > 0 then
				put("liquid-source", x - 2, y, 0, { liquid = "water" })
			end
			local to = rand:randomInt(3)
			if to > 0 then
				for i = 3, 5 do
					put(if to == 1 then "conveyor" else "titanium-conveyor", x + i, y)
				end
				put(if to == 3 then "container" else "item-void", x + 6, y)
			end
		end
	end
	for _ = 1, updates // 12 do
		local at = spots[rand:randomInt(#spots - 1) + 1]
		local what: Object = { near = true, x = at[1], y = at[2] }
		local kind = rand:randomInt(9)
		if kind <= 1 then
			what = imports()
		elseif kind == 2 then
			what["do"], what.record =
				"fill", { block = "landing-pad", x = at[1], y = at[2], config = { item = item() } }
		elseif kind == 3 then
			what["do"] = "switched"
		elseif kind == 4 then
			what["do"] = "emptied"
		elseif kind == 5 then
			what["do"] = "away"
		elseif kind <= 7 then
			what["do"], what.block, what.rotation, what.team = "put", "landing-pad", 0, "sharded"
		elseif kind == 8 then
			what["do"], what.by, what.ticks = "slowed", 0.5, rand:randomInt(10, 200)
		else
			-- where its belt began
			what["do"], what.x = "away", at[1] + 3
		end
		local update = rand:randomInt(1, updates)
		orders[update] = orders[update] or {}
		table.insert(orders[update], what)
	end
	return first, orders
end

return crowd
