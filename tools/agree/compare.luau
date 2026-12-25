--!strict
-- Rodustry: original file (GPL-3.0).
-- Holds two worlds to each other, each played by a set of modules of its own (side.luau): every field of every building, unit, bullet and
-- other entity, the power graphs, the teams, the rules, the ground and the random state, to the bit. Both are walked together, so that nothing is
-- written down unless it differs. What leads from one of them to another (a unit's target, a building beside it) counts by what it is and its id.
export type Side = { load: (path: string) -> any, world: any }

export type Difference = { of: string, path: string, plain: string, quick: string }

-- What only the port has, to be quick: what is kept, who waits for whom, and where one is in a list. Two worlds that agree may differ there, as one
-- of them rests and the other doesn't.
local KEEPS = {
	-- of a building
	index__build = true,
	watch = true,
	watchKinds = true,
	followers = true,
	openers = true,
	near = true,
	linksAt = true,
	belt = true,
	tail = true,
	trusts = true,
	flow = true,
	watchLess = true,
	flowSlot = true,
	flowAway = true,
	pours = true,
	follows = true,
	onto = true,
	mark = true,
	-- which a set makes when it is first gone through
	iterator1 = true,
	iterator2 = true,
	giver = true,
	boostedOnes = true,
	askedOf = true,
	askedFrom = true,
	askedAt = true,
	askedBlock = true,
	askedSide = true,
	flowClass = true,
	flowSuits = true,
	itemsAway = true,
	idsAway = true,
	xsAway = true,
	ysAway = true,
}

-- What differs and does no harm, each with why.
local HARMLESS: { [string]: boolean } = {
	-- Only its shield goes by that, in its own update, and a processor's sensor settles it.
	["force-projector method.range"] = true,
	-- What an unloader last asked and got no use of. It is written anew before it is read, and what makes it true wakes one that rests.
	["unloader.possibleBlocks[].canLoad"] = true,
}

local MOST = 60
local DEPTH = 7

-- Methods without an argument by which others read a building on a server. How warm it is, only what is drawn goes by, and
-- how far it has come a processor asks by its sensor.
local READ = {
	"getPowerProduction",
	"fraction",
	"status",
	"isShooting",
	"range",
	"shouldConsume",
}
local turn = 0

local compare = {}

-- And what an unloader keeps of a building beside it (Unloader.luau).
local STAT = {}
for _, key in string.split("items held gives asks filter most takes room simply plainly rank", " ") do
	STAT[key] = true
end

-- What a table is, if it is a thing of its own that others only lead to, or nil.
local function named(value: any): string?
	local class = getmetatable(value)
	if class == nil then
		if type(rawget(value, "name")) == "string" and type(rawget(value, "ordinal")) == "number" then
			return value.name
		end
		return nil
	elseif type(value.getContentType) == "function" then
		return `{value.name or "content"} {value.id}`
	elseif
		type(value.floor) == "function"
		and type(value.build) ~= "function"
		and type(value.getLinkedTiles) == "function"
	then
		return `tile {value.x}, {value.y}`
	elseif rawget(value, "block") ~= nil and type(value.updateTile) == "function" then
		local tile = value.tile
		return `{value.block.name}{if tile ~= nil then ` at {tile.x}, {tile.y}` else ""}`
	elseif type(value.graphID) == "number" and type(value.all) == "table" then
		return `graph {value.graphID}`
	elseif type(value.id) == "number" and type(value.rules) == "function" and type(value.name) == "string" then
		return `team {value.id}`
	elseif type(value.id) == "number" and type(value.classId) == "function" then
		return `{if value.block ~= nil
			then value.block.name
			elseif value.type ~= nil then tostring(value.type.name or value.type.id)
			else "entity"} {value.id}`
	end
	return nil
end
compare.named = named

local function text(value: any): string
	if type(value) == "table" then
		return named(value) or "a table"
	elseif type(value) == "number" then
		return string.format("%.17g", value)
	elseif type(value) == "buffer" then
		return `{buffer.len(value)} bytes`
	end
	return tostring(value)
end

export type Compared = {
	differences: { Difference },
	count: number,
	-- By kind and field: how many differ there.
	kinds: { [string]: number },
	-- How many that do no harm are in a save all the same, and so in the hash.
	saved: number,
}

function compare.sides(plain: Side, quick: Side, ignore: { [string]: boolean }?, both: boolean?): Compared
	local out: Compared = { differences = {}, count = 0, kinds = {}, saved = 0 }
	local of, kind = "", ""
	-- Whether both of a building stand still.
	local still = false
	-- Whether they are boosted.
	local boosted = false

	local function differs(path: string, a: any, b: any)
		local field = `{kind}{(string.gsub(path, "%[%d+%]", "[]"))}`
		-- With less coolant than an update takes, this goes by how long its last update was. It asks its coolant itself, and the next update writes
		-- this anew before anyone reads it, also after a load.
		if field == "force-projector.optionalEfficiency" and a > 0 and b > 0 then
			out.saved += 1
			return
		end
		if
			HARMLESS[field]
			-- Two versions of the game don't have all the same fields.
			or (both and (a == nil or b == nil))
			-- What it could do with less of a liquid than an update takes, which goes by how long the update is. What it is matters only to one that turns
			-- or builds by it, and that doesn't rest then. The others ask whether there is any.
			or (still and path == ".potentialEfficiency" and a > 0 and b > 0)
			-- An empty belt doesn't count towards its sleep while it is boosted. One that was in BeltFlow's lists as the boost came has its count from
			-- before until its rest is over, which is before the boost is.
			or (boosted and path == ".sleepTime" and a == 0)
			or ignore ~= nil and (ignore[field] or ignore[`*{(string.gsub(path, "%[%d+%]", "[]"))}`])
		then
			return
		end
		out.count += 1
		out.kinds[field] = (out.kinds[field] or 0) + 1
		if #out.differences < MOST and out.kinds[field] <= 3 then
			table.insert(out.differences, { of = of, path = path, plain = text(a), quick = text(b) })
		end
	end

	local walk: (a: any, b: any, path: string, depth: number) -> ()
	-- One value of each.
	local function one(a: any, b: any, path: string, key: any, depth: number)
		local kindA, kindB = type(a), type(b)
		if kindA == "function" or kindB == "function" or kindA == "userdata" or kindA == "thread" then
			return
		elseif kindA ~= "table" or kindB ~= "table" then
			if a == b or (a ~= a and b ~= b) or ((a == nil or a == false) and (b == nil or b == false)) then
				return
			elseif kindA == "buffer" and kindB == "buffer" then
				if buffer.tostring(a) == buffer.tostring(b) then
					return
				end
			elseif kindA == "vector" and kindB == "vector" then
				if a == b then
					return
				end
			end
			differs(if type(key) == "number" then `{path}[{key}]` else `{path}.{tostring(key)}`, a, b)
			return
		end
		local nameA, nameB = named(a), named(b)
		if nameA ~= nil or nameB ~= nil then
			if nameA ~= nameB then
				differs(if type(key) == "number" then `{path}[{key}]` else `{path}.{tostring(key)}`, a, b)
			end
			return
		elseif depth < DEPTH then
			walk(a, b, if type(key) == "number" then `{path}[{key}]` else `{path}.{tostring(key)}`, depth + 1)
		end
	end

	function walk(a: any, b: any, path: string, depth: number)
		-- A Seq holds what it holds, and what lies behind that is nobody's.
		local size = rawget(a, "size")
		if type(size) == "number" and type(rawget(a, "items")) == "table" and type(rawget(b, "items")) == "table" then
			if size ~= rawget(b, "size") then
				differs(`{path}.size`, size, rawget(b, "size"))
				return
			end
			for i = 1, size do
				one(a.items[i], b.items[i], path, i, depth)
			end
			return
		end
		local stat = rawget(a, "canUnload") ~= nil and rawget(a, "loadFactor") ~= nil
		local weapon = rawget(a, "weapon")
		local function keeps(key: any): boolean
			return type(key) == "table"
				or KEEPS[key]
				or (stat and STAT[key])
				-- Of a weapon that doesn't turn, which way it was last to is written only when it shoots (Ranks.luau, whose header says so).
				or (key == "targetRotation" and weapon ~= nil and not weapon.rotate)
				-- the side that a conveyor's last giver is on
				or (key == "side" and rawget(a, "block") ~= nil)
		end
		-- What one doesn't have itself is its class's, as whoever reads it finds it.
		for key, value in next, a do
			if not keeps(key) then
				one(value, b[key], path, key, depth)
			end
		end
		for key, value in next, b do
			if rawget(a, key) == nil and not keeps(key) then
				one(a[key], value, path, key, depth)
			end
		end
	end

	local function start(what: string, name: string, a: any, b: any)
		of, kind = name, what
		walk(a, b, "", 1)
	end

	local A, B = plain.load("src/core/gen/Groups"), quick.load("src/core/gen/Groups")
	local IdleA, IdleB = plain.load("src/core/entities/Idle"), quick.load("src/core/entities/Idle")
	local VarsA, VarsB = plain.load("src/core/Vars"), quick.load("src/core/Vars")

	-- The random state and the clock.
	for _, path in { "src/core/arc/math/Mathf", "src/core/logic/GlobalVars" } do
		start("rand", path, plain.load(path).rand, quick.load(path).rand)
	end
	local TimeA, TimeB = plain.load("src/core/arc/util/Time"), quick.load("src/core/arc/util/Time")
	of, kind = "the world", "world"
	one(TimeA.time, TimeB.time, "", "time", 1)
	one(
		plain.load("src/core/entities/EntityGroup").lastId,
		quick.load("src/core/entities/EntityGroup").lastId,
		"",
		"lastId",
		1
	)

	-- What a processor reads of each building, and others by its methods, before anything is settled: whoever is asked has to see to that. The first
	-- one asked may settle it for the others, so it is another each time.
	turn += 1
	local sensorsA = plain.load("src/core/logic/LAccess").senseable
	local sensorsB = quick.load("src/core/logic/LAccess").senseable
	local buildsA, buildsB = A.build.array, B.build.array
	for i = 1, math.min(buildsA.size, buildsB.size) do
		local a, b = buildsA.items[i], buildsB.items[i]
		if a.block.name ~= b.block.name then
			break
		end
		of, kind = `{a.block.name} at {a.tile.x}, {a.tile.y}`, a.block.name
		for j = 1, #sensorsA + #READ do
			local at = (j + turn * 7 + i * 3) % (#sensorsA + #READ) + 1
			if at <= #sensorsA then
				local sensor = sensorsA[at]
				one(a:sense(sensor), b:sense(sensorsB[at]), " sense", sensor.name, 1)
				one(a:senseObject(sensor), b:senseObject(sensorsB[at]), " senseObject", sensor.name, 1)
			else
				local method = READ[at - #sensorsA]
				if type(a[method]) == "function" then
					one(a[method](a), b[method](b), " method", method, 1)
				end
			end
		end
	end

	-- The ground, and the buildings by it: one that sleeps is in no group.
	local tilesA, tilesB = VarsA.world.tiles, VarsB.world.tiles
	one(tilesA.width, tilesB.width, "", "width", 1)
	one(tilesA.height, tilesB.height, "", "height", 1)
	local seen: { [any]: boolean } = {}
	local function building(a: any, b: any)
		if seen[a] then
			return
		end
		seen[a] = true
		IdleA.settled(a)
		IdleB.settled(b)
		-- one whose items are elsewhere has them again (BeltFlow.luau)
		local _, _ = a.len, b.len
		still = a.efficiency == 0 and b.efficiency == 0
		boosted = a.timeScale > 1 and a.timeScale == b.timeScale
		start(a.block.name, `{a.block.name} at {a.tile.x}, {a.tile.y}`, a, b)
		still, boosted = false, false
	end
	for i = 0, tilesA.width * tilesA.height - 1 do
		local a, b = tilesA:geti(i), tilesB:geti(i)
		if
			a:blockID() ~= b:blockID()
			or a:floorID() ~= b:floorID()
			or a:overlayID() ~= b:overlayID()
			or a:getPackedData() ~= b:getPackedData()
		then
			of, kind = `tile {a.x}, {a.y}`, "tile"
			differs(
				"",
				`{a:floor().name} {a:overlay().name} {a:block().name}`,
				`{b:floor().name} {b:overlay().name} {b:block().name}`
			)
		end
		if a.build ~= nil and b.build ~= nil then
			if a.build.tile == a and b.build.tile == b then
				if a.build.block.name ~= b.build.block.name then
					of, kind = `tile {a.x}, {a.y}`, "tile"
					differs(".build", a.build, b.build)
				else
					building(a.build, b.build)
				end
			end
		elseif a.build ~= nil or b.build ~= nil then
			of, kind = `tile {a.x}, {a.y}`, "tile"
			differs(".build", a.build, b.build)
		end
	end

	-- The groups, in their order.
	for _, name in { "build", "unit", "bullet", "all", "powerGraph", "player", "weather" } do
		local groupA, groupB = A[name].array, B[name].array
		of, kind = `Groups.{name}`, `Groups.{name}`
		if groupA.size ~= groupB.size then
			differs(".size", groupA.size, groupB.size)
		end
		for i = 1, math.min(groupA.size, groupB.size) do
			local a, b = groupA.items[i], groupB.items[i]
			local nameA, nameB = named(a), named(b)
			if nameA ~= nameB then
				of, kind = `Groups.{name}`, `Groups.{name}`
				differs(`[{i}]`, a, b)
				break
			elseif name == "build" then
				building(a, b)
			elseif not seen[a] then
				seen[a] = true
				local what = if name == "unit" then a.type.name elseif name == "bullet" then "bullet" else name
				start(what, `{nameA or `{name} {i}`}{if a.team ~= nil then ` of {a.team.name}` else ""}`, a, b)
			end
		end
	end

	-- The game, and what the teams have.
	local stateA, stateB = VarsA.state, VarsB.state
	for _, field in { "tick", "wave", "wavetime", "enemies", "gameOver", "updateId", "unitCount" } do
		of, kind = "the game", "state"
		one(stateA[field], stateB[field], "", field, 1)
	end
	start("rules", "the rules", stateA.rules, stateB.rules)
	for i, a in stateA.teams.map do
		local b = stateB.teams.map[i]
		if type(a) == "table" and type(b) == "table" then
			of, kind = `team {a.team.id}`, "team"
			for _, field in
				{
					"unitCount",
					"unitCap",
					"typeCounts",
					"cores",
					"units",
					"buildings",
					"plans",
					"players",
					"unitsByType",
				}
			do
				one(a[field], b[field], "", field, 1)
			end
		end
	end
	return out
end

function compare.print(compared: Compared)
	local kinds = {}
	for field in compared.kinds do
		table.insert(kinds, field)
	end
	table.sort(kinds, function(a, b): boolean
		local x, y = compared.kinds[a], compared.kinds[b]
		return if x == y then a < b else x > y
	end)
	print(`  {compared.count} differences in {#kinds} fields:`)
	for i = 1, math.min(#kinds, 25) do
		print(`    {compared.kinds[kinds[i]]} of {kinds[i]}`)
	end
	for _, at in compared.differences do
		print(`  {at.of}{at.path}: plain {at.plain}, quick {at.quick}`)
	end
end

return compare
