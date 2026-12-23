--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's client for tools/play (run.sh starts it): `lune run tools/play/client <port> <script> [folder]`. It
-- loads the game, joins the server on that port, runs the script, and prints what the log warned of. Environment: PHONE=1
-- for a player who only has fingers, MENU=1 to stay in the main menu. With a folder, what is on the screen at the end goes there, for picture.js.
--
-- A script is Luau that plays. It has these at hand, besides Vars, Core and Vec2:
--
--   play(n)                   n ticks of the server, each with a frame of the client
--   server(code)              what the server's /eval answers
--   at(x, y)                  where a tile is in the window, as two numbers
--   move(x, y), click(x, y)   the mouse
--   down(), up()              its left button, where it is
--   drag(x, y, x2, y2)        with the button held
--   right(x, y)               a click with the right button
--   key(name)                 a key pressed and let go: Enum.KeyCode's name of it
--   hold(name, n)             a key held for n ticks
--   tap(x, y)                 a finger
--   swipe(x, y, x2, y2)
--   press(icon)               a click, or a phone's tap, on the first button with that icon (Icon's name)
--   say(text)                 a click, or a tap, on the button with that text
--   pick(block)               the block to build, by name; none without one
--   built(), "server" or not  the buildings there are, by the client or by the server
--   texts()                   every text on the screen, a line each
--   module(path)              a module of the game, by its path under src/core: "content/Blocks"
--   picture(name)             what is on the screen now, as <picture>-<name>.png beside the picture of the end
local fs = require("@lune/fs")
local luau = require("@lune/luau") :: any
local net = require("@lune/net") :: any
local process = require("@lune/process") :: any
local roblox = require("@lune/roblox") :: any
local serde = require("@lune/serde") :: any

local Base64Coder = require("../../src/core/arc/util/serialization/Base64Coder") :: any
local clients = require("../../tests/roblox/clients")
local Core = require("../../src/core/arc/Core") :: any
local Icon = require("../../src/core/gen/Icon") :: any
local json = require("../json") :: any
local lib = require("../upload/lib") :: any
local Pictures = require("../../roblox/client/Pictures") :: any
local pixels = require("../../tests/roblox/pixels") :: any
local PixmapIO = require("../../src/core/arc/graphics/PixmapIO") :: any
local players = require("../../tests/roblox/players")
local sounds = require("../../tests/roblox/sounds") :: any
local Vars = require("../../src/core/Vars") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any

local WIDTH, HEIGHT = 960, 600
local ASSETS = "upstream/mindustry/core/assets/"

local URL = `http://127.0.0.1:{process.args[1]}`
local script = fs.readFile(process.args[2])
local out: string? = process.args[3]
local phone = process.env.PHONE ~= nil

local player = players.setup()
local world = player.world

-- What tools/upload would put on Roblox, whose ids are here the pictures' numbers.
local host = {
	read = fs.readFile,
	exists = fs.isFile,
	hash = function(bytes: string): string
		return serde.hash("sha256", bytes)
	end,
}
local images = lib.images(host, json.decode(fs.readFile("data/upstream/sprites.json")), Pictures, { "hand" })
local ids: { [string]: string } = {}
for i, image in images do
	ids[host.hash(image.png)] = tostring(i)
	if out ~= nil then
		fs.writeFile(`{out}/{i}.png`, image.png)
	end
end
world.replicated.RodustryImages = { value = string.match((lib.module(host, images, ids)), "%[%[\n(.*)%]%]") }
local GameFiles = world.load("roblox/shared/GameFiles")
-- tools/files makes the pictures of the maps. Without them the game does, which takes it a while.
local function made(): { [string]: buffer }
	local all: { [string]: buffer } = {}
	for _, name in if fs.isDir("build/files/previews") then fs.readDir("build/files/previews") else {} do
		local piece = `build/files/previews/{name}/`
		all[`previews/{name}`] = if fs.isFile(piece .. "b1.txt")
			then Base64Coder.decode(fs.readFile(piece .. "b1.txt"))
			else buffer.fromstring(fs.readFile(piece .. "t1.txt"))
	end
	return all
end
local function filesIn(folder: string, found: { [string]: buffer }): { [string]: buffer }
	for _, name in fs.readDir(ASSETS .. folder) do
		local path = folder .. name
		if fs.isDir(ASSETS .. path) then
			filesIn(path .. "/", found)
		elseif GameFiles.forClients(path) then
			found[path] = buffer.fromstring(fs.readFile(ASSETS .. path))
		end
	end
	return found
