--!strict
-- Rodustry: original file (GPL-3.0).
-- What of the world's picture is effects, bullets and what else is there for a moment: SPARKS=1 with FRAME=1 (tools/frame/client.luau).
-- For each kind it prints, a picture:
--
--   there     how many there are in view
--   commands  what they draw
--   parts     what shows that, and how many of these were moved, given a size or a color since the last picture
--   tiny      parts whose shorter side is under two pixels, or that are under a pixel's worth of the screen
--   faint     parts of which less than a tenth shows
--   under     parts that lie wholly under one that isn't clear, of the same kinds
local Fx = require("../../src/core/content/Fx") :: any

local sparks = {}

local TINY, FAINT = 2, 0.1

type Row = {
	there: number,
	commands: number,
	parts: number,
	moved: number,
	sized: number,
	colored: number,
	tiny: number,
	faint: number,
	under: number,
}
type Was = {
	x: number,
	y: number,
	level: number,
	turn: number,
	width: number,
	height: number,
	tint: number,
	alpha: number,
}

local COLUMNS = { "there", "commands", "parts", "moved", "sized", "colored", "tiny", "faint", "under" }

local rows: { [string]: Row } = {}
local names: { [any]: string } = {}
local last: { [any]: Was } = setmetatable({}, { __mode = "k" }) :: any
local pictures = 0

local function nameOf(entity: any): string
	if entity.effect ~= nil then
		if next(names) == nil then
			for name, effect in Fx do
				if type(effect) == "table" and effect.renderer ~= nil then
					names[effect] = name
				end
			end
		end
		return `Fx.{names[entity.effect] or `another {entity.effect.id}`}`
	elseif entity.mounts ~= nil then
		return "units"
	elseif entity.damage ~= nil and entity.type ~= nil then
		local class = (getmetatable(entity.type) :: any).className
		return `bullets, {class or (if entity.type.trailLength > 0 then "with a trail" else "without a trail")}`
	end
	local class = (getmetatable(entity) :: any).className
	return `another {class or "entity"}`
end

local function rowOf(name: string): Row
	local row = rows[name]
	if row == nil then
		row = { there = 0, commands = 0, parts = 0, moved = 0, sized = 0, colored = 0, tiny = 0, faint = 0, under = 0 }
		rows[name] = row
	end
	return row
end

-- A SpriteFrame has shown a list, so many pixels to a unit.
function sparks.see(frame: any, list: any, pixels: number)
	pictures += 1
	local byOwner: { [number]: string } = {}
	-- The frame has taken the list's entities, and the list has those of the picture before (SpriteFrame's take).
	for n = 1, frame.entityCount do
		local name = nameOf(frame.entities[n])
		byOwner[n] = name
	end
	local seen: { [number]: boolean } = {}
	for i = 0, list.count - 1 do
		local owner = list.owners[list.order[i + 1] + 1]
		local row = rowOf(byOwner[owner] or "no entity's")
		row.commands += 1
	end
	local solid = {}
	for n = 1, frame.ownedCount do
		local slot = frame.ownedSlots[n]
		if
			slot.alpha > 0.95
			and slot.rotation % 90 == 0
			and string.sub(byOwner[math.abs(frame.ownedBy[n])], 1, 3) == "Fx."
		then
			table.insert(solid, slot)
		end
	end
	for n = 1, frame.ownedCount do
		local slot, owner = frame.ownedSlots[n], math.abs(frame.ownedBy[n])
		local name = byOwner[owner]
		local row = rowOf(name)
		if not seen[owner] then
			seen[owner] = true
			row.there += 1
		end
		row.parts += 1
		local was = last[slot]
		if was == nil then
			was = { x = 0, y = 0, level = 0, turn = 0, width = 0, height = 0, tint = -1, alpha = 0 }
			last[slot] = was
		end
		if was.x ~= slot.x or was.y ~= slot.y or was.level ~= slot.level or was.turn ~= slot.rotation then
			row.moved += 1
		end
		if was.width ~= slot.width or was.height ~= slot.height then
			row.sized += 1
		end
		if was.tint ~= slot.color or was.alpha ~= slot.alpha then
			row.colored += 1
		end
		was.x, was.y, was.level, was.turn = slot.x, slot.y, slot.level, slot.rotation
		was.width, was.height, was.tint, was.alpha = slot.width, slot.height, slot.color, slot.alpha
		local width, height = slot.width * pixels, slot.height * pixels
		if math.min(width, height) < TINY and width * height < TINY * TINY then
			row.tiny += 1
		end
		if slot.alpha < FAINT then
			row.faint += 1
		end
		for _, over in solid do
			-- A circle's image covers a square of 0.7 of it.
			if
				over.level > slot.level
				and math.abs(over.x - slot.x) + slot.width / 2 < over.width * 0.35
				and math.abs(over.y - slot.y) + slot.height / 2 < over.height * 0.35
			then
				row.under += 1
				break
			end
		end
	end
end

function sparks.print()
	local order = {}
	local all = rowOf("effects, all")
	for name, row in rows do
		if name ~= "effects, all" then
			table.insert(order, name)
			if string.sub(name, 1, 3) == "Fx." then
				for _, column in COLUMNS do
					(all :: any)[column] += (row :: any)[column]
				end
			end
		end
	end
	table.sort(order, function(a, b)
		return if rows[a].parts ~= rows[b].parts then rows[a].parts > rows[b].parts else a < b
	end)
	table.insert(order, 1, "effects, all")
	local head = string.format("  %-28s", `of {pictures} pictures`)
	for _, column in COLUMNS do
		head ..= string.format(" %8s", column)
	end
	print(head)
	for _, name in order do
		local text = string.format("  %-28s", name)
		for _, column in COLUMNS do
			text ..= string.format(" %8.1f", (rows[name] :: any)[column] / pictures)
		end
		print(text)
	end
	table.clear(rows)
	pictures = 0
end

return sparks
