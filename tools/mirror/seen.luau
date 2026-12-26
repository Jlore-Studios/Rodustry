--!strict
-- Rodustry: original file (GPL-3.0).
-- What a finished draw list shows in a box of the world, as plain sprites: what it draws from lists that are kept, from units' pictures and
-- from the board is taken apart. So one that was made with those can be held to one that wasn't.
local DrawList = require("../../src/view/DrawList") :: any
local Vars = require("../../src/core/Vars") :: any

type Thing = { name: string, numbers: { number }, x: number, y: number, used: boolean? }
export type Seen = { [string]: { Thing } }

local seen = {}

local FLOOR = "a kept list's"

-- How far off a number may be, by its place in Thing.numbers: a sprite's x, y, width, height, sine and cosine, and its colors.
local SPRITE_OFF = { 0.3, 0.3, 0.3, 0.3, 0.06, 0.06, 14, 14, 14, 14, 14, 14, 14, 14 }
local QUAD_OFF = 0.3

local function add(out: Seen, key: string, thing: Thing)
	local all = out[key]
	if all == nil then
		all = {}
		out[key] = all
	end
	table.insert(all, thing)
end

local function colors(numbers: { number }, abgr: number)
	for shift = 0, 24, 8 do
		table.insert(numbers, bit32.band(bit32.rshift(abgr, shift), 255))
	end
end

local function sprite(
	out: Seen,
	box: { number },
	where: string,
	name: string,
	uv: string,
	x: number,
	y: number,
	width: number,
	height: number,
	turn: number,
	color: number,
	mix: number
)
	if string.sub(name, 1, 6) == "circle" then
		-- It is the same however it is turned, and so is the box around it.
		turn = 0
	end
	-- A box around it, however it is turned.
	local half = if turn == 0 then math.abs(width) / 2 else math.sqrt(width * width + height * height) / 2
	local up = if turn == 0 then math.abs(height) / 2 else half
	-- One that only touches the edge: some of the floor's are larger by a hair.
	half, up = half - 0.1, up - 0.1
	if x + half <= box[1] or x - half >= box[3] or y + up <= box[2] or y - up >= box[4] then
		return
	elseif bit32.rshift(color, 24) < 8 or math.abs(width) < 0.05 or math.abs(height) < 0.05 then
		return
	end
	if where == FLOOR then
		-- Whether the floor under a wall is there goes by what stands around that, as it was when the chunk was drawn, as upstream.
		local tile = Vars.world:tileWorld(x, y)
		if
			tile ~= nil
			and tile:block():isStatic()
			and tile:block().fillsTile
			and string.find(name, tile:block().name, 1, true) ~= 1
		then
			return
		end
	end
	local numbers = { x, y, width, height, math.sin(math.rad(turn)), math.cos(math.rad(turn)) }
	colors(numbers, color)
	-- What a mix color is without alpha says nothing.
	colors(numbers, if bit32.rshift(mix, 24) < 4 then 0 else mix)
	add(out, `{where} {name} {uv}`, { name = name, numbers = numbers, x = x, y = y })
end

local function uvs(u: number, v: number, u2: number, v2: number): string
	return string.format("%.3f %.3f %.3f %.3f", u, v, u2, v2)
end

