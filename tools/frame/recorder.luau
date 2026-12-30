--!strict
-- Rodustry: original file (GPL-3.0).
-- Writes down what a client tells Roblox, for tools/probe's Replay to tell it again in Studio, where it can be timed, with some of it left out:
--
--   RECORD=build/replay FPS=30 FRAME=1 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/fight.txt
--
-- writes build/replay/1.luau and so on: the objects that there are when the script's first `measure` begins, and then each set property,
-- moved part and new and destroyed object of its frames, but no more than FRAMES. Modules hold the bytes as base64, since a
-- string of a script's has to be text. What the bytes are is said at each writer below, and Replay.luau reads them.
--
-- It writes build/replay/scenes.json too: all that stood in the world in some of those frames, of which tools/draws counts what Roblox has to draw.
--
-- The stand-ins (standins.luau) tell it. Text boxes and buttons aren't among those, and are left out.
local fs = require("@lune/fs") :: any
local process = require("@lune/process") :: any
local serde = require("@lune/serde") :: any

local recorder = {}

recorder.path = process.env.RECORD :: string?

-- Roblox draws the world in every other frame, so these are half as many pictures.
local FRAMES = tonumber(process.env.FRAMES) or 40
-- Every so many frames, what there is of the world is written down.
local SCENE = 4
-- How much of the text is in one module.
local PIECE = 150000

-- A CFrame that knows where it is and how it is turned, which the stand-ins' doesn't: at, and its three columns.
local Frame: any = {}
Frame.__index = Frame
local function frame(x: number, y: number, z: number, m: { number }): any
	return setmetatable({ X = x, Y = y, Z = z, m = m, UpVector = { X = m[2], Y = m[5], Z = m[8] } }, Frame)
end
local STRAIGHT = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
-- By rows, as CFrame.new takes them.
function Frame.__mul(a: any, b: any): any
	local m, n, out = a.m, b.m, {}
	for row = 0, 2 do
		for column = 1, 3 do
			out[row * 3 + column] = m[row * 3 + 1] * n[column]
				+ m[row * 3 + 2] * n[3 + column]
				+ m[row * 3 + 3] * n[6 + column]
		end
	end
	return frame(
		a.X + m[1] * b.X + m[2] * b.Y + m[3] * b.Z,
		a.Y + m[4] * b.X + m[5] * b.Y + m[6] * b.Z,
		a.Z + m[7] * b.X + m[8] * b.Y + m[9] * b.Z,
		out
	)
end
-- And a Vector3 further on.
function Frame.__add(a: any, b: any): any
	return frame(a.X + b.X, a.Y + b.Y, a.Z + b.Z, a.m)
end
function Frame.Inverse(a: any): any
	local m = a.m
	local turned = { m[1], m[4], m[7], m[2], m[5], m[8], m[3], m[6], m[9] }
	return frame(0, 0, 0, turned) * frame(-a.X, -a.Y, -a.Z, STRAIGHT)
end
recorder.CFrame = {
	new = function(x: any, y: number?, z: number?, ...: number): any
		if type(x) == "number" then
			return frame(x, y or 0, z or 0, if select("#", ...) == 9 then { ... } else STRAIGHT)
		elseif x ~= nil then
			return frame(x.X, x.Y, x.Z, STRAIGHT)
		end
		return frame(0, 0, 0, STRAIGHT)
	end,
	Angles = function(x: number, y: number, z: number): any
		local a, b, c, d, e, f = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
		return frame(0, 0, 0, { 1, 0, 0, 0, a, -b, 0, b, a })
			* frame(0, 0, 0, { c, 0, d, 0, 1, 0, -d, 0, c })
			* frame(0, 0, 0, { e, -f, 0, f, e, 0, 0, 0, 1 })
	end,
	fromMatrix = function(at: any, x: any, y: any, z: any?): any
		local w = z or vector.cross(x, y)
		return frame(at.X, at.Y, at.Z, { x.X, y.X, w.X, x.Y, y.Y, w.Y, x.Z, y.Z, w.Z })
	end,
}

-- Every object that isn't destroyed, and what was set of it.
type Known = { class: string, properties: { [string]: any }, order: number }
local known: { [any]: Known } = {}
local destroyed: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local made = 0
-- What the frames did, as { kind, object, ... } each, and how many frames there were. Nil before begin and after the end.
type Op = { any }
local ops: { Op }? = nil
local frames = 0
-- The parts that were moved since the last scene, and in how many frames.
local movedSince: { [any]: boolean } = {}
local movedFrames = 0
local start: { any } = {}
local started: { [any]: { [string]: any } } = {}