end
world.replicated.RodustryFiles.InvokeServer = function(_self: any, path: string): any
	if path == GameFiles.LIST then
		local names = {}
		for name in filesIn("", {}) do
			table.insert(names, name)
		end
		return buffer.fromstring(table.concat(names, "\n"))
	elseif path == "previews/" then
		return made()
	elseif string.sub(path, -1) == "/" then
		return filesIn(path, {})
	end
	return if fs.isFile(ASSETS .. path) then buffer.fromstring(fs.readFile(ASSETS .. path)) else nil
end
player.world.date = os.time() * 1000
if phone then
	player.uis.TouchEnabled, player.uis.MouseEnabled, player.uis.KeyboardEnabled = true, false, false
end

-- The widths of the letters that picture.js draws with, for the picture's sake.
if out ~= nil then
	local widths = json.decode(fs.readFile(`{out}/widths.json`))
	world.services.TextService.GetTextSize = function(_self: any, text: string, size: number): any
		local width = 0
		for _, code in utf8.codes(text) do
			width += widths[tostring(code)] or 60
		end
		return roblox.Vector2.new(width * size / 100, size)
	end
end

-- The images made as the game runs hold their pixels, and the game's own that are drawn into them.
local service = pixels.service()
local makeImage = service.CreateEditableImage
local function drawnInto(image: any): any
	local note = image.DrawImageTransformed
	function image.DrawImageTransformed(self: any, at: any, scale: any, turn: number, source: any, how: any)
		note(self, at, scale, turn, source, how)
		local width, height, wide, high = image.Size.X, image.Size.Y, source.Size.X, source.Size.Y
		local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
		local halfX, halfY = math.abs(scale.X * wide) / 2, math.abs(scale.Y * high) / 2
		local reachX = math.abs(cos) * halfX + math.abs(sin) * halfY
		local reachY = math.abs(sin) * halfX + math.abs(cos) * halfY
		local readu8, writeu8 = buffer.readu8, buffer.writeu8
		for y = math.max(0, math.floor(at.Y - reachY)), math.min(height - 1, math.ceil(at.Y + reachY)) do
			for x = math.max(0, math.floor(at.X - reachX)), math.min(width - 1, math.ceil(at.X + reachX)) do
				local dx, dy = x + 0.5 - at.X, y + 0.5 - at.Y
				local column = math.floor((dx * cos + dy * sin) / scale.X + wide / 2)
				local row = math.floor((dy * cos - dx * sin) / scale.Y + high / 2)
				if column >= 0 and row >= 0 and column < wide and row < high then
					local from, to = (row * wide + column) * 4, (y * width + x) * 4
					local over, under = readu8(source.data, from + 3) / 255, readu8(image.data, to + 3) / 255
					local all = over + under * (1 - over)
					if over > 0 then
						for n = 0, 2 do
							local above, below = readu8(source.data, from + n), readu8(image.data, to + n)
							writeu8(image.data, to + n, math.round((above * over + below * under * (1 - over)) / all))
						end
						writeu8(image.data, to + 3, math.round(all * 255))
					end
				end
			end
		end
	end
	return image
end
function service.CreateEditableImage(self: any, options: any): any
	local image = makeImage(self, options)
	return if image ~= nil then drawnInto(image) else nil
end
function service.CreateEditableImageAsync(self: any, content: any): any
	local number = tonumber(string.match(content.Uri, "%d+$"))
	local pixmap = PixmapIO.readPNG(buffer.fromstring(images[assert(number, content.Uri)].png))
	local image = makeImage(self, { Size = roblox.Vector2.new(pixmap.width, pixmap.height) })
	buffer.copy(image.data, 0, pixmap.pixels)
	return image
end
world.services.AssetService = service
-- What an object shows: an image's uri, which for one made as the game runs is the one its content was given. Content that
-- can't be edited stays as its image was.
local contents: { [string]: any } = {}
local makeContent = service.CreateDataModelContentAsync
function service.CreateDataModelContentAsync(self: any, content: any): (any, any)
	local result, fixed = makeContent(self, content)
	for image, of in world.contents do
		if of == content and fixed ~= nil then
			local data = if image.painted == nil then buffer.create(buffer.len(image.data)) else nil
			if data ~= nil then
				buffer.copy(data, 0, image.data)
			end
			contents[fixed.Uri] = { Size = image.Size, painted = image.painted, data = data }
		end
	end
	return result, fixed
