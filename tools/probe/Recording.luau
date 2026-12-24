--!strict
-- Rodustry: original file (GPL-3.0).
-- Reads what tools/frame/recorder wrote down of a client's frames, and does it again. The images are pages of Ways': another one for each of the
-- game's.
--
--   local recording = Recording.read(folder)              its modules, 1 and so on
--   recording.make(folder, options) -> step, clean        for a Way of Meter's. options say what is there, and what changes
--# selene: allow(undefined_variable)
local Players = game:GetService("Players")

local Ways = require("./Ways")

local Recording = {}

-- What a change is: "set", "new", "destroy" or "move". name is of the property that is set, or of the class that is new.
type Change = { kind: string, id: number, name: string, value: any, parts: { number }?, frames: { CFrame }? }
type Made = { id: number, class: string, properties: { Change }, parent: number, side: string }

export type Options = {
	-- Whether the sprites of the world and the interface are there. "still": as at the start.
	world: ("still" | "changes")?,
	interface: ("still" | "changes")?,
	-- Which changes are done. All, without it.
	wants: ((kind: string, name: string, side: string) -> boolean)?,
	-- Which objects are there. All, without it.
	has: ((made: Made, away: boolean) -> boolean)?,
	-- Every image from the same page.
	onePage: boolean?,
}

export type Recording = {
	frames: number,
	-- What stands where, for Meter's option look.
	look: () -> (),
	make: (folder: Folder, options: Options) -> ((frame: number) -> boolean, () -> ()),
	-- What Roblox didn't take, by "Class.Property".
	refused: { [string]: string },
}

local WORLD, INTERFACE = 65534, 65535