function recorder.new(object: any, class: string, like: any?)
	made += 1
	local properties = if like ~= nil and known[like] ~= nil then table.clone(known[like].properties) else {}
	properties.Parent = nil
	known[object] = { class = class, properties = properties, order = made }
	if ops ~= nil then
		table.insert(ops, { "new", object, class, table.clone(properties) })
	end
end

function recorder.set(object: any, name: string, value: any)
	known[object].properties[name] = value
	if ops ~= nil then
		table.insert(ops, { "set", object, name, value })
	end
end

function recorder.destroy(object: any)
	known[object] = nil
	destroyed[object] = true
	if ops ~= nil then
		table.insert(ops, { "destroy", object })
	end
end

function recorder.moved(parts: { any }, at: { any })
	for i, part in parts do
		known[part].properties.CFrame = at[i]
	end
	if ops ~= nil then
		for _, part in parts do
			movedSince[part] = true
		end
		table.insert(ops, { "move", table.clone(parts), table.clone(at) })
	end
end

local camera: any = nil
local view: { number } = {}
function recorder.camera(workspace: any)
	camera = workspace
end

-- Those that are in the game: what they are in, up to the last one, isn't destroyed. An object in what the stand-ins don't know is.
local function living(object: any): boolean
	local at = object
	while known[at] ~= nil do
		at = known[at].properties.Parent
		if at == nil then
			return false
		end
	end
	return destroyed[at] == nil
end

local out = buffer.create(1048576)
local size = 0
local function room(count: number)
	if size + count > buffer.len(out) then
		local larger = buffer.create(buffer.len(out) * 2)
		buffer.copy(larger, 0, out)
		out = larger
	end
end
local function u8(value: number)
	room(1)
	buffer.writeu8(out, size, value)
	size += 1
end
local function u16(value: number)
	room(2)
	assert(value >= 0 and value < 65536, "recorder: too many")
	buffer.writeu16(out, size, value)
	size += 2
end
local function f32(value: number)
	room(4)
	buffer.writef32(out, size, value)
	size += 4