end
local folder = clients.scenery(player, function() end)
player.camera.ViewportSize = roblox.Vector2.new(WIDTH, HEIGHT)
world.workspace.CurrentCamera = player.camera
sounds.use(world, {})
-- What the floor is painted with is noted, for picture.js to draw.
world.load("roblox/client/render/FloorBaker").paint = function(
	image: any,
	lists: { any },
	left: number,
	top: number,
	sharp: number,
	assets: any
): boolean
	image.painted = {}
	for _, list in lists do
		for i = 0, list.count - 1 do
			local source = if list:kind(i) == list.SPRITE then list:source(i) else nil
			local a = source and assets:get(source.name)
			if a then
				local u, v, u2, v2 = list:uv(i)
				local x, y, width, height, rotation = list:rect(i)
				table.insert(image.painted, {
					image = a.image,
					from = { (a.left or 0) + math.min(u, u2) * a.width, (a.top or 0) + math.min(v, v2) * a.height },
					size = { math.abs(u2 - u) * a.width, math.abs(v2 - v) * a.height },
					to = { (x - left) * sharp, (top - y) * sharp, width * sharp, height * sharp, -rotation },
				})
			end
		end
	end
	return false
end
world.load("roblox/client/render/Assets").new = function(): any
	return player.assets
end

local rendered = clients.entry(player)
local bytes, ticks = 0, 0
local outgoing: { buffer } = {}
local Plain = world.load("roblox/shared/Plain")
player.hear = function(intent: any)
	table.insert(outgoing, Plain.encode(intent))
end

local function ask(path: string, body: string): string
	local answer = net.request({ url = URL .. path, method = "POST", body = body })
	if not answer.ok then
		error(`the server: {answer.body}`, 0)
	end
	return answer.body
end

