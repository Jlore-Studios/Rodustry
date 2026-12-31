--!strict
-- Rodustry: original file (GPL-3.0).
-- Light stand-ins for Roblox's datatypes and Instances, for tools/frame/client. Lune's own do what Roblox's do, and take
-- many times as long, so a frame's time would be mostly theirs. These hold what they are given, count it, and do no more:
-- no picture can be taken of them.
--
-- standins.told has how often each property was set and each object made or moved, by "Part.Size", since it was cleared.
-- With CENSUS=1, standins.census() says which objects there are (tools/memory), and with GUIS=1 standins.guis() what became of each
-- ScreenGui (tools/play/stands.txt).
local process = require("@lune/process") :: any
local roblox: any = require("@lune/roblox")

local jump = require("./jump")
local recorder = require("./recorder")

local standins = {}

standins.told = {} :: { [string]: number }
jump.told = standins.told
local told = standins.told

-- Hears of each property that is set, and "Destroy" of an object that is gone (tools/states/counter).
standins.hears = nil :: ((object: any, name: string, value: any) -> ())?

local function tell(name: string, count: number)
	told[name] = (told[name] or 0) + count
end
standins.tell = tell

-- A CFrame that is nowhere: what is made of it costs as much, and nobody looks. over: it is turned over, so a picture on it looks down.
local Frame: any = { UpVector = { X = 0, Y = 1, Z = 0 } }
Frame.__index = Frame
local DOWN = { X = 0, Y = -1, Z = 0 }
local function frame(x: number, y: number, z: number): any
	return setmetatable({ X = x, Y = y, Z = z }, Frame)
end
function Frame.__mul(a: any, b: any): any
	local new = frame(a.X, a.Y, a.Z)
	if b.over and not a.over then
		new.over, new.UpVector = true, DOWN
	end
	return new
end
-- And a Vector3 further on.
function Frame.__add(a: any, b: any): any
	local new = frame(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
	new.over, new.UpVector = a.over, a.UpVector
	return new
end
function Frame.Inverse(self: any): any
	return self
end
standins.CFrame = {
	new = function(x: any, y: number?, z: number?, ...: number): any
		if type(x) == "number" then
			local new = frame(x, y or 0, z or 0)
			if select(5, ...) == -1 then
				new.over, new.UpVector = true, DOWN
			end
			return new
		elseif x ~= nil then
			return frame(x.X, x.Y, x.Z)
		end
		return frame(0, 0, 0)
	end,
	Angles = function(_x: number, _y: number, _z: number): any
		return frame(0, 0, 0)
	end,
	fromMatrix = function(at: any, _x: any, _y: any, _z: any?): any
		return frame(at.X, at.Y, at.Z)
	end,
}

if recorder.path ~= nil then
	standins.CFrame = recorder.CFrame
end

-- As in Roblox, a Vector3 is a value of the language's own, whose x is X too.
standins.Vector3 = {
	new = function(x: number?, y: number?, z: number?): any
		return vector.create(x or 0, y or 0, z or 0)
	end,
	zero = vector.zero,
	one = vector.one,
}

local Pair: any = {}
local function pair(x: number?, y: number?): any
	return setmetatable({ X = x or 0, Y = y or 0 }, Pair)
end
function Pair.__add(a: any, b: any): any
	return pair(a.X + b.X, a.Y + b.Y)
end
function Pair.__sub(a: any, b: any): any
	return pair(a.X - b.X, a.Y - b.Y)
end
function Pair.__mul(a: any, b: number): any
	return pair(a.X * b, a.Y * b)
end
function Pair.__div(a: any, b: number): any
	return pair(a.X / b, a.Y / b)
end
standins.Vector2 = { new = pair, zero = pair(0, 0), one = pair(1, 1) }

standins.Rect = {
	new = function(a: number, b: number, c: number, d: number): any
		return { Min = pair(a, b), Max = pair(c, d), Width = c - a, Height = d - b }
	end,
}

standins.UDim2 = {
	new = function(a: number?, b: number?, c: number?, d: number?): any
		return { X = { Scale = a or 0, Offset = b or 0 }, Y = { Scale = c or 0, Offset = d or 0 } }
	end,
	fromScale = function(x: number, y: number): any
		return { X = { Scale = x, Offset = 0 }, Y = { Scale = y, Offset = 0 } }
	end,
	fromOffset = function(x: number, y: number): any
		return { X = { Scale = 0, Offset = x }, Y = { Scale = 0, Offset = y } }
	end,
}

-- Two of the same numbers are equal, as Roblox's are: the client asks before it tells a part its color.
local Shade: any = {}
function Shade.__eq(a: any, b: any): boolean
	return a.R == b.R and a.G == b.G and a.B == b.B
end
local function color(r: number?, g: number?, b: number?): any
	return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, Shade)