local function read(out: Seen, list: any, box: { number }, renderer: any, where: string)
	local stack = { where }
	-- What is drawn elsewhere than into the world isn't in its units.
	local skip = 0
	for i = 0, list.count - 1 do
		local kind = list:kind(i)
		if kind == DrawList.CALL then
			local step = list:source(i)
			if step.name == "bufferBegin" then
				local world = step.buffer == renderer.blocks.shadows
					or step.buffer == renderer.blocks.dark
					or step.buffer == renderer.fog.staticFog
				if world or skip > 0 then
					skip += 1
				else
					table.insert(stack, "a buffer's")
				end
			elseif step.name == "bufferEnd" then
				if skip > 0 then
					skip -= 1
				else
					table.remove(stack)
				end
			elseif step.name == "lightBegin" then
				table.insert(stack, "a light's")
			elseif step.name == "lightEnd" then
				table.remove(stack)
			elseif step.name == "list" then
				read(out, step.list:open(), box, renderer, FLOOR)
			elseif step.name == "board" then
				for _, group in step.groups do
					local region = group.regions[group.frame + 1]
					for _, member in group.members do
						sprite(
							out,
							box,
							stack[#stack],
							if region.texture ~= nil then region.texture.name or "?" else "?",
							uvs(region.u, region.v, region.u2, region.v2),
							member.x,
							member.y,
							member.width,
							member.height,
							member.rotation,
							0xfeffffff,
							0
						)
					end
				end
			end
		elseif skip > 0 then
			continue
		elseif kind == DrawList.PICTURE then
			read(out, list:unfold(i), box, renderer, stack[#stack])
		elseif kind == DrawList.SPRITE then
			local x, y, width, height, turn = list:rect(i)
			local source = list:source(i)
			sprite(
				out,
				box,
				stack[#stack],
				if source ~= nil then source.name or "?" else "nothing",
				uvs(list:uv(i)),
				x,
				y,
				width,
				height,
				turn,
				list:color(i),
				list:mixColor(i)
			)
		elseif kind == DrawList.QUAD then
			local numbers, x, y = {}, 0, 0
			local color = 0
			local left, right, bottom, top = math.huge, -math.huge, math.huge, -math.huge
			for n = 0, 3 do
				local cx, cy, c = list:corner(i, n)
				table.insert(numbers, cx)
				table.insert(numbers, cy)
				x, y, color = x + cx / 4, y + cy / 4, c
				left, right = math.min(left, cx), math.max(right, cx)
				bottom, top = math.min(bottom, cy), math.max(top, cy)
			end
			if right <= box[1] or left >= box[3] or top <= box[2] or bottom >= box[4] then
				continue
			elseif bit32.rshift(color, 24) < 8 then
				continue
			end
			local source = list:source(i)
			add(
				out,
				`{stack[#stack]} quad {if source ~= nil then source.name or "?" else "nothing"}`,
				{ name = if source ~= nil then source.name or "?" else "nothing", numbers = numbers, x = x, y = y }
			)
		end
	end
end

function seen.of(list: any, box: { number }, renderer: any): Seen
	local out: Seen = {}
	read(out, list, box, renderer, "the world's")
	return out
end

-- part: of how far they may be apart, how much.
local function alike(key: string, a: Thing, b: Thing, part: number): boolean
	local quad = string.find(key, " quad ", 1, true) ~= nil
	for i, value in a.numbers do
		if math.abs(value - b.numbers[i]) > (if quad then QUAD_OFF else SPRITE_OFF[i]) * part then
			return false
		end
	end
	return true
end

local function say(thing: Thing): string
	local parts = {}
	for i, value in thing.numbers do
		parts[i] = string.format("%.4g", value)
	end
	return `{thing.name} at {string.format("%.1f, %.1f", thing.x / 8, thing.y / 8)} ({table.concat(parts, " ")})`
end

-- What one has and the other doesn't. kept: from what was kept; fresh: from nothing.
function seen.compare(kept: Seen, fresh: Seen, out: { string })
	local keys = {}
	for key in kept do
		keys[key] = true
	end
	for key in fresh do
		keys[key] = true
	end
	for key in keys do
		local mine, theirs = kept[key] or {}, fresh[key] or {}
		local cells: { [number]: { Thing } } = {}
		local function cell(x: number, y: number): number
			return math.floor(x / 4) * 100003 + math.floor(y / 4)
		end
		for _, one in theirs do
			local at = cell(one.x, one.y)
			cells[at] = cells[at] or {}
			table.insert(cells[at], one)
		end
		-- Those that are the same first: of some that nearly are, one would take another's.
		for _, part in { 0.02, 0.1, 0.3, 1 } do
			for _, one in mine do
				for dx = -4, 4, 4 do
					for dy = -4, 4, 4 do
						for _, other in cells[cell(one.x + dx, one.y + dy)] or {} do
							if not one.used and not other.used and alike(key, one, other, part) then
								one.used, other.used = true, true
							end
						end
					end
				end
			end
		end
		for _, one in mine do
			if not one.used then
				table.insert(out, `drawn from what was kept only, {string.match(key, "^.-'s") or "all"}: {say(one)}`)
			end
		end
		for _, one in theirs do
			if not one.used then
				table.insert(out, `drawn from nothing only, {string.match(key, "^.-'s") or "all"}: {say(one)}`)
			end
		end
	end
end

-- The sprites of two backends (tests/roblox/backend), the one that has shown many lists and the one that has shown only the last.
function seen.sprites(one: any, two: any, box: { number }, out: { string })
	local function gather(from: any): { [string]: { Thing } }
		local all: { [string]: { Thing } } = {}
		for _, s in from.visible() do
			local half = math.sqrt(s.width * s.width + s.height * s.height) / 2
			if s.x + half <= box[1] or s.x - half >= box[3] or s.y + half <= box[2] or s.y - half >= box[4] then
				continue
			elseif (s.a or 1) < 0.03 then
				continue
			end
			local name = `{s.look.image or s.look.kind}`
			-- One of many cuts is told its own (SpriteFrame's PARTS), and which ones those are goes by what was drawn before.
			local u, v = if s.look.cuts then s.u else s.look.u, if s.look.cuts then s.v else s.look.v
			add(all, `{name} {u} {v} {s.flipX} {s.flipY}`, {
				name = name,
				numbers = {
					s.x,
					s.y,
					s.width,
					s.height,
					math.sin(math.rad(s.rotation)),
					math.cos(math.rad(s.rotation)),
					(s.r or 1) * 255,
					(s.g or 1) * 255,
					(s.b or 1) * 255,
					(s.a or 1) * 255,
					0,
					0,
					0,
					0,
				},
				x = s.x,
				y = s.y,
			})
		end
		return all
	end
	local found: { string } = {}
	seen.compare(gather(one), gather(two), found)
	for _, text in found do
		table.insert(out, `sprite, {text}`)
	end
end

return seen
