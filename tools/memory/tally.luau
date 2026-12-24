--!strict
-- Rodustry: original file (GPL-3.0).
-- Who holds the memory: a tally counts what a value leads to, each table, buffer and long string once, for whoever is asked
-- first.
--
--   local tally = Tally.new()
--   tally:pass(content)          counts all of it, and says nothing: what follows isn't charged for it
--   tally:of(world.tiles)        the bytes of what is new since then
--   Tally.tree({ Vars = Vars }, 2)      lines that say where all of it is: each thing is counted where the shortest way to it
--                                leads, and a line is a place with 2 MB or more
--
-- The sizes are those of Luau's own structures. How much room a table has beyond what is in it can't be seen, so an array
-- counts as exactly as long as it is: the sum comes out some percent below what heap.size says.
local Tally = {}
Tally.__index = Tally

local HEAD, SLOT, NODE = 48, 16, 32

export type Tally = typeof(setmetatable({} :: { seen: { [any]: boolean } }, Tally))

function Tally.new(): Tally
	return setmetatable({ seen = {} }, Tally)
end

-- What a table takes by itself: its array, and its fields in a number of nodes that is a power of two.
function Tally.table(value: { [any]: any }): number
	local array = rawlen(value)
	local fields = -array
	for _ in next, value do
		fields += 1
	end
	local nodes = if fields > 0 then 2 ^ math.ceil(math.log(fields, 2)) else 0
	return HEAD + array * SLOT + nodes * NODE
end

-- The bytes of a value and what it leads to, without what was counted before. What a function holds can't be seen.
function Tally.of(self: Tally, value: any): number
	local seen, waiting, bytes = self.seen, { value }, 0
	while #waiting > 0 do
		local one = table.remove(waiting)
		local kind = type(one)
		if one == nil or seen[one] then
			continue
		elseif kind == "buffer" then
			seen[one] = true
			bytes += 16 + buffer.len(one)
		elseif kind == "table" then
			seen[one] = true
			bytes += Tally.table(one)
			for key, item in next, one do
				if type(key) == "table" then
					table.insert(waiting, key)
				end
				local of = type(item)
				if of == "table" or of == "buffer" then
					table.insert(waiting, item)
				end
			end
			local meta = getmetatable(one)
			if type(meta) == "table" then
				table.insert(waiting, meta)
			end
		end
	end
	return bytes
end

function Tally.pass(self: Tally, ...: any)
	for _, value in { ... } do
		self:of(value)
	end
end

-- What a key is called in a line.
local function named(key: any): string
	if type(key) == "table" then
		local name = rawget(key, "name")
		return if type(name) == "string" then `<{name}>` else "<a table>"
	end
	return tostring(key)
end

function Tally.tree(roots: { [string]: any }, least: number): { string }
	-- By what was found, from 1: the thing, what it is called there, who led to it, and its bytes with all that it led to.
	local things: { any }, names: { string }, from: { number }, bytes: { number } = { roots }, { "all" }, { 0 }, { 0 }
	local seen: { [any]: boolean } = { [roots] = true }
	local at = 1
	while at <= #things do
		local thing = things[at]
		local function lead(key: any, name: string?)
			local kind = type(key)
			if (kind == "table" or kind == "buffer") and not seen[key] then
				seen[key] = true
				local n = #things + 1
				things[n], names[n], from[n] = key, name or "a key", at
				bytes[n] = if kind == "table" then Tally.table(key) else 16 + buffer.len(key)
			end
		end
		if type(thing) == "table" then
			for key, item in next, thing do
				if type(item) == "table" or type(item) == "buffer" then
					lead(item, named(key))
				end
				lead(key)
			end
			lead(getmetatable(thing) :: any, "its class")
		end
		at += 1
	end
	for n = #things, 2, -1 do
		bytes[from[n]] += bytes[n]
	end
	local under: { [number]: { number } } = {}
	for n = 2, #things do
		if bytes[n] >= least * 1048576 then
			local list = under[from[n]] or {}
			under[from[n]] = list
			table.insert(list, n)
		end
	end
	local lines = {}
	local function say(n: number, indent: string)
		table.insert(lines, string.format("%7.1f MB %s%s", bytes[n] / 1048576, indent, names[n]))
		local list = under[n] or {}
		table.sort(list, function(a, b)
			return bytes[a] > bytes[b]
		end)
		for _, each in list do
			say(each, indent .. "  ")
		end
	end
	say(1, "")
	return lines
end

return Tally