local function play(count: number)
	for _ = 1, count do
		local sending = outgoing
		outgoing = {}
		local answer = ask("/", if #sending == 0 then "" else buffer.tostring(Plain.encode(sending)))
		bytes += #answer
		ticks += 1
		local heard = Plain.decode(buffer.fromstring(answer))
		player.about.Value = heard.about
		for _, one in heard.fired do
			player.remotes[one.remote]:fire(table.unpack(one.args))
		end
		rendered.fire(1 / 60)
		if player.kicked ~= nil then
			error(`out of the place: {player.kicked}\n{table.concat(world.warnings, "\n")}`, 0)
		end
	end
end

local function server(code: string): string
	return ask("/eval", code)
end

local function at(x: number, y: number): (number, number)
	local place = Core.camera:project(x * Vars.tilesize, y * Vars.tilesize)
	return place.x, HEIGHT - place.y
end

local uis = player.uis
local function move(x: number, y: number)
	player.mouse = roblox.Vector2.new(x, y)
	uis.InputChanged:fire(players.event("MouseMovement"), false)
	play(1)
end
local function button(name: string, pressed: boolean)
	uis[if pressed then "InputBegan" else "InputEnded"]:fire(players.event(name), false)
	play(3)
end
local function down()
	button("MouseButton1", true)
end
local function up()
	button("MouseButton1", false)
end
local function click(x: number, y: number)
	move(x, y)
	down()
	up()
end
local function drag(x: number, y: number, x2: number, y2: number)
	move(x, y)
	down()
	move(x2, y2)
	play(3)
	up()
end
local function right(x: number, y: number)
	move(x, y)
	button("MouseButton2", true)
	button("MouseButton2", false)
end

local function hold(name: string, count: number)
	uis.InputBegan:fire(players.event("Keyboard", name), false)
	play(count)
	uis.InputEnded:fire(players.event("Keyboard", name), false)
	play(3)
end
local function key(name: string)
	hold(name, 3)
end

local function swipe(x: number, y: number, x2: number, y2: number)
	local finger = players.event("Touch", nil, x, y)
	uis.InputBegan:fire(finger, false)
	play(3)
	if x ~= x2 or y ~= y2 then
		for i = 1, 20 do
			finger.Position = roblox.Vector3.new(x + (x2 - x) * i / 20, y + (y2 - y) * i / 20, 0)
			uis.InputChanged:fire(finger, false)
			play(1)
		end
	end
	uis.InputEnded:fire(finger, false)
	play(10)
end
local function tap(x: number, y: number)
	swipe(x, y, x, y)
end

local function touch(button_: any)
	local place = button_:localToStageCoordinates(Vec2.new(button_:getWidth() / 2, button_:getHeight() / 2))
	local with = if phone then tap else click
	with(place.x, HEIGHT - place.y)
	play(20)
end

-- The last button, in the order they are drawn, that `is` takes: what lies on top.
local function buttonOf(group: any, is: (button: any) -> boolean): any
	local last = nil
	for _, child in group:getChildren() do
		if child.visibleField then
			last = (if is(child) then child else nil)
				or (if child.getChildren ~= nil then buttonOf(child, is) else nil)
				or last
		end
	end
	return last
end
local function press(icon: string)
	local drawable = assert(Icon[icon], icon)
	local found = buttonOf(Core.scene.root, function(child: any): boolean
		return child.getImage ~= nil and child:getImage() ~= nil and child:getImage():getDrawable() == drawable
	end)
	assert(found ~= nil, `no button with the icon {icon}`)
	touch(found)
end
local function say(text: string)
	-- One with that text, or else one that a label in it says so, after an icon it may have.
	local function has(child: any): boolean
		if child.getText ~= nil and string.sub(` {tostring(child:getText())}`, -#text - 1) == ` {text}` then
			return true
		end
		for _, inner in if child.getChildren ~= nil then child:getChildren() else {} do
			if has(inner) then
				return true
			end
		end
		return false
	end
	local found = buttonOf(Core.scene.root, function(child: any): boolean
		return child.getText ~= nil and child.isChecked ~= nil and tostring(child:getText()) == text
	end) or buttonOf(Core.scene.root, function(child: any): boolean
		return child.isChecked ~= nil and has(child)
	end)
	assert(found ~= nil, `no button says {text}`)
	touch(found)
end

local function texts(): string
	local all = {}
	buttonOf(Core.scene.root, function(child: any): boolean
		if child.getText ~= nil and child.isChecked == nil and tostring(child:getText()) ~= "" then
			table.insert(all, tostring(child:getText()))
		end
		return false
	end)
	return table.concat(all, "\n")
end

local function module(path: string): any
	return (require :: any)(`../../src/core/{path}`)
end

local function pick(name: string?)
	Vars.control.input.block = if name ~= nil then Vars.content:block(name) else nil
end

local BUILT = [[
	local names = {}
	for _, tile in Vars.world.tiles do
		if tile.build ~= nil and tile.build.tile == tile then
			table.insert(names, `{tile.build.block.name}@{tile.x},{tile.y}`)
		end
	end
	return table.concat(names, " ")
]]
local function built(where: string?): string
	return if where == "server" then server(BUILT) else luau.load(BUILT, { environment = { Vars = Vars } })()
end

for _ = 1, 1000 do
	if Vars.clientLoaded or player.kicked ~= nil then
		break
	end
	rendered.fire(1 / 60)
end
if not Vars.clientLoaded then
	error(`the game didn't load:\n{table.concat(world.warnings, "\n")}`, 0)
end
play(30)
if process.env.MENU == nil then
	Vars.ui.join:connect("roblox", Vars.port)
	play(60)
end

local function color(of: any): { number }
	return { math.round(of.R * 255), math.round(of.G * 255), math.round(of.B * 255) }
end
local shots = 0
local pictures: { [string]: any } = {}
local function read(object: any, property: string): string?
	-- Lune can refuse to give the property, when what it was given last is a content.
	local ok, uri: any = pcall(function(): string
		return object[property]
	end)
	if not ok or uri == "" then
		uri = object[`{property}Content`].Uri
	end
	local image = if uri ~= nil then contents[uri] else nil
	if image ~= nil and pictures[uri] == nil then
		local picture: any = { width = image.Size.X, height = image.Size.Y, painted = image.painted or {} }
		-- One that is painted has nothing else.
		if image.painted == nil then
			picture.file = `{string.gsub(uri, ":", "")}-{shots}.rgba`
			fs.writeFile(`{out}/{picture.file}`, image.data)
		end
		pictures[uri] = picture
	end
	return if uri ~= "" then uri else nil
end

-- How much of itself an ImageLabel fills with its image, for one that repeats it.
local function tile(label: any): { number }?
	if label.ScaleType.Name ~= "Tile" then
		return nil
	end
	return { label.TileSize.X.Scale, label.TileSize.Y.Scale }
end

local function screen(object: any): any
	local of: any = { class = object.ClassName, children = {} }
	if object:IsA("GuiObject") then
		local position, size = object.Position, object.Size
		of.position = { position.X.Scale, position.X.Offset, position.Y.Scale, position.Y.Offset }
		of.size = { size.X.Scale, size.X.Offset, size.Y.Scale, size.Y.Offset }
		of.rotation, of.z, of.visible = object.Rotation, object.ZIndex, object.Visible
		of.clips = object.ClipsDescendants
		of.back, of.backClear = color(object.BackgroundColor3), object.BackgroundTransparency
	end
	if of.class == "ImageLabel" then
		of.image, of.color, of.clear = read(object, "Image"), color(object.ImageColor3), object.ImageTransparency
		of.from = { object.ImageRectOffset.X, object.ImageRectOffset.Y }
		of.part = { object.ImageRectSize.X, object.ImageRectSize.Y }
		of.tile = tile(object)
	elseif of.class == "TextLabel" then
		of.text, of.color, of.clear = object.Text, color(object.TextColor3), object.TextTransparency
		of.textSize = object.TextSize
	elseif of.class == "UIStroke" then
		of.thickness, of.color, of.clear = object.Thickness, color(object.Color), object.Transparency
	end
	for _, child in object:GetChildren() do
		table.insert(of.children, screen(child))
	end
	return of
end

local function part(object: any): any
	local frame, size = object.CFrame, object.Size
	local wedge = object.ClassName == "WedgePart"
	-- A wedge is as high as it gets at its back, and has its right angle at the bottom there.
	local along = if wedge then -frame.LookVector else frame.RightVector
	local top = frame.UpVector
	local of: any = {
		wedge = wedge,
		flipped = wedge and top.Z * along.X - top.X * along.Z > 0,
		at = { frame.X, frame.Y, frame.Z },
		size = if wedge then { size.Z, size.Y } else { size.X, size.Z },
		along = { along.X, along.Z },
	}
	local decal, surface = object:FindFirstChildOfClass("Decal"), object:FindFirstChildOfClass("SurfaceGui")
	if decal ~= nil then
		of.image, of.color, of.clear = read(decal, "Texture"), color(decal.Color3), decal.Transparency
	elseif surface ~= nil then
		local label = surface:FindFirstChildOfClass("ImageLabel")
		if label == nil then
			-- A character, or its shadow with the character in it, on a canvas that is so high.
			local text = surface:FindFirstChildOfClass("TextLabel")
			text = text:FindFirstChildOfClass("TextLabel") or text
			of.text, of.color, of.clear = text.Text, color(text.TextColor3), text.TextTransparency
			of.high = text.TextSize / surface.CanvasSize.Y
			return of
		end
		of.image, of.color, of.clear = read(label, "Image"), color(label.ImageColor3), label.ImageTransparency
		of.from = { label.ImageRectOffset.X, label.ImageRectOffset.Y }
		of.part = { label.ImageRectSize.X, label.ImageRectSize.Y }
		of.tile = tile(label)
		of.box = { label.Position.X.Scale, label.Position.Y.Scale, label.Size.X.Scale, label.Size.Y.Scale }
	else
		of.color, of.clear = color(object.Color), object.Transparency
	end
	return of
end

-- What is on the screen now, for picture.js to draw. Without a folder there are no pictures.
local function picture(name: string)
	if out == nil then
		return
	end
	shots += 1
	pictures = {}
	for image, content in world.contents do
		contents[content.Uri] = image
	end
	local shown: any = { screen = screen(player.parent:FindFirstChild("Rodustry")), parts = {}, images = pictures }
	local camera = player.camera.CFrame
	-- The menu has no world, and so no camera over it.
	shown.camera = if camera ~= nil then { camera.X, camera.Y, camera.Z } else { 0, 0, 0 }
	for _, object in folder:GetDescendants() do
		-- What isn't used now waits far below.
		if object:IsA("BasePart") and object.CFrame.Y > -5000 then
			table.insert(shown.parts, part(object))
		end
	end
	fs.writeFile(`{out}/{name}.json`, serde.encode("json", shown))
end

luau.load(script, {
	debugName = process.args[2],
	environment = {
		Vars = Vars,
		Core = Core,
		Icon = Icon,
		Vec2 = Vec2,
		player = player,
		print = print,
		play = play,
		server = server,
		at = at,
		move = move,
		click = click,
		down = down,
		up = up,
		drag = drag,
		right = right,
		key = key,
		hold = hold,
		tap = tap,
		swipe = swipe,
		press = press,
		say = say,
		pick = pick,
		built = built,
		texts = texts,
		module = module,
		picture = picture,
	},
})()

print(`{ticks} ticks, {math.round(bytes / ticks * 60 / 1024 * 10) / 10} kB a second from the server`)
for _, text in world.warnings do
	-- What Lune can't make (the minimap's picture, the shapes of the interface, a planet) isn't the client's fault.
	local known = false
	for _, part_ in { "a planet has no mesh" } do
		known = known or string.find(text, part_, 1, true) ~= nil
	end
	if not known then
		print(`warned: {text}`)
	end
end

picture("shown")