end
standins.Color3 = {
	new = color,
	fromRGB = function(r: number, g: number, b: number): any
		return color(r / 255, g / 255, b / 255)
	end,
	fromHex = function(hex: string): any
		local value = tonumber(hex, 16) :: number
		return color((value // 65536) / 255, (value // 256 % 256) / 255, (value % 256) / 255)
	end,
}

-- Lune finds each enum by its name anew. Roblox's compiler keeps what a name leads to.
standins.Enum = setmetatable({}, {
	__index = function(enums: any, name: string): any
		local enum = setmetatable({}, {
			__index = function(items: any, item: string): any
				local value = roblox.Enum[name][item]
				rawset(items, item, value)
				return value
			end,
		})
		rawset(enums, name, enum)
		return enum
	end,
})

local PROPERTIES = "\0properties"
local methods: any = {}

-- What a new object of any class has of what the client reads of one.
local function defaults(class: string): any
	return {
		ClassName = class,
		Name = class,
		Visible = true,
		ZIndex = 1,
		Transparency = 0,
		Size = if string.find(class, "Part", 1, true) ~= nil then vector.create(4, 1, 2) else standins.UDim2.new(),
		Position = standins.UDim2.new(),
		CFrame = frame(0, 0, 0),
		IsLoaded = class == "Sound",
		IsPlaying = false,
		Color3 = color(1, 1, 1),
		-- Nobody fires one here: Roblox's own menu does.
		Event = if class == "BindableEvent" then { Connect = function() end } else nil,
	}
end

-- What was told in each ScreenGui since standins.guis() was called last: how often, and how often what has it laid out.
type Told = { told: number, laid: number }
local toldIn: { [any]: Told }? = if process.env.GUIS ~= nil then setmetatable({}, { __mode = "k" }) :: any else nil
-- What has Roblox lay out the whole of a ScreenGui (docs/lanes/roughscreen.md).
local LAYS = { Position = true, Size = true, Rotation = true, Visible = true, Parent = true, Enabled = true }

-- The ScreenGui that an object is in, or is.
local function guiOf(object: any): any
	local at = object
	while type(at) == "table" and rawget(at, PROPERTIES) ~= nil do
		local properties = at[PROPERTIES]
		if properties.ClassName == "ScreenGui" then
			return at
		end
		at = properties.Parent
	end
	return nil
end

local function note(object: any, lays: boolean)
	local gui = guiOf(object)
	if gui == nil or toldIn == nil then
		return
	end
	local own = toldIn[gui]
	if own == nil then
		own = { told = 0, laid = 0 }
		toldIn[gui] = own
	end
	(own :: Told).told += 1
	(own :: Told).laid += if lays then 1 else 0
end

local Object: any = {}
function Object.__index(self: any, name: string): any
	local value = rawget(self, PROPERTIES)[name]
	return if value ~= nil then value else methods[name]
end
function Object.__newindex(self: any, name: string, value: any)
	local properties = rawget(self, PROPERTIES)
	local key = `{properties.ClassName}.{name}`
	told[key] = (told[key] or 0) + 1
	if toldIn ~= nil and name == "Parent" then
		-- What it leaves is laid out too.
		note(self, true)
	end
	properties[name] = value
	if toldIn ~= nil then
		note(self, LAYS[name] == true)
	end
	if name == "Texture" and jump.on then
		jump.shows(value)
	end
	if recorder.path ~= nil then
		recorder.set(self, name, value)
	end
	if standins.hears ~= nil then
		standins.hears(self, name, value)
	end
end

-- Every object that something still holds, for the census.
local objects: { [any]: boolean }? = if process.env.CENSUS ~= nil or toldIn ~= nil
	then setmetatable({}, { __mode = "k" }) :: any
	else nil

local function make(class: string, like: any?): any
	tell(`new {class}`, 1)
	local object = setmetatable({ [PROPERTIES] = defaults(class) }, Object)
	if objects ~= nil then
		objects[object] = true
	end
	if recorder.path ~= nil then
		recorder.new(object, class, like)
	end
	return object
end

function methods.Clone(self: any): any
	local copy = make(self.ClassName, self)
	for name, value in self[PROPERTIES] do
		copy[PROPERTIES][name] = value
	end
	return copy
end
function methods.Destroy(self: any)
	tell(`{self.ClassName}:Destroy`, 1)
	if standins.hears ~= nil then
		standins.hears(self, "Destroy", nil)
	end
	if recorder.path ~= nil then
		recorder.destroy(self)
	end
	if objects ~= nil then
		note(self, true)
		self[PROPERTIES].destroyed = true
	end
end
function methods.GetChildren(_self: any): { any }
	return {}
end
methods.GetDescendants = methods.GetChildren
function methods.FindFirstChild(_self: any, _name: string): any
	return nil
end
methods.FindFirstChildOfClass = methods.FindFirstChild
function methods.IsA(self: any, class: string): boolean
	return self.ClassName == class
end
-- A Sound has arrived, and is done when the engine's own clock says so.
function methods.Play(_self: any) end
methods.Stop, methods.Pause, methods.Resume, methods.SetListener =
	methods.Play, methods.Play, methods.Play, methods.Play
function methods.SetAttribute(_self: any, _name: string, _value: any) end

standins.Instance = { new = make }

-- A mesh that is made as the game runs. What is made in it has a number, and what is done to it is counted.
function standins.mesh(): any
	local made = 0
	return setmetatable({}, {
		__index = function(_: any, name: string): any
			return function(): number
				tell(`EditableMesh:{name}`, 1)
				made += 1
				return made
			end
		end,
	})
end

-- An image that is made as the game runs, of which nobody sees the pixels. What is done to it is counted.
function standins.image(size: any): any
	return setmetatable({ Size = size }, {
		__index = function(_: any, name: string): any
			return function(): any
				tell(`EditableImage:{name}`, 1)
				return nil
			end
		end,
	})
end

export type Gui = {
	gui: any,
	name: string,
	on: boolean,
	order: number,
	objects: number,
	texts: number,
	told: number,
	laid: number,
}

-- The ScreenGuis there are, from the back: how many GuiObjects each has, how many of them are texts, how often one of them was told something since the last
-- call, and how often something that has Roblox lay the whole of it out.
function standins.guis(): { Gui }
	local found: { [any]: Gui } = {}
	local list: { Gui } = {}
	local tells = assert(toldIn, "standins.guis: GUIS=1")
	for object in assert(objects, "standins.guis: GUIS=1") do
		local at: any = object
		local gone = false
		while type(at) == "table" and rawget(at, PROPERTIES) ~= nil do
			local properties = at[PROPERTIES]
			gone = gone or properties.destroyed == true
			if properties.ClassName == "ScreenGui" then
				break
			end
			at = properties.Parent
		end
		if gone or type(at) ~= "table" or rawget(at, PROPERTIES) == nil or at.Parent == nil then
			continue
		end
		local gui = found[at]
		if gui == nil then
			local was = tells[at]
			gui = {
				gui = at,
				name = at.Name,
				on = at.Enabled ~= false,
				order = at.DisplayOrder or 0,
				objects = 0,
				texts = 0,
				told = if was ~= nil then was.told else 0,
				laid = if was ~= nil then was.laid else 0,
			}
			found[at] = gui
			table.insert(list, gui)
		end
		local class = object.ClassName
		if class ~= "ScreenGui" and string.sub(class, 1, 2) ~= "UI" then
			(gui :: Gui).objects += 1
			(gui :: Gui).texts += if class == "TextLabel" then 1 else 0
		end
	end
	table.clear(tells)
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	return list
end

export type Living = { place: string, class: string, count: number, away: number }

-- The objects that are in the game, by the folder or the gui they are in and their class: how many, and how many of them are
-- hidden: a part that waits far below the world or lies with its picture down, what is on it, and what isn't Visible.
function standins.census(): { Living }
	local found: { [string]: Living } = {}
	local list: { Living } = {}
	for object in assert(objects, "standins.census: CENSUS=1") do
		local at, top, gone, away = object, object, false, false
		while type(at) == "table" do
			local properties = at[PROPERTIES]
			gone = gone or properties.destroyed == true
			local where = properties.CFrame
			away = away
				or not properties.Visible
				or (type(where) == "table" and (where.Y < -5000 or where.over == true))
			top = at
			at = properties.Parent
		end
		if gone or at == nil then
			continue
		end
		local key = `{top.Name} {object.ClassName}`
		local living = found[key]
		if living == nil then
			living = { place = top.Name, class = object.ClassName, count = 0, away = 0 }
			found[key] = living
			table.insert(list, living)
		end
		living.count += 1
		living.away += if away then 1 else 0
	end
	table.sort(list, function(a, b)
		return if a.count ~= b.count then a.count > b.count else a.place .. a.class < b.place .. b.class
	end)
	return list
end

return standins
