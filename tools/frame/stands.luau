--!strict
-- Rodustry: original file (GPL-3.0).
-- Who has the sprites of the world that stand on the screen, and what Roblox is told of them: STANDS=1 with FRAME=1 (tools/frame/client.luau). What
-- a picture costs Roblox goes by how many stand (docs/lanes/sheets.md), so this says whose they are. For each kind of thing it prints, on average:
--
--   there    how many of these things have a sprite, in a picture
--   stand    their sprites in a picture. A thing of several layers in one part (Groups) is one
--   moved    how often one was moved, in a frame of Roblox's, by a picture or by a glide between two
--   image    how often one was told another part of its image, or another image
--   color    how often one was given a color
--   sized    how often one was given a size
--
-- The first rows are sums: units, bullets, effects, the other entities, what no entity draws (lights, marks, plans) and the kept lists (blocks). The
-- times mean nothing with it.
local sparks = require("./sparks")

local stands = {}

local COLUMNS = { "there", "stand", "moved", "image", "color", "sized" }
-- How many kinds are printed.
local ROWS = 40

type Row = { [string]: number }

local rows: { [string]: Row } = {}
local pictures = 0
-- Whose each sprite is, as of the last picture, and what was told of sprites whose owner isn't known yet.
local whose: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
local heard: { { sprite: any, what: string } } = {}
local wrapped: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local on = false

local function add(name: string, what: string, count: number)
	local row = rows[name]
	if row == nil then
		row = {}
		rows[name] = row
	end
	row[what] = (row[what] or 0) + count
end

local function settle()
	for _, one in heard do
		add(whose[one.sprite] or "gone: hidden sprites", one.what, 1)
	end
	table.clear(heard)
end

-- What a sprite shows, in a few words.
local function shows(look: any): string
	if look.cells then
		return `a cell of {look.object.Size.X} by {look.object.Size.Y}`
	elseif look.image ~= nil then
		return look.image
	elseif look.object ~= nil then
		return "an image made here"
	end
	return look.kind
end

-- The sum that a thing goes to.
local function kindOf(entity: any): string
	if entity == nil then
		return "nobody"
	elseif entity.effect ~= nil then
		return "effects"
	elseif entity.mounts ~= nil then
		return "units"
	elseif entity.damage ~= nil and entity.type ~= nil then
		return "bullets"
	end
	return "others"
end

local function nameOf(entity: any, kind: string, look: any): string
	if kind == "units" then
		return `{kind}, {if entity:isPlayer() then "a player's: " else ""}{shows(look)}`
	elseif kind == "bullets" then
		return `{kind}, {shows(look)}`
	elseif kind == "nobody" then
		return `{kind}, {shows(look)}`
	end
	return `{kind}, {sparks.nameOf(entity)}`
end

-- Hears what the backend is told.
local function listen(frame: any)
	local backend = frame.backend
	if wrapped[backend] then
		return
	end
	wrapped[backend] = true
	local function hear(name: string, what: string)
		local own = backend[name]
		backend[name] = function(self: any, sprite: any, ...: any): ...any
			if on then
				table.insert(heard, { sprite = sprite, what = what })
			end
			return own(self, sprite, ...)
		end
	end
	hear("setPart", "image")
	hear("setLook", "image")
	hear("setColor", "color")
	hear("setSize", "sized")
	hear("colorInGroup", "color")
	hear("setInGroup", "image")
	local move = backend.move
	backend.move = function(self: any, sprites: { any }, placements: any, count: number, ...: any)
		if on then
			for i = 1, count do
				table.insert(heard, { sprite = sprites[i], what = "moved" })
			end
		end
		return move(self, sprites, placements, count, ...)
	end
	local glide = frame.glide
	frame.glide = function(...: any)
		glide(...)
		settle()
	end
end

-- A SpriteFrame has shown the world's list.
function stands.see(frame: any)
	listen(frame)
	if not on then
		-- From the next picture on, since this one was told before anybody heard.
		on = true
		return
	end
	pictures += 1
	local seen: { [any]: boolean } = {}
	local function stand(sprite: any, look: any, entity: any)
		local kind = kindOf(entity)
		local name = nameOf(entity, kind, look)
		whose[sprite] = name
		add(name, "stand", 1)
		if entity ~= nil and not seen[entity] then
			seen[entity] = true
			add(kind, "there", 1)
		end
	end
	local owned: { [any]: any } = {}
	for n = 1, frame.ownedCount do
		owned[frame.ownedSlots[n]] = frame.entities[frame.ownedBy[n]]
	end
	for _, pool in frame.order do
		for n = 1, pool.used do
			local slot = pool.slots[n]
			if slot.shown then
				stand(slot.sprite, slot.look, owned[slot])
			end
		end
	end
	for _, shot in frame.shotOrder do
		for _, slot in shot.slots do
			if slot.shown then
				stand(slot.sprite, slot.look, frame.entities[shot.owner])
			end
		end
	end
	if frame.herd ~= nil then
		for _, pen in frame.herd.order do
			for _, slot in pen.all do
				stand(slot.sprite, pen.look, slot.unit)
			end
		end
	end
	for _, given in frame.keptOrder do
		local kept = frame.kept[given]
		if kept.hidden then
			continue
		end
		if kept.standing ~= nil then
			for _, item in kept.standing.items do
				if item.sprite ~= nil and item.shown ~= false then
					whose[item.sprite] = "kept lists"
					add("kept lists", "stand", 1)
				end
			end
		else
			for _, pool in kept.frame.order do
				for n = 1, pool.used do
					whose[pool.slots[n].sprite] = "kept lists"
					add("kept lists", "stand", 1)
				end
			end
		end
	end
	settle()
end

function stands.print(frames: number)
	local SUMS = { "units", "bullets", "effects", "others", "nobody", "kept lists", "gone" }
	local all: Row = {}
	local names = {}
	for name in rows do
		if string.match(name, "^%l+[,:]") ~= nil then
			table.insert(names, name)
		end
	end
	for _, name in names do
		for what, count in rows[name] do
			add(string.match(name, "^%l+") :: string, what, count)
		end
	end
	for _, name in SUMS do
		for what, count in rows[name] or {} do
			all[what] = (all[what] or 0) + count
		end
	end
	table.sort(names, function(a, b)
		local first, second = (rows[a].stand or 0) + (rows[a].moved or 0), (rows[b].stand or 0) + (rows[b].moved or 0)
		return if first ~= second then first > second else a < b
	end)
	local head = string.format("  %-44s", `of {pictures} pictures in {frames} frames`)
	for _, column in COLUMNS do
		head ..= string.format(" %7s", column)
	end
	print(head)
	local function line(name: string, row: Row)
		local text = string.format("  %-44s", string.sub(name, 1, 44))
		for _, column in COLUMNS do
			local by = if column == "there" or column == "stand" then pictures else frames
			text ..= string.format(" %7.1f", (row[column] or 0) / math.max(by, 1))
		end
		print(text)
	end
	line("ALL", all)
	for _, name in SUMS do
		if rows[name] ~= nil then
			line(string.upper(name), rows[name])
		end
	end
	for i = 1, math.min(#names, ROWS) do
		line(names[i], rows[names[i]])
	end
	table.clear(rows)
	table.clear(heard)
	pictures, on = 0, false
end

return stands