local function bytes(folder: Instance): buffer
	local digits = {}
	for n = 0, 63 do
		digits[string.byte("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", n + 1)] = n
	end
	local pieces: { string }, length = {}, 0
	while folder:FindFirstChild(tostring(#pieces + 1)) ~= nil do
		local piece = (require :: any)(folder:FindFirstChild(tostring(#pieces + 1))) :: string
		table.insert(pieces, piece)
		length += #piece
	end
	local out, at = buffer.create(length // 4 * 3), 0
	for _, piece in pieces do
		for i = 1, #piece, 4 do
			local a, b, c, d = string.byte(piece, i, i + 3)
			local bits = digits[a] * 262144 + digits[b] * 4096 + digits[c] * 64 + digits[d]
			buffer.writeu8(out, at, bit32.rshift(bits, 16))
			buffer.writeu8(out, at + 1, bit32.extract(bits, 8, 8))
			buffer.writeu8(out, at + 2, bit32.band(bits, 255))
			at += 3
		end
		task.wait()
	end
	return out
end

-- "Enum.Font.Roboto".
local function enum(name: string): any
	local parts = string.split(name, ".")
	return (Enum :: any)[parts[2]][parts[3]]
end

function Recording.read(folder: Instance): Recording
	local data, at = bytes(folder), 0
	local function u8(): number
		at += 1
		return buffer.readu8(data, at - 1)
	end
	local function u16(): number
		at += 2
		return buffer.readu16(data, at - 2)
	end
	local function f32(): number
		at += 4
		return buffer.readf32(data, at - 4)
	end
	local texts: { string } = {}
	local function text(): string
		local number = u16()
		if texts[number] == nil then
			local length = u16()
			texts[number] = buffer.readstring(data, at, length)
			at += length
		end
		return texts[number]
	end
	local function frame(): CFrame
		local x, y, z = f32(), f32(), f32()
		local m = table.create(9)
		for n = 1, 9 do
			m[n] = buffer.readi16(data, at) / 32767
			at += 2
		end
		return CFrame.new(x, y, z, m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9])
	end
	-- An image's page, by the order they come in.
	local pageOf: { [string]: number }, pageCount = {}, 0
	local function page(name: string): number
		if pageOf[name] == nil then
			pageCount += 1
			pageOf[name] = pageCount
		end
		return pageOf[name]
	end
	local function property(): Change
		local id, name, letter = u16(), text(), string.char(u8())
		local value: any
		if letter == "p" then
			value = u16()
		elseif letter == "b" then
			value = u8() == 1
		elseif letter == "n" then
			value = f32()
		elseif letter == "s" then
			value = text()
			if (name == "Image" or name == "Texture") and value ~= "" then
				name, value = if name == "Image" then "ImageContent" else "TextureContent", { page = page(value) }
			end
		elseif letter == "v" then
			value = Vector3.new(f32(), f32(), f32())
		elseif letter == "f" then
			value = frame()
		elseif letter == "c" then
			value = Color3.new(f32(), f32(), f32())
		elseif letter == "u" then
			value = UDim2.new(f32(), f32(), f32(), f32())
		elseif letter == "2" then
			value = Vector2.new(f32(), f32())
		elseif letter == "e" then
			value = enum(text())
		else
			value = { page = page(text()) }
		end
		return { kind = "set", id = id, name = name, value = value }
	end

	local eye = Vector3.new(f32(), f32(), f32())
	local fieldOfView = f32()
	-- Those of the start, and what each frame does. A new object comes with its first properties.
	local start: { Made }, byId: { [number]: Made }, frames: { { any } } = {}, {}, {}
	local now: { any } = {}
	local last: Made? = nil
	while true do
		local kind = u8()
		if kind == 0 then
			break
		elseif kind == 1 then
			local change = property()
			if change.name == "Parent" then
				local of = byId[change.id]
				if of ~= nil and of.parent == 0 then
					of.parent = change.value
				end
				last = nil
			end
			if last ~= nil and last.id == change.id then
				table.insert(last.properties, change)
			else
				table.insert(now, change)
			end
		elseif kind == 2 then
			local made: Made = { id = u16(), class = text(), properties = {}, parent = 0, side = "world" }
			byId[made.id] = made
			table.insert(now, { kind = "new", id = made.id, name = made.class, value = made })
			last = made
		elseif kind == 3 then
			table.insert(frames, now)
			now, last = {}, nil
			if #frames % 5 == 0 then
				task.wait()
			end
		elseif kind == 4 then
			table.insert(now, { kind = "destroy", id = u16(), name = "" })
			last = nil
		elseif kind == 5 then
			local count = u16()
			local parts, places = table.create(count), table.create(count)
			for n = 1, count do
				parts[n], places[n] = u16(), frame()
			end
			table.insert(now, { kind = "move", id = 0, name = "", parts = parts, frames = places })
			last = nil
		else
			error(`what comes at {at} is no record: {kind}`)
		end
	end
	for _, change in table.remove(frames, 1) :: { any } do
		if change.kind == "new" then
			table.insert(start, change.value)
		end
	end
	for _, made in byId do
		local up = made.parent
		while byId[up] ~= nil do
			up = byId[up].parent
		end
		made.side = if up == INTERFACE then "interface" else "world"
	end

	-- Parts that are far below at the start and never come up, and what isn't Visible and never is, with what is on them.
	local moved: { [number]: boolean } = {}
	for _, changes in frames do
		for _, change in changes do
			if change.kind == "move" then
				for n, id in change.parts do
					moved[id] = moved[id] or change.frames[n].Y > -5000
				end
			elseif change.name == "Visible" and change.value == true then
				moved[change.id] = true
			end
		end
	end
	local function isAway(made: Made): boolean
		for _, change in made.properties do
			if
				(change.name == "CFrame" and change.value.Y < -5000)
				or (change.name == "Visible" and change.value == false)
			then
				if not moved[made.id] then
					return true
				end
			end
		end
		local up = byId[made.parent]
		return up ~= nil and isAway(up)
	end

	local refused: { [string]: string } = {}
	local pages = Ways.pages(pageCount, 1024)

	local function make(into: Folder, options: Options): ((frame: number) -> boolean, () -> ())
		local wants, has = options.wants, options.has
		local objects: { [number]: any } = {}
		local gui = Instance.new("Folder")
		gui.Name = "ProbeInterface"
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

		local function valueOf(change: Change): any
			local value = change.value
			if type(value) == "table" and value.page ~= nil then
				return pages[if options.onePage then 1 else value.page].content
			end
			return value
		end
		local function set(object: Instance, change: Change)
			local key = `{object.ClassName}.{change.name}`
			if refused[key] ~= nil then
				return
			end
			local ok, why = pcall(function()
				(object :: any)[change.name] = valueOf(change)
			end)
			if not ok then
				refused[key] = tostring(why)
			end
		end
		local function under(parent: number): any
			return if parent == INTERFACE then gui elseif parent == WORLD then into else objects[parent]
		end
		local function build(made: Made): any
			local ok, object = pcall(Instance.new :: any, made.class)
			if not ok then
				refused[made.class] = tostring(object)
				return nil
			end
			for _, change in made.properties do
				set(object, change)
			end
			objects[made.id] = object
			return object
		end
		local function wanted(made: Made): boolean
			local there = if made.side == "world" then options.world else options.interface
			return there ~= nil and (has == nil or has(made, isAway(made)))
		end

		local first: { Made }, isFirst: { [number]: boolean } = {}, {}
		for _, made in start do
			if wanted(made) then
				table.insert(first, made)
				isFirst[made.id] = true
				build(made)
			end
		end
		for _, made in first do
			local object = objects[made.id]
			if object ~= nil then
				object.Parent = under(made.parent)
			end
		end

		-- The changes that are done, and what takes them back once all are.
		local lists: { { Change } } = {}
		local back: { () -> () } = {}
		local seen: { [string]: boolean } = {}
		local function restore(id: number, name: string)
			local key = `{id} {name}`
			local object = objects[id]
			if seen[key] or object == nil then
				return
			end
			seen[key] = true
			local ok, was = pcall(function(): any
				return (object :: any)[name]
			end)
			if ok then
				table.insert(back, function()
					local which = objects[id]
					if which ~= nil then
						(which :: any)[name] = was
					end
				end)
			end
		end
		for n, changes in frames do
			local list: { Change } = {}
			for _, change in changes do
				local made = byId[change.id]
				local side = if made ~= nil then made.side else "world"
				if
					(if side == "world" then options.world else options.interface) ~= "changes"
					or (wants ~= nil and not wants(change.kind, change.name, side))
				then
					continue
				end
				if change.kind == "set" then
					if made ~= nil and refused[`{made.class}.{change.name}`] ~= nil then
						continue
					end
					if change.name ~= "Parent" then
						restore(change.id, change.name)
						change = { kind = "set", id = change.id, name = change.name, value = valueOf(change) }
					end
				elseif change.kind == "move" then
					for _, id in change.parts :: { number } do
						restore(id, "CFrame")
					end
				end
				table.insert(list, change)
			end
			lists[n] = list
		end

		local function again()
			for id, object in objects do
				if not isFirst[id] then
					object:Destroy()
					objects[id] = nil
				end
			end
			for _, made in first do
				if objects[made.id] == nil then
					local object = build(made)
					if object ~= nil then
						object.Parent = under(made.parent)
					end
				end
			end
			for _, undo in back do
				undo()
			end
		end

		local function step(count: number): boolean
			local n = (count - 1) % (#lists + 1) + 1
			local list = lists[n]
			if list == nil then
				-- All are done. This frame isn't timed.
				again()
				return true
			end
			for _, change in list do
				local object = objects[change.id]
				if change.kind == "move" then
					local parts, places = {}, {}
					local at_ = change.frames :: { CFrame }
					for i, id in change.parts :: { number } do
						local part = objects[id]
						if part ~= nil then
							table.insert(parts, part :: BasePart)
							table.insert(places, at_[i])
						end
					end
					if #parts > 0 then
						workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
					end
				elseif change.kind == "new" then
					build(change.value)
				elseif object ~= nil then
					if change.kind == "destroy" then
						object:Destroy()
						objects[change.id] = nil
					elseif change.name == "Parent" then
						object.Parent = if change.value == 0 then nil else under(change.value)
					else
						(object :: any)[change.name] = change.value
					end
				end
			end
			return false
		end
		return step, function()
			gui:Destroy()
		end
	end

	return {
		frames = #frames,
		look = function()
			local camera = workspace.CurrentCamera
			camera.FieldOfView = fieldOfView
			camera.CFrame = CFrame.fromMatrix(eye, Vector3.new(1, 0, 0), Vector3.new(0, 0, -1), Vector3.new(0, 1, 0))
		end,
		make = make,
		refused = refused,
	}
end

return Recording