end
-- A text the first time as its number, its length and itself, and then as its number.
local texts: { [string]: number }, count = {}, 0
local function text(value: string)
	local number = texts[value]
	if number ~= nil then
		u16(number)
		return
	end
	count += 1
	texts[value] = count
	u16(count)
	u16(#value)
	room(#value)
	buffer.writestring(out, size, value)
	size += #value
end
local function at(value: any)
	f32(value.X)
	f32(value.Y)
	f32(value.Z)
	for n = 1, 9 do
		room(2)
		buffer.writei16(out, size, math.round(value.m[n] * 32767))
		size += 2
	end
end

-- An object by its number, from 1. 0 is what the world is in, and 1 more than all what the interface is in.
local numbers: { [any]: number }, numbered = {}, 0
local INTERFACE = 65535
local function number(object: any): number
	local found = numbers[object]
	if found == nil then
		numbered += 1
		found = numbered
		numbers[object] = found
	end
	return found
end

local skipped: { [string]: number } = {}
-- An object's number, a property's name, and its value after a letter for its type. Nothing, if it can't be written.
local function property(object: any, class: string, name: string, value: any)
	local kind = type(value)
	local letter: string? = nil
	if name == "Parent" then
		letter = "p"
	elseif kind == "boolean" then
		letter = "b"
	elseif kind == "number" then
		letter = "n"
	elseif kind == "string" then
		letter = "s"
	elseif kind == "vector" then
		letter = "v"
	elseif kind == "table" and value.m ~= nil then
		letter = "f"
	elseif kind == "table" and value.R ~= nil then
		letter = "c"
	elseif kind == "table" and type(value.X) == "table" then
		letter = "u"
	elseif kind == "table" and type(value.X) == "number" and value.Z == nil then
		letter = "2"
	elseif kind == "userdata" and string.sub(tostring(value), 1, 5) == "Enum." then
		letter = "e"
	elseif string.find(name, "Content", 1, true) ~= nil then
		-- An image that was made as the game runs. Replay shows one of its own.
		letter = "i"
	end
	if letter == nil then
		local key = `{class}.{name}: {typeof(value)}`
		skipped[key] = (skipped[key] or 0) + 1
		return
	end
	u8(1)
	u16(number(object))
	text(name)
	u8(string.byte(letter))
	if letter == "p" then
		u16(
			if value == nil
				then 0
				elseif known[value] ~= nil or numbers[value] ~= nil then number(value)
				elseif class == "ScreenGui" then INTERFACE
				else INTERFACE - 1
		)
	elseif letter == "b" then
		u8(if value then 1 else 0)
	elseif letter == "n" then
		f32(value)
	elseif letter == "s" then
		text(value)
	elseif letter == "v" then
		f32(value.X)
		f32(value.Y)
		f32(value.Z)
	elseif letter == "f" then
		at(value)
	elseif letter == "c" then
		f32(value.R)
		f32(value.G)
		f32(value.B)
	elseif letter == "u" then
		f32(value.X.Scale)
		f32(value.X.Offset)
		f32(value.Y.Scale)
		f32(value.Y.Offset)
	elseif letter == "2" then
		f32(value.X)
		f32(value.Y)
	else
		-- An Enum's item, or an image.
		text(tostring(value))
	end
end

-- A new object: 2, its number, its class, and then its properties, the parent last, as Roblox's guide asks for.
local function object(which: any, class: string, properties: { [string]: any })
	u8(2)
	u16(number(which))
	text(class)
	local names = {}
	for name in properties do
		if name ~= "Parent" then
			table.insert(names, name)
		end
	end
	table.sort(names)
	for _, name in names do
		property(which, class, name, properties[name])
	end
end

local DIGITS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function base64(from: number, to: number): string
	local text_ = buffer.create((to - from) // 3 * 4)
	local put = 0
	for i = from, to - 3, 3 do
		local bits = buffer.readu8(out, i) * 65536 + buffer.readu8(out, i + 1) * 256 + buffer.readu8(out, i + 2)
		for shift = 18, 0, -6 do
			buffer.writeu8(text_, put, string.byte(DIGITS, bit32.extract(bits, shift, 6) + 1))
			put += 1
		end
	end
	return buffer.tostring(text_)
end

-- What is drawn in the world: one row for each decal, gui or part of one color, as tools/calls says it.
type Shown = { [string]: any }
local scenes: { { parts: { Shown }, view: { number }, frames: number } } = {}

local function image(properties: { [string]: any }): string
	local content = properties.TextureContent or properties.ImageContent
	local name = properties.Texture or properties.Image
	-- An uploaded one's name, or which image it is that was made as the game runs.
	return if content ~= nil
			and tostring(content) ~= ""
			and (name == nil or name == "")
		then `made {tostring(content)}`
		else tostring(name or "")
end

-- Which part of an image shows: its left, top, width and height, in shares of it for a Decal and in pixels for a label. Mirrored is the same.
local function cell(properties: { [string]: any }): { number }
	local from = properties.UVOffset or properties.ImageRectOffset or { X = 0, Y = 0 }
	local size_ = properties.UVScale or properties.ImageRectSize or { X = 1, Y = 1 }
	return {
		from.X + math.min(0, size_.X),
		from.Y + math.min(0, size_.Y),
		math.abs(size_.X),
		math.abs(size_.Y),
	}
end

local function scene()
	local on: { [any]: { any } } = {}
	for which, of in known do
		local parent = of.properties.Parent
		if parent ~= nil then
			on[parent] = on[parent] or {}
			table.insert(on[parent], which)
		end
	end
	local parts: { Shown } = {}
	for which, of in known do
		if string.find(of.class, "Part", 1, true) == nil or not living(which) then
			continue
		end
		local its = of.properties
		local where, size_ = its.CFrame, its.Size
		if where == nil or size_ == nil or where.Y < -5000 then
			continue
		end
		local m = where.m
		if of.class == "Part" and m[5] < -0.5 then
			-- It lies there with its picture down.
			continue
		end
		local row: Shown = {
			id = of.order,
			class = of.class,
			at = { where.X, where.Y, where.Z },
			-- How far it reaches along X and Z, however it is turned.
			wide = math.abs(m[1]) * size_.x + math.abs(m[2]) * size_.y + math.abs(m[3]) * size_.z,
			deep = math.abs(m[7]) * size_.x + math.abs(m[8]) * size_.y + math.abs(m[9]) * size_.z,
			clear = its.Transparency or 0,
			moved = movedSince[which] == true,
			decals = {},
			guis = {},
		}
		for _, child in on[which] or {} do
			local its_ = known[child]
			if its_.class == "Decal" or its_.class == "Texture" then
				table.insert(row.decals, {
					order = its_.order,
					image = image(its_.properties),
					clear = its_.properties.Transparency or 0,
					cell = cell(its_.properties),
				})
			elseif its_.class == "SurfaceGui" and its_.properties.Enabled ~= false then
				local labels = {}
				for _, label in on[child] or {} do
					local of_ = known[label]
					if of_.properties.Visible ~= false then
						table.insert(labels, {
							order = of_.properties.ZIndex or 1,
							image = image(of_.properties),
							cell = cell(of_.properties),
							clear = if of_.class == "ImageLabel" then of_.properties.ImageTransparency or 0 else 0,
						})
					end
				end
				table.sort(labels, function(a, b)
					return a.order < b.order
				end)
				table.insert(row.guis, labels)
			end
		end
		table.insert(parts, row)
	end
	table.sort(parts, function(a, b)
		return a.id < b.id
	end)
	local look = camera.CurrentCamera
	table.insert(scenes, {
		parts = parts,
		view = { look.CFrame.X, look.CFrame.Y, look.CFrame.Z, look.FieldOfView },
		frames = movedFrames,
	})
	table.clear(movedSince)
	movedFrames = 0
end

local function finish(all: { Op })
	for _, value in view do
		f32(value)
	end
	-- What there is at the start, what is in something after that.
	for _, which in start do
		local properties = table.clone(started[which])
		properties[""] = nil
		object(which, started[which][""], properties)
	end
	for _, which in start do
		property(which, started[which][""], "Parent", started[which].Parent)
	end
	-- 3 ends a frame, and the start.
	u8(3)
	local classes: { [any]: string } = {}
	for _, which in start do
		classes[which] = started[which][""]
	end
	for _, op in all do
		if op[1] == "frame" then
			u8(3)
		elseif op[1] == "new" then
			classes[op[2]] = op[3]
			object(op[2], op[3], op[4])
		elseif op[1] == "set" then
			if classes[op[2]] ~= nil then
				property(op[2], classes[op[2]], op[3], op[4])
			end
		elseif op[1] == "destroy" then
			if classes[op[2]] ~= nil then
				u8(4)
				u16(number(op[2]))
			end
		elseif op[1] == "move" then
			-- So many parts, and where each goes.
			local parts, places = op[2], op[3]
			u8(5)
			u16(#parts)
			for i, part in parts do
				u16(number(part))
				at(places[i])
			end
		end
	end
	u8(0)
	while size % 3 ~= 0 do
		u8(0)
	end
	local path = recorder.path :: string
	if fs.isDir(path) then
		for _, name in fs.readDir(path) do
			if string.match(name, "^%d+%.luau$") ~= nil then
				fs.removeFile(`{path}/{name}`)
			end
		end
	else
		fs.writeDir(path)
	end
	local pieces = 0
	for from = 0, size - 1, PIECE // 4 * 3 do
		pieces += 1
		local text_ = base64(from, math.min(size, from + PIECE // 4 * 3))
		fs.writeFile(`{path}/{pieces}.luau`, `return "{text_}"\n`)
	end
	fs.writeFile(`{path}/scenes.json`, serde.encode("json", scenes))
	print(`recorded {frames} frames, {#start} objects and {#all} changes in {pieces} modules, {size} bytes`)
	for key, times in skipped do
		print(`  left out: {key}, {times} times`)
	end
end

-- meter.luau: the script measures now.
function recorder.begin()
	if recorder.path == nil or ops ~= nil or frames > 0 then
		return
	end
	-- One that doesn't get to its end leaves none, and not the last one's.
	local scenesPath = `{recorder.path}/scenes.json`
	if fs.isFile(scenesPath) then
		fs.removeFile(scenesPath)
	end
	local look = camera.CurrentCamera
	view = { look.CFrame.X, look.CFrame.Y, look.CFrame.Z, look.FieldOfView }
	for which, of in known do
		if living(which) then
			table.insert(start, which)
			local copy = table.clone(of.properties)
			-- Its class, under no property's name.
			copy[""] = of.class
			started[which] = copy
		end
	end
	table.sort(start, function(a, b)
		return known[a].order < known[b].order
	end)
	for _, which in start do
		number(which)
	end
	ops = {}
end

-- meter.luau: a frame is over.
function recorder.frame()
	local all = ops
	if all == nil then
		return
	end
	frames += 1
	table.insert(all, { "frame" })
	movedFrames += 1
	if frames % SCENE == 0 then
		scene()
	end
	if frames >= FRAMES then
		ops = nil
		finish(all)
	end
end

return recorder
