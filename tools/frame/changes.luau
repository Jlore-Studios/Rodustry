--!strict
-- Rodustry: original file (GPL-3.0).
-- What the world's draw list is made of, and how much of it is the last picture again: CHANGES=1 with FRAME=1 (tools/frame/client.luau).
-- Each command is held to the one that the same thing drew in the last picture, the nth of a texture by the same entity on the
-- same layer. For each kind of thing it prints how many there are a picture, and in what they differ:
--
--   same     in nothing
--   moved    in its place alone, by as much as what drew it went
--   strayed  in its place alone, by something else
--   turned   in its turn, and maybe its place
--   sized    in its size, and maybe those
--   colored  in a color, and maybe any of those
--   new      there was none
--   steps    not a sprite or a quad: what a renderer does between them. These aren't compared
local changes = {}

local STRIDE = 92
-- A picture is held to an eighth of a pixel (WorldView's STILL), which is about this at the scene's zoom.
local STILL = 1 / 32

type Seen = { data: buffer, x: number, y: number }
-- What one entity drew on one layer: how many commands, how many of them turned and moved as the first did, and whether any was drawn otherwise.
type Whole = {
	name: string,
	count: number,
	stiff: number,
	x: number,
	y: number,
	turn: number,
	fromX: number,
	fromY: number,
}

local KINDS = { "same", "moved", "strayed", "turned", "sized", "colored", "new", "steps" }

local last: { [string]: Seen } = {}
local names: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
local ids: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local count = 0
local found: { [string]: { [string]: number } } = {}
local pictures = 0
-- By what drew: the pictures' things on a layer, the commands in them, and those of which all moved and turned as one.
local wholes: { [string]: { things: number, commands: number, stiff: number, still: number } } = {}

-- What draws: a unit's type, an effect's, a bullet's, or the layer of what no entity owns.
local function nameOf(entity: any): string
	local known = names[entity]
	if known == nil then
		if entity.mounts ~= nil then
			known = `unit {entity.type.name}`
		elseif entity.effect ~= nil then
			known = "effect"
		elseif entity.type ~= nil and entity.damage ~= nil then
			known = "bullet"
		else
			known = "entity"
		end
		names[entity] = known
	end
	return known
end

local function near(a: number, b: number, still: number): boolean
	return math.abs(a - b) <= still
end

-- How a record differs from the last one.
local function differs(now: buffer, was: Seen, quad: boolean, dx: number, dy: number): string
	local f, u = buffer.readf32, buffer.readu32
	local old = was.data
	if u(now, 8) ~= u(old, 8) or u(now, if quad then 20 else 12) ~= u(old, if quad then 20 else 12) then
		return "colored"
	end
	if quad then
		local mx, my = f(now, 12) - f(old, 12), f(now, 16) - f(old, 16)
		for corner = 1, 3 do
			local at = 12 + corner * 20
			if not near(f(now, at) - f(old, at), mx, STILL) or not near(f(now, at + 4) - f(old, at + 4), my, STILL) then
				return "sized"
			end
		end
		return if near(mx, 0, STILL) and near(my, 0, STILL)
			then "same"
			elseif near(mx, dx, STILL) and near(my, dy, STILL) then "moved"
			else "strayed"
	end
	if not near(f(now, 32), f(old, 32), STILL) or not near(f(now, 36), f(old, 36), STILL) then
		return "sized"
	elseif not near((f(now, 40) - f(old, 40) + 180) % 360, 180, 0.25) then
		return "turned"
	end
	-- Their middles, as the renderer has it.
	local mx, my = f(now, 16) + f(now, 24) - f(old, 16) - f(old, 24), f(now, 20) + f(now, 28) - f(old, 20) - f(old, 28)
	return if near(mx, 0, STILL) and near(my, 0, STILL)
		then "same"
		elseif near(mx, dx, STILL) and near(my, dy, STILL) then "moved"
		else "strayed"
end

-- Where a sprite's middle is.
local function middle(data: buffer): (number, number)
	local f = buffer.readf32
	local angle = math.rad(f(data, 40))
	local cos, sin = math.cos(angle), math.sin(angle)
	local dx, dy = f(data, 32) / 2 - f(data, 24), f(data, 36) / 2 - f(data, 28)
	return f(data, 16) + f(data, 24) + cos * dx - sin * dy, f(data, 20) + f(data, 28) + sin * dx + cos * dy
end

-- Whether a sprite went as the first one of its thing did, which this one may be.
local function together(whole: Whole, now: buffer, was: buffer): boolean
	local f, u = buffer.readf32, buffer.readu32
	if
		u(now, 8) ~= u(was, 8)
		or u(now, 12) ~= u(was, 12)
		or not near(f(now, 32), f(was, 32), STILL)
		or not near(f(now, 36), f(was, 36), STILL)
	then
		return false
	end
	local x, y = middle(now)
	local fromX, fromY = middle(was)
	local turn = f(now, 40) - f(was, 40)
	if whole.count == 1 then
		whole.x, whole.y, whole.fromX, whole.fromY, whole.turn = x, y, fromX, fromY, turn
		return true
	end
	local cos, sin = math.cos(math.rad(whole.turn)), math.sin(math.rad(whole.turn))
	local dx, dy = fromX - whole.fromX, fromY - whole.fromY
	return near((turn - whole.turn + 180) % 360, 180, 0.5)
		and near(whole.x + cos * dx - sin * dy, x, STILL * 2)
		and near(whole.y + sin * dx + cos * dy, y, STILL * 2)
end

-- A list that was shown, and the frame that showed it. That one has taken the list's entities, which has those of the picture before
-- since (SpriteFrame's take).
function changes.see(frame: any, list: any)
	pictures += 1
	local things: { [string]: Whole } = {}
	local here: { [string]: Seen } = {}
	local nth: { [string]: number } = {}
	for i = 0, list.count - 1 do
		local r = list.order[i + 1]
		local kind = list:kind(i)
		local owner = list.owners[r + 1]
		local entity = if owner ~= nil and owner ~= 0 then frame.entities[owner] else nil
		local layer = list:layer(i)
		local name = if entity ~= nil then nameOf(entity) else string.format("layer %g", math.floor(layer * 100) / 100)
		local how
		if kind ~= list.SPRITE and kind ~= list.QUAD then
			how = "steps"
		else
			local id = 0
			if entity ~= nil then
				if ids[entity] == nil then
					count += 1
					ids[entity] = count
				end
				id = ids[entity]
			end
			local source = list:source(i)
			local key = `{id} {kind} {layer} {if source ~= nil then source.name else "none"}`
			local n = (nth[key] or 0) + 1
			nth[key] = n
			key = `{key} {n}`
			local data = buffer.create(STRIDE)
			buffer.copy(data, 0, list.data, r * STRIDE, STRIDE)
			local x, y = 0, 0
			if entity ~= nil then
				x, y = frame.entityX[owner], frame.entityY[owner]
			end
			here[key] = { data = data, x = x, y = y }
			local was = last[key]
			if entity ~= nil then
				local thing = `{id} {layer}`
				local whole = things[thing]
				if whole == nil then
					whole = { name = name, count = 0, stiff = 0, x = 0, y = 0, turn = 0, fromX = 0, fromY = 0 }
					things[thing] = whole
				end
				whole.count += 1
				if was ~= nil and kind == list.SPRITE and together(whole, data, was.data) then
					whole.stiff += 1
				end
			end
			how = if was == nil then "new" else differs(data, was, kind == list.QUAD, x - was.x, y - was.y)
		end
		local row = found[name]
		if row == nil then
			row = {}
			found[name] = row
		end
		row[how] = (row[how] or 0) + 1
	end
	last = here
	for _, whole in things do
		local sums = wholes[whole.name]
		if sums == nil then
			sums = { things = 0, commands = 0, stiff = 0, still = 0 }
			wholes[whole.name] = sums
		end
		sums.things += 1
		sums.commands += whole.count
		if whole.stiff == whole.count then
			sums.stiff += 1
			sums.still += whole.count
		end
	end
end

function changes.print()
	local order = {}
	local all: { [string]: number } = {}
	local function sum(row: { [string]: number }): number
		local n = 0
		for _, kind in KINDS do
			n += row[kind] or 0
		end
		return n
	end
	for name, row in found do
		table.insert(order, name)
		for kind, n in row do
			all[kind] = (all[kind] or 0) + n
		end
	end
	table.sort(order, function(a, b)
		local one, other = sum(found[a]), sum(found[b])
		return if one ~= other then one > other else a < b
	end)
	local function line(name: string, row: { [string]: number })
		local text = string.format("  %-22s %7.1f", name, sum(row) / pictures)
		for _, kind in KINDS do
			text ..= string.format(" %8.1f", (row[kind] or 0) / pictures)
		end
		print(text)
	end
	local head = string.format("  %-22s %7s", `of {pictures} pictures`, "all")
	for _, kind in KINDS do
		head ..= string.format(" %8s", kind)
	end
	print(head)
	line("everything", all)
	for i = 1, math.min(32, #order) do
		line(order[i], found[order[i]])
	end
	print("  what one thing drew on one layer, and how much of that went as one:")
	print(string.format("  %-22s %8s %8s %8s %8s", "", "things", "commands", "as one", "commands"))
	for i = 1, math.min(32, #order) do
		local sums = wholes[order[i]]
		if sums ~= nil then
			print(
				string.format(
					"  %-22s %8.1f %8.1f %8.1f %8.1f",
					order[i],
					sums.things / pictures,
					sums.commands / pictures,
					sums.stiff / pictures,
					sums.still / pictures
				)
			)
		end
	end
	table.clear(wholes)
	table.clear(found)
	table.clear(last)
	pictures = 0
end

return changes
