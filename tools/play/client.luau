--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's client for tools/play (run.sh starts it): `lune run tools/play/client <port> <script> [folder]`. It
-- loads the game, joins the server on that port, runs the script, and prints what the log warned of. With a folder, what
-- is on the screen at the end, and at each photo(), goes there for picture.js. Environment: MENU=1 to stay in the main
-- menu, and PHONE for a player who only has fingers, held sideways. Its size is in points, as Roblox measures it:
--
--   PHONE=1            844 by 390
--   PHONE=small        667 by 375, an iPhone SE's
--   PHONE=large        851 by 392 with a notch, the one that Roblox's docs measure (GuiService:GetInsetArea)
--   PHONE=tablet       1180 by 820, an iPad Air's
--   PHONE=640x360      any other
--
-- MODE=show, which the server has too, is a client behind a menu of the place's own (roblox/client/Backdrop). It looks at the view that LOOK
-- names, or "campaign", and a script has it look elsewhere with view("hex").
-- STRAIGHT=1 has the client go into the world by itself, as Server.start's `straight`: the script begins as its game has
-- loaded, before the server has heard of it.
-- WINDOW=1280x720 is a computer's window of that size, 960 by 600 without it.
-- LOCALE=es-es is the language of the player's Roblox, English without it.
--
-- With "-" for the script, it runs one after another, each named by a line of its input, until that has an empty one. To
-- look around, `node tools/play/picture.js draw <folder>` draws what they took with photo meanwhile.
--
-- A script is Luau that plays. It has these at hand, besides Vars, Core, Groups and Vec2:
--
--   play(n)                   n ticks of the server, each with a frame of every client
--   pass(n)                   the same without drawing any but the last, which is faster, to wait for something. What only
--                             a drawn frame moves on, like a landing, waits
--   server(code)              what the server's /eval answers
--   at(x, y)                  where a tile is in the window, as two numbers
--   move(x, y), click(x, y)   the mouse
--   down(), up()              its left button, where it is
--   drag(x, y, x2, y2)        with the button held
--   right(x, y)               a click with the right button
--   scroll(n)                 the wheel, n turns away from the player, or toward them if n is below 0
--   key(name)                 a key pressed and let go: Enum.KeyCode's name of it
--   hold(name, n)             a key held for n ticks, or while a function runs
--   pad(name, long, x, y)        a gamepad's button by its name in Enum.KeyCode, or a stick with x and y, for so many frames
--   keyDown(name), keyUp(name)   its two halves, for what the mouse does meanwhile
--   tap(x, y)                 a finger
--   swipe(x, y, x2, y2)
--   finger(n, x, y)           finger n (from 1) goes down at a place, or moves there; without a place it lets go
--   pinch(x, y, from, to)     two fingers about a place, so far apart and then so far
--   press(icon)               a click, or a phone's tap, on the last button with that icon (Icon's name) or
--                             picture (a sprite's name, as "block-conveyor-ui")
--   say(text)                 a click, or a tap, on the button with that text, or on the text itself (a map's card),
--                             scrolled to if a list has it further down. In the open dialog first
--   has(text)                 whether a text is in the dialog that is open, or on the screen without one
--   fill(label, text, under)  a text typed over what is in the field beside that label, the one after the heading
--                             `under` if there are more
--   answer(text)              answers the prompt that a phone asks for a text with, and presses its OK
--   buttons()                 the names of the buttons there are now, as press() and say() take them, for a script's writer
--   check(name)               prints what a finger can't well touch now: buttons that are small, off the screen, under
--                             Roblox's own buttons or a notch, or covered. The name is the heading
--   longest(n)                the milliseconds that the longest frames took since it was last asked, at most 5. With a
--                             number, also where the ones that took longer than that ended
--   pick(block)               the block to build, by name; none without one
--   built(), "server" or not  the buildings there are, by the client or by the server
--   look(x, y, zoom)          the camera over a tile, 1 being the usual zoom; without a tile, back to the player
--   view(name)                with MODE=show, has the client look at another of the views
--   seen(how)                 and has the place say how much of it is seen: "all", "dimmed" or "none"
--   hud(on)                   the interface over the world, or not
--   texts()                   every text on the screen, a line each
--   warnings()                what the client has warned of so far, each frame that failed too
--   module(path)              a module of the game, by its path under src/core: "content/Blocks"
--   stretches(run, least)     what of run took more than so many seconds in which no frame could go by: { seconds, from,
--                             to }, each the place in the code where one could (Breaks.rest) or a frame's edge
--   measure(name, n, each)    plays n ticks and prints what their frames took, best under tools/frame/client (FRAME=1). each, if there
--                             is one, is called before each frame, as for a mouse that moves, and with FPS=real before every ten.
--                             TRIAL=path plays another script right before, with tools/frame/pair.sh in the new one of the two clients alone:
--                             one that turns something off says how much that costs.
--                             With FPS=15 the client has that many frames a second meanwhile, in place of 60. FPS=real is
--                             below
--   spikes(name, run)         plays run and says what its longest frames did: tools/frame/spikes.luau, with FRAME=1 SPIKES=1
--   minute(name, seconds)     plays so many seconds and says how they went, one after another: tools/frame/minute.luau, with FPS=real
--   pace(ms)                  from here on the game's frame has so many milliseconds of each of Roblox's (Pace), and without a
--                             number runs whole, as it does until then
--   include(path)             another script, as if it stood here
--   load(path)                a module as the client has it: load("bench/Profiler")
--   parts(class)              how many objects of a class there are in the world, "Part" or "Texture", used or not
--   standing()                how many parts of the world Roblox's camera sees now, and how many labels are on those. Without FRAME=1
--   photo(name)               a picture of now, next to the one of the end: end.png's is end-name.png
--   write(text)               types into the field that has the keyboard
--   chat(text)                opens the game's chat, types, and sends
--   reads()                   the texts that are on the screen, a line each, from the top
--   join()                    into the server's world, from the menu
--
-- FPS=real has each frame of Roblox's in measure() last as long as it would on a player's computer: the client's own time, and
-- ROBLOX=8 ms for Roblox itself, up to the screen's next picture, of which there are 60 a second. MOVED=2.3 has each part moved in it cost
-- Roblox so many µs more, and VSYNC=0 has it wait for no picture, as Studio does: at most 60 a second, but 45 as well. SPEED=2 says that the computer is so
-- many times as fast as this one. PACE=6 is what the game's frame may take of each, on that computer; without it, it runs whole. It
-- prints how many frames there were, how much they differ, and how evenly what moves went (tools/frame/evenness.luau). SLOW=3 in place of
-- SPEED is a phone three times as slow as the laptop of docs/lanes/phones.md (tools/frame/device.luau).
--
-- EASE=2 has the interface at that step of roblox/client/Ease, as on a client with much to do. Without PACE nothing tells it so by itself.
--
-- The first player is Ana. Others come with `local bo = friend("Bo")`, which waits for their client to load. Each is a
-- client of its own, in a process of its own, that plays on by itself, a frame for each tick:
--
--   bo("click(at(31, 40))")   runs a script in it, and returns what that returns, as text. What it takes with photo() has
--                             the name in it too: end-Bo-name.png
--   bo.begin(code)            the same beside what follows, and bo.finish() waits for it
--   bo.quit()                 closes it: they leave the place. friend("Bo") again is them, come back
--   friend("Bo", { phone = "small", menu = true })
--   kept                      a table for what the next script, with "-", is to have
local fs = require("@lune/fs")
local luau = require("@lune/luau") :: any
local net = require("@lune/net") :: any
local process = require("@lune/process") :: any
local roblox = require("@lune/roblox") :: any
local serde = require("@lune/serde") :: any
local stdio = require("@lune/stdio") :: any
local task = require("@lune/task")

local Base64Coder = require("../../src/core/arc/util/serialization/Base64Coder") :: any
local clients = require("../../tests/roblox/clients")
local Core = require("../../src/core/arc/Core") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Icon = require("../../src/core/gen/Icon") :: any
local Images = require("./images")
local json = require("../json") :: any
local lib = require("../upload/lib") :: any
local budgets = require("../frame/budget")
local clock = require("../frame/clock")
local device = require("../frame/device")
local evenness = require("../frame/evenness")
local jump = require("../frame/jump")
local meter = require("../frame/meter")
local minute = require("../frame/minute")
local Pictures = require("../../roblox/client/Pictures") :: any
local pixels = require("../../tests/roblox/pixels") :: any
local spikes = require("../frame/spikes")
local PixmapIO = require("../../src/core/arc/graphics/PixmapIO") :: any
local players = require("../../tests/roblox/players")
local SoundData = require("../../src/core/gen/SoundData") :: any
local soundLengths = require("../sounds/made/lengths")
local sounds = require("../../tests/roblox/sounds") :: any
local Collapser = require("../../src/core/arc/scene/ui/layout/Collapser") :: any
local Obj = require("../../src/core/java/Obj") :: any
local ScrollPane = require("../../src/core/arc/scene/ui/ScrollPane") :: any
local TextField = require("../../src/core/arc/scene/ui/TextField") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Touchable = require("../../src/core/arc/scene/event/Touchable") :: any
local Vars = require("../../src/core/Vars") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any
local guis = require("../../tests/roblox/guis")

-- The screen, and what a phone's edges take of it: left, top, right, bottom.
local WIDTH, HEIGHT = 960, 600
local EDGES = { 0, 0, 0, 0 }
local ASSETS = "upstream/mindustry/core/assets/"

local PICTURE: string? = process.args[4]
local capture: (name: string) -> ()

local URL = `http://127.0.0.1:{process.args[1]}`
local script = process.args[2]
-- Who plays: a friend's client has a name, and gets its scripts from the server.
local me: string = process.env.PLAYER or "Ana"
local lead = process.env.PLAYER == nil
-- Where what is on the screen goes. A friend's is a folder in the first one's.
local out: string? = process.args[3]
local phone = process.env.PHONE ~= nil
if phone then
	local screens: { [string]: { any } } = {
		["1"] = { 844, 390, EDGES },
		small = { 667, 375, EDGES },
		large = { 851, 392, { 59, 0, 59, 21 } },
		tablet = { 1180, 820, { 0, 0, 0, 20 } },
	}
	local width, height = string.match(process.env.PHONE, "^(%d+)x(%d+)$")
	local size = if width ~= nil then { tonumber(width), tonumber(height), EDGES } else screens[process.env.PHONE]
	WIDTH, HEIGHT, EDGES = table.unpack(assert(size, "PHONE: 1, small, large, tablet, or 640x360") :: any)
end
if process.env.WINDOW ~= nil then
	local width, height = string.match(process.env.WINDOW, "^(%d+)x(%d+)$")
	WIDTH, HEIGHT = assert(tonumber(width), "WINDOW: 1280x720") :: number, tonumber(height) :: number
end
-- Roblox's top bar, and how far its own buttons go from the left (the docs' example).
local BAR, BAR_BUTTONS = 58, 164

local function ask(path: string, body: string, as: string?): string
	local url, headers = URL .. path, { player = as or me }
	local ok, answer
	-- The server says that it is ready a moment before it listens.
	for _ = 1, if path == "/hello" then 50 else 1 do
		ok, answer = pcall(net.request, { url = url, method = "POST", body = body, headers = headers })
		if ok then
			break
		end
		task.wait(0.1)
	end
	if not ok then
		error(answer, 0)
	end
	if not answer.ok then
		error(`the server: {answer.body}`, 0)
	end
	return answer.body
end

local player = players.setup()
local world = player.world
-- The client's own clock is the player's computer's too: it has work wait for another frame by it.
world.os = setmetatable({ clock = device.clock }, { __index = os }) :: any
world.services.Players.LocalPlayer.DisplayName = me
world.services.Players.LocalPlayer.UserId = tonumber(ask("/hello", ""))

-- What tools/upload would put on Roblox, whose ids are here the pictures' numbers.
local host = {
	read = fs.readFile,
	exists = fs.isFile,
	hash = function(bytes: string): string
		return serde.hash("sha256", bytes)
	end,
}
local images = Images.get(host, Pictures)
local ids: { [string]: string } = {}
for i, image in images do
	ids[host.hash(image.png)] = tostring(i)
	if out ~= nil and lead then
		fs.writeFile(`{out}/{i}.png`, image.png)
	end
end
world.replicated.RodustryImages = { value = string.match((lib.module(host, images, ids)), "%[%[\n(.*)%]%]") }
-- SOUNDS=1 gives the place all of the game's effects, at their lengths. Without a pack a client starts none, and what that costs isn't seen.
if process.env.SOUNDS ~= nil then
	local pack = {}
	for i, sound in SoundData.sounds do
		local seconds = (soundLengths :: { [string]: number })[sound.name]
		if seconds ~= nil then
			table.insert(pack, `{string.match(sound.path, "^(.*)%.%w+$")} {1000 + i} 0 {seconds}`)
		end
	end
	world.replicated.RodustrySounds = { value = table.concat(pack, "\n") }
end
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
-- Roblox lets this player invite others.
player.invites = true
if process.env.LOCALE ~= nil then
	player.world.services.LocalizationService.RobloxLocaleId = process.env.LOCALE
end
-- DATE=<seconds> has chance fall the same way in another run too: the game seeds it by the time.
player.world.date = (tonumber(process.env.DATE) or os.time()) * 1000
if phone then
	player.uis.TouchEnabled, player.uis.MouseEnabled, player.uis.KeyboardEnabled = true, false, false
end

-- The widths of the letters that picture.js draws with, for the picture's sake.
if out ~= nil then
	local widths = json.decode(fs.readFile(if lead then `{out}/widths.json` else `{out}/../widths.json`))
	world.services.TextService.GetTextSize = function(
		_self: any,
		text: string,
		size: number,
		_font: any,
		frame: any?
	): any
		local most = if frame ~= nil and frame.X > 0 then frame.X else math.huge
		local widest, lines = 0, 0
		for _, line in string.split(text, "\n") do
			local width = 0
			for _, code in utf8.codes(line) do
				width += (widths[tostring(code)] or 60) * size / 100
			end
			widest, lines = math.max(widest, math.min(width, most)), lines + math.max(1, math.ceil(width / most))
		end
		return roblox.Vector2.new(widest, lines * size)
	end
end

-- Draws an image into another, its middle at a pixel, turned clockwise, over what is there (BlendSourceOver).
local function stamp(into: any, at: any, scale: any, turn: number, source: any)
	local cos, sin = math.cos(math.rad(turn)), math.sin(math.rad(turn))
	local wide, tall = source.Size.X, source.Size.Y
	local width, height = into.Size.X, into.Size.Y
	local reach = math.sqrt((wide * scale.X) ^ 2 + (tall * scale.Y) ^ 2) / 2
	for y = math.max(0, math.floor(at.Y - reach)), math.min(height - 1, math.ceil(at.Y + reach)) do
		for x = math.max(0, math.floor(at.X - reach)), math.min(width - 1, math.ceil(at.X + reach)) do
			local dx, dy = x + 0.5 - at.X, y + 0.5 - at.Y
			local u = math.floor((dx * cos + dy * sin) / scale.X + wide / 2)
			local v = math.floor((dy * cos - dx * sin) / scale.Y + tall / 2)
			if u < 0 or v < 0 or u >= wide or v >= tall then
				continue
			end
			local from, to = (v * wide + u) * 4, (y * width + x) * 4
			local alpha = buffer.readu8(source.data, from + 3) / 255
			local under = buffer.readu8(into.data, to + 3) / 255 * (1 - alpha)
			if alpha > 0 then
				for n = 0, 2 do
					local mixed = buffer.readu8(source.data, from + n) * alpha
						+ buffer.readu8(into.data, to + n) * under
					buffer.writeu8(into.data, to + n, math.round(mixed / (alpha + under)))
				end
				buffer.writeu8(into.data, to + 3, math.round((alpha + under) * 255))
			end
		end
	end
end

-- The images made as the game runs hold their pixels, and those of what is drawn into them.
local service = pixels.service()
world.services.AssetService = service
-- Without pictures nobody looks at the pixels of an image that is gone, and tools/memory would count them.
service.frees = out == nil
local makeImage = service.CreateEditableImage
function service.CreateEditableImage(self: any, options: any): any
	local image = clock.outside(makeImage, self, options)
	if image ~= nil then
		image.DrawImageTransformed = function(_image: any, at: any, scale: any, turn: number, source: any, _how: any)
			if not spikes.on then
				stamp(image, at, scale, turn, source)
			end
		end
		meter.watch(image, options.Size)
	end
	return image
end
-- When the frame began that is timed (timed).
local began = 0
-- One of upload's, a page or a picture, read. Decoding it is Roblox's own work, but takes as long as ten frames here: so it is done
-- once (Sources reads a page again whenever another was read in between), and the frame's clock stands meanwhile, and the player's too.
-- No frame goes by in it (Breaks.rest, below).
-- Each takes 4 MB and there are some thirty, while the game keeps the last one alone. So where memory is measured (CENSUS), none is kept.
local decoded: { [number]: any } = {}
local decoding = false
function service.CreateEditableImageAsync(self: any, content: any): any
	local number = tonumber(string.match(content.Uri, "%d+$")) :: number
	local pixmap = decoded[number]
	if pixmap == nil then
		decoding = true
		pixmap = clock.outside(function(): any
			return PixmapIO.readPNG(buffer.fromstring(images[number].png))
		end)
		decoding = false
		if process.env.CENSUS == nil then
			decoded[number] = pixmap
		end
	end
	local size = roblox.Vector2.new(pixmap.width, pixmap.height)
	local image = self:CreateEditableImage({ Size = size })
	image:WritePixelsBuffer(roblox.Vector2.zero, size, pixmap.pixels)
	return image
end
-- What an object shows: an image's uri, which for one made as the game runs is the one its content was given. Content that
-- can't be edited stays as its image was.
local contents: { [string]: any } = {}
local makeContent = service.CreateDataModelContentAsync
function service.CreateDataModelContentAsync(self: any, content: any): (any, any)
	local result, fixed = makeContent(self, content)
	if PICTURE == nil then
		-- Nobody will see it, and all that were ever made would be in what a client is measured to hold.
		return result, fixed
	end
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
player.camera.ViewportSize = roblox.Vector2.new(WIDTH - EDGES[1] - EDGES[3], HEIGHT - EDGES[2] - EDGES[4])
-- An American keyboard's, on which the key under Escape has this sign.
player.uis.GetStringForKeyCode = function(_self: any, key: any): string
	return if key.Name == "Backquote" then "`" else key.Name
end
player.edges, player.bars, player.free = EDGES, { 0, BAR, 0, 0 }, { BAR_BUTTONS, 0 }
world.workspace.CurrentCamera = player.camera
sounds.use(world, {})
-- What the floor is painted with is noted, for picture.js to draw.
local FloorBaker = world.load("roblox/client/render/FloorBaker")
local paint = FloorBaker.paint
-- What a jump waits for is painting's, too.
jump.watch(service)
if world.services.ContentProvider ~= nil then
	jump.preload(world.services.ContentProvider)
end
FloorBaker.paint = if jump.on
	then paint
	else function(
		image: any,
		lists: { any },
		left: number,
		top: number,
		sharp: number,
		assets: any,
		_sources: any,
		_pause: any,
		order: { number }?
	): boolean
		image.painted = {}
		for _, list in lists do
			for n = 1, if order ~= nil then #order else list.count do
				local i = if order ~= nil then order[n] else n - 1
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
if spikes.on then
	-- Then what that costs our script counts.
	FloorBaker.paint = paint
end
world.load("roblox/client/render/Assets").new = function(): any
	return player.assets
end

-- The boxes and buttons of a prompt (HostInput's), which aren't Instances here.
local typed: { any } = {}
for _, class in { "TextBox", "TextButton" } do
	local make = world.makers[class]
	world.makers[class] = function(): any
		local object = make()
		table.insert(typed, object)
		return object
	end
end

-- When each sheet's image is made is what minute() shows.
local Cells = world.load("roblox/client/render/Cells")
local makeCells = Cells.make
function Cells.make(width: number, height: number, ...: any)
	minute.sheet(width, height)
	makeCells(width, height, ...)
end

-- While stretches() listens: when a frame could last go by, and where in the code that was.
local least: number? = nil
local since, came = 0, ""
local waits: { { seconds: number, from: string, to: string } } = {}

local function could(place: string)
	local now = os.clock()
	if now - since > (least :: number) then
		table.insert(waits, { seconds = now - since, from = came, to = place })
	end
end

-- Every place that lets a frame go by, the core's Threads.rest or the client's own.
local Breaks = world.load("roblox/client/Breaks")
local rest = Breaks.rest
function Breaks.rest()
	if decoding then
		return
	end
	-- Where a thread can't wait, no frame goes by.
	if least == nil or not coroutine.isyieldable() then
		rest()
		return
	end
	local file, line = debug.info(2, "sl")
	if string.find(file, "arc/util/Threads", 1, true) ~= nil then
		file, line = debug.info(3, "sl")
	end
	local place = `{string.match(file, '[^/]*/[^/"]*"?%]?$') or file}:{line}`
	could(place)
	rest()
	since, came = os.clock(), place
end

-- Where a frame can wait for the next one with nothing half done (Pace), for spikes().
local slice = Breaks.slice
if slice ~= nil and spikes.on then
	function Breaks.slice(name: string?)
		clock.outside(function()
			local level = 4
			local file, line = debug.info(level, "sl")
			while string.find(file, "util/Threads", 1, true) ~= nil or string.find(file, "Profiler", 1, true) ~= nil do
				level += 1
				file, line = debug.info(level, "sl")
			end
			spikes.cut(`{string.match(file, "([%w_]+)%.luau") or file}:{line}`)
		end)
		slice(name)
	end
end
spikes.watch(world.load("roblox/client/render/SpriteFrame"), {
	showKept = "a chunk of blocks that is shown",
	hide = "a chunk of blocks that is hidden",
	glide = "what glides",
	show = "all of a picture",
})
spikes.watch(world.load("roblox/client/render/BoardParts"), { see = "belts", finish = "belts that leave" })
if spikes.on then
	-- The world's sprites are those that have the belts' boards, the interface's have none.
	local frame = world.load("roblox/client/render/SpriteFrame")
	local show = frame.show
	frame.show = function(self: any, ...: any)
		show(self, ...)
		if self.options.boards ~= nil then
			spikes.height(self.outerLevels.top)
		end
	end
end
-- What runs beside the game's frames has a few ms of each of Roblox's, and here all of it at once: that is no long piece of a frame.
local aside = false
if spikes.on and Breaks.beside ~= nil then
	local beside = Breaks.beside
	function Breaks.beside(...)
		local before = aside
		aside = true
		clock.outside(beside, ...)
		aside = before
	end
end

-- As Server.start's `straight`: the client goes into the world by itself.
local backdrop = process.env.MODE == "show"
local straight = (backdrop or process.env.STRAIGHT ~= nil) and process.env.MENU == nil
player.said = { straight = straight, leaves = false }
if backdrop then
	player.said.views = ask("/eval", "return place.said.views")
	world.script("roblox/client"):SetAttribute("RodustryBackdrop", "14171c")
	world.services.Players.LocalPlayer:SetAttribute("RodustryLook", process.env.LOOK or "campaign")
end
-- What shows the world, and where the camera looks: what the player sees (evenness).
local stage: any, eye: { number }? = nil, nil
local Stage, CameraRig = world.load("roblox/client/Stage"), world.load("roblox/client/render/CameraRig")
local makeStage, lookAt = Stage.new, CameraRig.look
function Stage.new(...: any): any
	stage = makeStage(...)
	return stage
end
function CameraRig.look(self: any, x: number, y: number, height: number)
	lookAt(self, x, y, height)
	eye = { x, y }
end

local rendered = clients.entry(player)
-- How long the game's frame may go on in one of Roblox's, in ms, or nil for all of it. Another checkout may have no Pace.
local function pace(ms: number?)
	local has, Pace = pcall(world.load, "roblox/client/Pace")
	if has then
		Pace.BUDGET = if ms == nil then math.huge else ms / 1000
	end
end
-- EASE=2 has the interface take its time as if there were that much to do (roblox/client/Ease). Another checkout may have none.
if process.env.EASE ~= nil then
	local has, Ease = pcall(world.load, "roblox/client/Ease")
	if has then
		Ease.LEAST = assert(tonumber(process.env.EASE))
	end
end
local bytes, ticks = 0, 0
local outgoing: { buffer } = {}
local Plain = world.load("roblox/shared/Plain")
player.hear = function(intent: any)
	table.insert(outgoing, Plain.encode(intent))
end

-- What this client is to run, and what the scripts of the first one's friends answered, by their numbers.
local runs: { any } = {}
local answered: { any } = {}
local answers: { [number]: any } = {}

-- A frame that waits (Breaks) is several of Roblox's.
-- With FPS=real, what each took on the player's computer, in seconds.
local VSYNC = process.env.VSYNC ~= "0"
-- How many were moved in the frames that showed a new picture and in the others, and how many of each there were.
local redrawn, glided = { 0, 0 }, { 0, 0 }
local function partsMoved(): number
	return if meter.told ~= nil then meter.told["parts moved"] or 0 else 0
end
local lengths: { number }? = nil
-- The script of the last frame, in seconds.
local lastFrame = 0
type Time = { took: number, ended: string }
local times: { Time } = {}
local function timed()
	spikes.stop()
	lastFrame = clock.now() - began
	local took = math.round(lastFrame * 1000)
	local ended = if took > 40 then string.split(debug.traceback("", 3), "\n") else {}
	if lengths ~= nil then
		table.insert(lengths, (clock.now() - began) / device.speed)
	end
	meter.frame(clock.now() - began)
	-- One for each frame, until somebody asks: a long play has a hundred thousand.
	if process.env.CENSUS == nil then
		table.insert(times, { took = took, ended = table.concat(ended, "\n", 1, math.min(8, #ended)) })
	end
	meter.begin()
	began = clock.now()
	spikes.start(ticks)
end
-- What runs beside the game's frames (Breaks.beside, a thread of its own) goes on in the next of Roblox's. Without FPS=real it is all
-- done in the frame that asks for it, so that pictures don't go by the machine's speed.
local besides: { thread } = {}
local function goOn(thread: thread)
	local ok, fault = coroutine.resume(thread)
	if not ok then
		error(debug.traceback(thread, tostring(fault)), 0)
	elseif coroutine.status(thread) == "dead" then
		table.remove(besides, table.find(besides, thread) :: number)
	end
end
if process.env.FPS == "real" then
	local spawnNow = player.world.task.spawn
	function player.world.task.spawn(run: any, ...: any): any
		if lengths == nil or debug.info(2, "n") ~= "beside" then
			return spawnNow(run, ...)
		end
		local thread = coroutine.create(run)
		table.insert(besides, thread)
		goOn(thread)
		return thread
	end
end
if jump.on then
	-- Each has a thread of its own, which can wait.
	function player.world.task.spawn(run: any, ...: any): any
		local thread = if type(run) == "thread" then run else coroutine.create(run)
		local ok, fault = coroutine.resume(thread, ...)
		if not ok then
			error(debug.traceback(thread, tostring(fault)), 0)
		end
		return thread
	end
end
-- How many of the server's ticks go by from one frame to the next: 1, but in measure().
local apart, behind = 1, 0
function player.world.task.wait()
	if aside or jump.wait() then
		return
	end
	local thread = coroutine.running()
	if table.find(besides, thread) ~= nil then
		coroutine.yield()
		-- How long Roblox's last frame took, as its own says.
		return apart / 60
	end
	timed()
end
local function step(seconds: number)
	local first = if lengths ~= nil then #lengths else 0
	local moved = partsMoved()
	meter.begin()
	began = clock.now()
	spikes.start(ticks)
	for _, thread in table.clone(besides) do
		goOn(thread)
	end
	jump.start()
	rendered.fire(seconds)
	timed()
	jump.stop(lastFrame)
	if lengths ~= nil then
		local took = 0
		for i = first + 1, #lengths do
			took += lengths[i] + device.ROBLOX
		end
		moved = math.max(partsMoved() - moved, 0)
		local kind = if stage.shown ~= nil
				and stage.pace ~= nil
				and stage.shown == stage.pace.time
			then redrawn
			else glided
		kind[1] += moved
		kind[2] += 1
		took += moved * device.MOVED
		local ours = 0
		for i = first + 1, #lengths do
			ours += lengths[i]
		end
		apart = math.max(1, if VSYNC then math.ceil(took * 60 - 0.05) else took * 60)
		budgets.frame(ours, apart / 60)
		minute.frame(ours, apart / 60, moved)
		device.look()
		local view = stage.view
		local pace_, glides = stage.pace, stage.glides
		if pace_ ~= nil and pace_.began ~= nil then
			device.frame(pace_.time, took, pace_.began, pace_.thread == nil)
		end
		evenness.frame(
			seconds,
			view.sprites,
			Vars.player.unit,
			eye,
			if pace_ ~= nil and glides ~= nil then pace_.time - glides.shown else nil
		)
	end
end

local function longest(over: number?): string
	table.sort(times, function(a: Time, b: Time): boolean
		return a.took > b.took
	end)
	local most = {}
	for i = 1, math.min(5, #times) do
		most[i] = tostring(times[i].took)
	end
	for _, one in times do
		if over ~= nil and one.took > over then
			table.insert(most, `\n{one.took}: {one.ended}`)
		end
	end
	table.clear(times)
	return table.concat(most, " ")
end

local function play(count: number)
	for _ = 1, count do
		local sending = outgoing
		outgoing = {}
		local answer = ask("/", buffer.tostring(Plain.encode({ sent = sending, done = answered })))
		answered = {}
		bytes += #answer
		ticks += 1
		local heard = Plain.decode(buffer.fromstring(answer))
		player.about.Value = heard.about
		player.about:SetAttribute("Interval", heard.interval)
		for _, one in heard.run do
			table.insert(runs, one)
		end
		for _, one in heard.done do
			answers[one.number] = one
		end
		for _, one in heard.fired do
			player.remotes[one.remote]:fire(table.unpack(one.args))
		end
		behind += 1
		if behind < apart then
			continue
		end
		since, came = os.clock(), "a frame"
		-- A part of a tick is the next frame's.
		behind -= apart
		step(apart / 60)
		if least ~= nil then
			could("its end")
		end
		if player.kicked ~= nil then
			error(`out of the place: {player.kicked}\n{table.concat(world.warnings, "\n")}`, 0)
		end
	end
end

local function stretches(run: () -> (), least_: number?): { any }
	least, waits = least_ or 0.1, {}
	run()
	least = nil
	return waits
end

-- What draws, which a wait goes without.
local drawing = { { world.load("roblox/client/Stage"), "game" }, { world.load("roblox/client/Screen"), "frame" } }
local function pass(count: number)
	local before = {}
	for i, one in drawing do
		before[i] = one[1][one[2]]
		one[1][one[2]] = function() end
	end
	local ok, fault = pcall(play, count)
	for i, one in drawing do
		one[1][one[2]] = before[i]
	end
	if not ok then
		error(fault, 0)
	end
	play(1)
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

local function scroll(turns: number)
	for _ = 1, math.abs(turns) do
		uis.InputChanged:fire(players.event("MouseWheel", nil, 0, 0, math.sign(turns)), false)
		play(1)
	end
end

-- A gamepad's button, or its stick at x, y, for so many frames.
local function pad(name: string, long: number?, x: number?, y: number?)
	if x ~= nil then
		uis.InputChanged:fire(players.event("Gamepad1", name, x, y), false)
	else
		uis.InputBegan:fire(players.event("Gamepad1", name), false)
	end
	play(long or 3)
	if x ~= nil then
		uis.InputChanged:fire(players.event("Gamepad1", name, 0, 0), false)
	else
		uis.InputEnded:fire(players.event("Gamepad1", name), false)
	end
	play(3)
end

local function keyDown(name: string)
	uis.InputBegan:fire(players.event("Keyboard", name), false)
	play(3)
end
local function keyUp(name: string)
	uis.InputEnded:fire(players.event("Keyboard", name), false)
	play(3)
end
local function hold(name: string, long: number | () -> ())
	if type(long) == "number" then
		uis.InputBegan:fire(players.event("Keyboard", name), false)
		play(long)
	else
		keyDown(name)
		long()
	end
	keyUp(name)
end
local function key(name: string)
	hold(name, 3)
end

-- The fingers that are down. Roblox tells their places from the corner of what nothing covers.
local fingers: { [number]: any } = {}
local function finger(n: number, x: number?, y: number?)
	local touching = fingers[n]
	if x == nil or y == nil then
		fingers[n] = nil
		uis.InputEnded:fire(touching, false)
		return
	end
	local left, top = x - EDGES[1], y - EDGES[2] - BAR
	if touching == nil then
		-- Roblox's own buttons take what lies on them.
		if top < 0 and left < BAR_BUTTONS then
			print(`Roblox's own button is at {math.round(x)}, {math.round(y)}`)
		end
		fingers[n] = players.event("Touch", nil, left, top)
		uis.InputBegan:fire(fingers[n], false)
	else
		touching.Position = roblox.Vector3.new(left, top, 0)
		uis.InputChanged:fire(touching, false)
	end
end

local function swipe(x: number, y: number, x2: number, y2: number)
	finger(1, x, y)
	play(3)
	if x ~= x2 or y ~= y2 then
		for i = 1, 20 do
			finger(1, x + (x2 - x) * i / 20, y + (y2 - y) * i / 20)
			play(1)
		end
	end
	finger(1)
	play(10)
end
local function pinch(x: number, y: number, from: number, to: number)
	for i = 0, 20 do
		local half = (from + (to - from) * i / 20) / 2
		finger(1, x - half, y)
		finger(2, x + half, y)
		play(1)
	end
	finger(1)
	finger(2)
	play(10)
end
local function tap(x: number, y: number)
	swipe(x, y, x, y)
end

local function touch(button_: any)
	-- What has not been drawn yet has no place: a table is laid out as it is drawn.
	local function settle(element: any)
		if element ~= nil then
			settle(element.parent)
			element:validate()
		end
	end
	settle(button_)
	local pane = button_.parent
	while pane ~= nil do
		if Obj.instanceOf(pane, ScrollPane) then
			local at_ = button_:localToAscendantCoordinates(pane:getWidget(), Vec2.new(0, 0))
			pane:scrollTo(at_.x, at_.y, button_:getWidth(), button_:getHeight())
			play(2)
			-- It glides there.
			while math.abs(pane:getVisualScrollY() - pane:getScrollY()) > 0.5 do
				play(1)
			end
		end
		pane = pane.parent
	end
	local place = button_:localToStageCoordinates(Vec2.new(button_:getWidth() / 2, button_:getHeight() / 2))
	local with = if phone then tap else click
	with(place.x, HEIGHT - place.y)
	play(20)
end

-- The elements in a group that are on the screen: none in a list that is folded up.
local function inside(group: any): any
	local all: { any } = {}
	if not (Obj.instanceOf(group, Collapser) and group:isCollapsed()) then
		for _, child in group:getChildren() do
			if child.visibleField ~= false then
				table.insert(all, child)
			end
		end
	end
	return all
end

-- The last button, in the order they are drawn, that `is` takes: what lies on top.
local function buttonOf(group: any, is: (button: any) -> boolean): any
	local last = nil
	for _, child in inside(group) do
		last = (if is(child) then child else nil)
			or (if child.getChildren ~= nil then buttonOf(child, is) else nil)
			or last
	end
	return last
end
-- What a button is called: its text or its icon.
local function nameOf(button_: any): string
	if button_.getChildren == nil then
		return tostring(button_.name)
	end
	if button_.getText ~= nil then
		return `"{button_:getText()}"`
	end
	local labels = {}
	local function walk(group: any)
		for _, child in group:getChildren() do
			local drawable = if child.getDrawable ~= nil then child:getDrawable() else nil
			if child.getText ~= nil then
				table.insert(labels, `"{child:getText()}"`)
			elseif drawable ~= nil then
				for name, icon in Icon do
					if icon == drawable then
						table.insert(labels, name)
					end
				end
				if #labels == 0 then
					local region = if drawable.getRegion ~= nil then drawable:getRegion() else nil
					table.insert(labels, if region ~= nil then tostring(region.name) else "a picture")
				end
			elseif child.getChildren ~= nil then
				walk(child)
			end
		end
	end
	walk(button_)
	return if #labels > 0 then table.concat(labels, " ") else tostring(button_.name)
end

local function press(icon: string)
	local drawable = Icon[icon]
	local found = buttonOf(Core.scene.root, function(child: any): boolean
		local image = if child.getImage ~= nil then child:getImage() else nil
		local shown = if image ~= nil then image:getDrawable() else nil
		if shown == nil or drawable ~= nil then
			return shown ~= nil and shown == drawable
		end
		return shown.getRegion ~= nil and shown:getRegion() ~= nil and shown:getRegion().name == icon
	end)
	assert(found ~= nil, `no button with the icon {icon}`)
	touch(found)
end
local function say(text: string)
	local function shown(child: any): string?
		return if child.getText ~= nil then tostring(child:getText()) else nil
	end
	local found
	-- What is in the dialog that is open first, and buttons before the rest.
	for _, group in { Core.scene:getDialog() or Core.scene.root, Core.scene.root } do
		found = found
			or buttonOf(group, function(child: any): boolean
				return child.isChecked ~= nil
					and (shown(child) == text or string.find(nameOf(child), `"{text}"`, 1, true) ~= nil)
			end)
			or buttonOf(group, function(child: any): boolean
				return shown(child) == text
			end)
			or buttonOf(group, function(child: any): boolean
				-- An icon's character comes before it.
				local all = shown(child)
				return all ~= nil and string.match(all, "^[\128-\255]+ ?(.*)$") == text
			end)
	end
	assert(found ~= nil, `nothing says {text}`)
	touch(found)
end

-- The first element after the one that says `text`, in the order they are drawn, that `is` takes. With `under`, the one
-- after that heading.
local function after(text: string, is: (element: any) -> boolean, under: string?): any
	local passed, found, heading = false, nil, under
	local function look(group: any)
		for _, child in inside(group) do
			if found ~= nil then
				return
			end
			local says = if child.getText ~= nil and not Obj.instanceOf(child, TextField)
				then tostring(child:getText())
				else nil
			if passed and is(child) then
				found = child
			elseif says ~= nil and says == (heading or text) then
				passed, heading = heading == nil, nil
			elseif child.getChildren ~= nil then
				look(child)
			end
		end
	end
	look(Core.scene:getDialog() or Core.scene.root)
	return found
end

local function has(text: string): boolean
	return buttonOf(Core.scene:getDialog() or Core.scene.root, function(child: any): boolean
		return child.getText ~= nil and tostring(child:getText()) == text
	end) ~= nil
end

-- A field with the keyboard's focus takes what its hidden box is typed (host/Typing).
local function write(text: string)
	for _, box in player.boxes do
		if box.focused then
			for _, code in utf8.codes(text) do
				box.write(utf8.char(code))
				play(1)
			end
			play(5)
			return
		end
	end
	error("no field has the keyboard", 0)
end

-- Writes over what is in the field beside a label, the one under a heading if there are more.
local function fill(label: string, text: string, under: string?)
	local field = after(label, function(element: any): boolean
		return Obj.instanceOf(element, TextField)
	end, under)
	assert(field ~= nil, `no field at {label}`)
	touch(field)
	uis.InputBegan:fire(players.event("Keyboard", "LeftControl"), false)
	key("A")
	uis.InputEnded:fire(players.event("Keyboard", "LeftControl"), false)
	play(2)
	write(text)
end

-- Upstream's smallest buttons are 40 units, which are 25 pixels on a small phone (HostGraphics.phoneScale).
local SMALL = 25
-- Upstream's own layouts go a little over the edge.
local NEAR = 4
local function check(heading: string)
	print(`-- {heading}`)
	local scene = Core.scene
	local function walk(group: any, scrolled: boolean)
		for _, child in group:getChildren() do
			if not child.visibleField or child.touchableField == Touchable.disabled then
				continue
			end
			local touched = child.isChecked ~= nil or child.getStyle ~= nil and child.typed ~= nil
			if touched and not (child.isDisabled ~= nil and child:isDisabled()) then
				local width, height = child:getWidth(), child:getHeight()
				local low = child:localToStageCoordinates(Vec2.new(0, 0))
				local left, bottom = low.x, low.y
				local x, y = left + width / 2, bottom + height / 2
				local faults = {}
				if math.min(width, height) < SMALL then
					table.insert(faults, "small")
				end
				-- What a pane hides now, it shows when scrolled.
				local hit = scene:hit(x, y, true)
				local reached = hit ~= nil and (hit == child or hit:isDescendantOf(child))
				if not (scrolled and not reached) then
					if
						left < -NEAR
						or bottom < -NEAR
						or left + width > WIDTH + NEAR
						or bottom + height > HEIGHT + NEAR
					then
						table.insert(faults, "off the screen")
					elseif
						left < EDGES[1] - NEAR
						or left + width > WIDTH - EDGES[3] + NEAR
						or bottom < EDGES[4] - NEAR
					then
						table.insert(faults, "under the edge")
					elseif
						bottom + height > HEIGHT - EDGES[2] - BAR + NEAR and left < EDGES[1] + BAR_BUTTONS - NEAR
					then
						table.insert(faults, "under Roblox's buttons")
					end
					if not reached then
						table.insert(faults, `covered by {if hit == nil then "nothing" else nameOf(hit)}`)
					end
				end
				if #faults > 0 then
					local size = `{math.round(width)} by {math.round(height)}`
					local place = `{math.round(x)}, {math.round(HEIGHT - y)}`
					print(`   {nameOf(child)}, {size} at {place}: {table.concat(faults, ", ")}`)
				end
			elseif child.getChildren ~= nil then
				walk(child, scrolled or child.getScrollY ~= nil)
			end
		end
	end
	-- A dialog has all the touches.
	walk(scene:getDialog() or scene.root, false)
end

local function answer(text: string)
	assert(Core.input:isShowingTextInput(), "nothing asks for a text")
	player.boxes[#player.boxes].Text = text
	player.buttons[#player.buttons].Activated:fire()
	play(20)
end

local function buttons(): string
	local names = {}
	buttonOf(Core.scene:getDialog() or Core.scene.root, function(child: any): boolean
		if child.isChecked ~= nil then
			table.insert(names, nameOf(child))
		end
		return false
	end)
	return table.concat(names, "; ")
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

local function parts(class: string): number
	local count = 0
	for _, object in folder:GetDescendants() do
		count += if object.ClassName == class then 1 else 0
	end
	return count
end

-- What Roblox has to draw of the world: the parts that its camera sees, and the labels on those. A camera that looks up sees none.
local function standing(): (number, number)
	local eye = player.camera.CFrame
	if eye == nil or eye.LookVector.Y > 0 then
		return 0, 0
	end
	local halfZ = eye.Y * math.tan(math.rad(player.camera.FieldOfView) / 2)
	local halfX = halfZ * WIDTH / HEIGHT
	local count, labels = 0, 0
	for _, object in folder:GetDescendants() do
		if not object:IsA("BasePart") or object.CFrame.Y < -5000 or object.CFrame.Y > eye.Y then
			continue
		end
		local frame, size = object.CFrame, object.Size
		local x = math.abs(frame.RightVector.X) * size.X + math.abs(frame.LookVector.X) * size.Z
		local z = math.abs(frame.RightVector.Z) * size.X + math.abs(frame.LookVector.Z) * size.Z
		if math.abs(frame.X - eye.X) - x / 2 >= halfX or math.abs(frame.Z - eye.Z) - z / 2 >= halfZ then
			continue
		end
		count += 1
		local surface = object:FindFirstChildOfClass("SurfaceGui")
		for _, label in if surface ~= nil then surface:GetChildren() else {} do
			labels += if label.Visible then 1 else 0
		end
	end
	return count, labels
end

for _ = 1, 1000 do
	if Vars.clientLoaded or player.kicked ~= nil then
		break
	end
	step(1 / 60)
end
if not Vars.clientLoaded then
	error(`the game didn't load:\n{table.concat(world.warnings, "\n")}`, 0)
end

-- Without a place, the camera goes back to the player.
local function look(x: number?, y: number?, zoom: number?)
	Vars.control.input.panning = x ~= nil
	Core.settings:put("detach-camera", x ~= nil)
	if x ~= nil and y ~= nil then
		Core.camera.position:set(x * Vars.tilesize, y * Vars.tilesize)
	end
	Vars.renderer:setScale((zoom or 1) * 4)
	Vars.renderer.camerascale = Vars.renderer.targetscale
	play(1)
end
local function hud(on: boolean)
	Vars.ui.hudfrag.shownField = on
	play(1)
end

local function color(of: any): { number }
	return { math.round(of.R * 255), math.round(of.G * 255), math.round(of.B * 255) }
end
local pictures: { [string]: any } = {}
-- The files of the pixels, numbered: an image can hold others by the next picture.
local written = 0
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
			written += 1
			picture.file = `{written}.rgba`
			fs.writeFile(`{out}/{picture.file}`, image.data)
		end
		pictures[uri] = picture
	end
	return if uri ~= "" then uri else nil
end

local function screen(object: any): any
	local of: any = { class = object.ClassName, children = {} }
	if object:IsA("GuiObject") then
		local position, size = object.Position, object.Size
		-- The prompt's panel is as wide as what nothing covers, up to a limit.
		local limit = object:FindFirstChildOfClass("UISizeConstraint")
		if limit ~= nil then
			local width = math.min(limit.MaxSize.X, WIDTH - EDGES[1] - EDGES[3])
			size = roblox.UDim2.new(0, width, size.Y.Scale, size.Y.Offset)
		end
		local anchor = object.AnchorPoint
		of.position = {
			position.X.Scale,
			position.X.Offset - anchor.X * size.X.Offset,
			position.Y.Scale,
			position.Y.Offset - anchor.Y * size.Y.Offset,
		}
		of.size = { size.X.Scale, size.X.Offset, size.Y.Scale, size.Y.Offset }
		of.rotation, of.z, of.visible = object.Rotation, object.ZIndex, object.Visible
		of.clips = object.ClipsDescendants
		of.back, of.backClear = color(object.BackgroundColor3), object.BackgroundTransparency
		local gradient = object:FindFirstChildOfClass("UIGradient")
		if gradient ~= nil then
			-- One color, halfway.
			local ends, clears = gradient.Color.Keypoints, gradient.Transparency.Keypoints
			of.back = color(ends[1].Value:Lerp(ends[2].Value, 0.5))
			of.backClear = (clears[1].Value + clears[2].Value) / 2
		end
	end
	if of.class == "ImageLabel" then
		of.image, of.color, of.clear = read(object, "Image"), color(object.ImageColor3), object.ImageTransparency
		of.from = { object.ImageRectOffset.X, object.ImageRectOffset.Y }
		of.part = { object.ImageRectSize.X, object.ImageRectSize.Y }
		if object.ScaleType == roblox.Enum.ScaleType.Tile then
			local tile = object.TileSize
			of.tile = { tile.X.Scale, tile.X.Offset, tile.Y.Scale, tile.Y.Offset }
		end
	elseif of.class == "TextLabel" then
		of.text, of.color, of.clear = object.Text, color(object.TextColor3), object.TextTransparency
		of.textSize = object.TextSize
	elseif of.class == "UIStroke" then
		of.thickness, of.color, of.clear = object.Thickness, color(object.Color), object.Transparency
	end
	for _, child in object:GetChildren() do
		table.insert(of.children, screen(child))
	end
	for _, child in typed do
		if child.Parent == object then
			local position, size, back = child.Position, child.Size, child.BackgroundColor3
			table.insert(of.children, {
				class = child.ClassName or "TextBox",
				children = {},
				position = { position.X.Scale, position.X.Offset, position.Y.Scale, position.Y.Offset },
				size = { size.X.Scale, size.X.Offset, size.Y.Scale, size.Y.Offset },
				rotation = 0,
				z = 1,
				visible = true,
				back = color(back),
				backClear = 0,
				text = child.Text,
				color = color(child.TextColor3),
				clear = 0,
				textSize = child.TextSize,
			})
		end
	end
	return of
end

local function part(object: any): any
	local frame, size = object.CFrame, object.Size
	local wedge = object.ClassName == "WedgePart"
	local texture = object:FindFirstChildOfClass("Texture")
	local decal, surface = texture or object:FindFirstChildOfClass("Decal"), object:FindFirstChildOfClass("SurfaceGui")
	-- A wedge is as high as it gets at its back, and has no height at its front. An image lies as Roblox lays it on a
	-- part's top face (render/TopFace): its width runs to -X, and that of a gui to -Z.
	local along = if wedge
		then -frame.LookVector
		elseif decal ~= nil then -frame.RightVector
		elseif surface ~= nil then frame.LookVector
		else frame.RightVector
	local of: any = {
		wedge = wedge,
		at = { frame.X, frame.Y, frame.Z },
		size = if wedge then { size.Z, size.Y } elseif surface ~= nil then { size.Z, size.X } else { size.X, size.Z },
		along = { along.X, along.Z },
		-- Whether its top is on the left of that.
		turned = wedge and along.X * frame.UpVector.Z - along.Z * frame.UpVector.X > 0,
	}
	if texture ~= nil then
		-- In studs: how large an image is, and how far into one the left top of the part is (PartBackend's OFFSET).
		of.tile = { texture.StudsPerTileU, texture.StudsPerTileV }
		of.offset = { texture.OffsetStudsU, texture.OffsetStudsV }
	end
	if decal ~= nil then
		of.image, of.color, of.clear = read(decal, "Texture"), color(decal.Color3), decal.Transparency
		-- Which part of its image it shows, in images: from where, and how much. Lune knows none of one that wasn't set.
		local set, offset, scale = pcall(function(): (any, any)
			return decal.UVOffset, decal.UVScale
		end)
		if set and texture == nil and scale.X ~= 0 then
			of.uv = { offset.X, offset.Y, scale.X, scale.Y }
		end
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
	else
		of.color, of.clear = color(object.Color), object.Transparency
	end
	return of
end

-- What a group shows (roblox/client/render/Groups): a part for each label on it, a little above the one before.
local function group(object: any, surface: any): { any }
	local frame, size, all = object.CFrame, object.Size, {}
	for _, label in surface:GetChildren() do
		if not label.Visible then
			continue
		end
		local position, scale = label.Position, label.Size
		local place = frame * roblox.CFrame.new((position.Y.Scale - 0.5) * size.X, 0, (0.5 - position.X.Scale) * size.Z)
		local angle = math.rad(label.Rotation)
		local along = frame.LookVector * math.cos(angle) + frame.RightVector * math.sin(angle)
		local of: any = {
			at = { place.X, place.Y + label.ZIndex / 10000, place.Z },
			size = { scale.X.Scale * size.Z, scale.Y.Scale * size.X },
			along = { along.X, along.Z },
		}
		if label.ImageTransparency == 1 then
			of.color, of.clear = color(label.BackgroundColor3), label.BackgroundTransparency
		else
			of.image, of.color, of.clear = read(label, "Image"), color(label.ImageColor3), label.ImageTransparency
			of.from = { label.ImageRectOffset.X, label.ImageRectOffset.Y }
			of.part = { label.ImageRectSize.X, label.ImageRectSize.Y }
		end
		table.insert(all, of)
	end
	return all
end

-- Writes what is on the screen for picture.js, which draws it once all is played.
local shots: { any } = {}
function capture(name: string)
	for image, content in world.contents do
		contents[content.Uri] = image
	end
	pictures = {}
	local shown: any = { screen = screen(guis.of(player.parent)), parts = {}, images = pictures }
	shown.window = { WIDTH, HEIGHT }
	local prompt = player.parent:FindFirstChild("RodustryPrompt")
	if prompt ~= nil then
		-- In what nothing covers, and with a keyboard below it while its field has the focus.
		shown.prompt = screen(prompt)
		shown.keyboard = player.boxes[#player.boxes].focused
		shown.free = { EDGES[1], EDGES[2] + BAR, WIDTH - EDGES[1] - EDGES[3], HEIGHT - EDGES[2] - EDGES[4] - BAR }
	end
	shown.bar = { EDGES[1], EDGES[2], BAR_BUTTONS, BAR }
	if phone then
		shown.edges = EDGES
	end
	local camera = player.camera.CFrame
	-- The menu has no world, and so no camera over it.
	shown.camera = if camera ~= nil then { camera.X, camera.Y, camera.Z, player.camera.FieldOfView } else { 0, 0, 0, 1 }
	for _, object in folder:GetDescendants() do
		-- What isn't used now waits far below.
		if object:IsA("BasePart") and object.CFrame.Y > -5000 then
			local surface = object:FindFirstChildOfClass("SurfaceGui")
			local label = if surface ~= nil then surface:FindFirstChildOfClass("ImageLabel") else nil
			if label ~= nil and label.AnchorPoint.X == 0.5 then
				for _, one in group(object, surface) do
					table.insert(shown.parts, one)
				end
			else
				table.insert(shown.parts, part(object))
			end
		end
	end
	table.insert(
		shots,
		{ file = if name == "" then PICTURE else string.gsub(PICTURE :: string, "%.png$", `-{name}.png`) }
	)
	fs.writeFile(`{out}/shown{#shots}.json`, serde.encode("json", shown))
	fs.writeFile(`{out}/shots.json`, serde.encode("json", shots))
end

local function chat(text: string)
	key("Return")
	write(text)
	key("Return")
end

local function reads(): string
	local lines: { [number]: { { x: number, text: string } } } = {}
	local rows: { number } = {}
	local objects: { any } = {}
	for _, child in guis.of(player.parent):GetChildren() do
		if child.Visible then
			table.insert(objects, child)
			for _, object in child:GetDescendants() do
				table.insert(objects, object)
			end
		end
	end
	for _, object in objects do
		local seen = object.ClassName == "TextLabel" and object.Visible
		local place = if seen then object.Position else nil
		-- From the bottom left, down: what is off the screen isn't read, and neither is what is clear.
		if
			place ~= nil
			and object.TextTransparency < 0.9
			and place.Y.Offset < 0
			and place.Y.Offset > -Core.graphics:getHeight()
		then
			local y = math.round(place.Y.Offset)
			if lines[y] == nil then
				lines[y] = {}
				table.insert(rows, y)
			end
			table.insert(lines[y], { x = place.X.Offset, text = object.Text })
		end
	end
	table.sort(rows)
	local all = {}
	for _, y in rows do
		table.sort(lines[y], function(a, b)
			return a.x < b.x
		end)
		local text, right_ = "", -math.huge
		for _, one in lines[y] do
			-- A space isn't drawn, and neither is what is between two texts.
			text ..= (if one.x - right_ > 40 then "   " elseif one.x - right_ > 14 then " " else "") .. one.text
			right_ = one.x
		end
		table.insert(all, text)
	end
	return table.concat(all, "\n")
end

local function join()
	Vars.ui.join:connect("roblox", Vars.port)
	play(60)
end

local numbers = 0
local friends: { [string]: any } = {}

local function friend(who: string, as: { phone: (boolean | string)?, menu: boolean? }?): any
	local how: { phone: (boolean | string)?, menu: boolean? } = as or {}
	local env = table.clone(process.env :: any)
	env.PLAYER, env.PHONE, env.MENU = who, if how.phone == true then "1" else how.phone, if how.menu then "1" else nil
	local args = { "run", "tools/play/client", process.args[1], "" }
	if out ~= nil then
		-- Their pictures are in a folder of their own until they are drawn.
		local folder_ = `{out}/{who}`
		fs.writeDir(folder_)
		table.insert(args, folder_)
		table.insert(args, (string.gsub(PICTURE :: string, "%.png$", `-{who}.png`)))
	end
	local child = process.create("lune", args, { env = env })
	for _, stream in { child.stdout, child.stderr } do
		task.spawn(function()
			while true do
				local text = stream:read()
				if text == nil then
					return
				end
				for line in string.gmatch(text, "[^\n]+") do
					print(`{who}: {line}`)
				end
			end
		end)
	end
	ask("/await", who)
	play(1)
	-- Lune ends a process that nothing holds.
	local it: any = { number = 0, child = child }
	-- The server would wait for ever for one that failed.
	task.spawn(function()
		child:status()
		it.gone = true
		ask("/bye", "", who)
	end)
	function it.begin(code: string)
		numbers += 1
		it.number = numbers
		ask("/run", buffer.tostring(Plain.encode({ to = who, code = code, number = numbers })))
	end
	function it.finish(): string
		while answers[it.number] == nil do
			if it.gone then
				error(`{who}'s client is gone`, 0)
			end
			play(1)
		end
		local said = answers[it.number]
		if not said.ok then
			error(`{who}: {said.text}`, 0)
		end
		return said.text
	end
	function it.quit()
		friends[who] = nil
		it.begin("quit()")
		play(2)
	end
	friends[who] = it
	return setmetatable(it, {
		__call = function(_self: any, code: string): string
			it.begin(code)
			return it.finish()
		end,
	})
end

-- Where the server has the units.
local WHERE = [[
local all = {}
for _, unit in Groups.unit do
	table.insert(all, `{unit.id}:{unit.x}:{unit.y}`)
end
return table.concat(all, " ")
]]

-- What a player's computer has of it, for so many ticks of the server.
local function measureReal(name: string, count: number, each: (() -> ())?)
	local budget = tonumber(process.env.PACE)
	pace(budget)
	-- It has to find its pace, and its step (roblox/client/Slow): SETTLE is for how many ticks.
	local took: { number } = {}
	lengths = took
	play(tonumber(process.env.SETTLE) or 30)
	table.clear(took)
	redrawn, glided = { 0, 0 }, { 0, 0 }
	local first = Core.graphics:getFrameId()
	evenness.begin()
	device.begin(stage.pace.time, Time.time)
	budgets.speed = function(): number
		return device.speed
	end
	budgets.begin()
	meter.measure(name, count, function()
		for _ = 1, count // 10 do
			if each ~= nil then
				each()
			end
			play(10)
			local places: { [string]: { number } } = {}
			for id, x, y in string.gmatch(server(WHERE), "(%d+):([-%d.]+):([-%d.]+)") do
				places[id] = { tonumber(x) :: number, tonumber(y) :: number }
			end
			evenness.truth(places)
		end
	end)
	budgets.finish()
	local games = Core.graphics:getFrameId() - first
	local now, ticksNow = stage.pace.time, Time.time
	lengths, apart, behind = nil, 1, 0
	local sum, off = 0, 0
	for _, seconds in took do
		sum += seconds
	end
	for i = 2, #took do
		off += math.abs(took[i] - took[i - 1])
	end
	table.sort(took)
	local function within(share: number): number
		return took[math.ceil(#took * share)] * 1000
	end
	print(
		string.format(
			"  on the player's computer: %.1f frames a second, %.1f of the game's; %.0f parts moved in one with a new picture, %.0f in the others, %.0f on average",
			#took / count * 60,
			games / count * 60,
			redrawn[1] / math.max(redrawn[2], 1),
			glided[1] / math.max(glided[2], 1),
			(redrawn[1] + glided[1]) / math.max(redrawn[2] + glided[2], 1)
		)
	)
	print(
		string.format(
			"  script: %.1f ms a frame, 90 in 100 within %.1f, 95 within %.1f, 99 within %.1f, the longest %.1f; %.1f from one to the next",
			sum / #took * 1000,
			within(0.9),
			within(0.95),
			within(0.99),
			within(1),
			off / math.max(1, #took - 1) * 1000
		)
	)
	device.finish(now, ticksNow)
	evenness.finish(Vars.renderer.camerascale)
end

-- The seconds from now on, one after another (tools/frame/minute.luau), without waiting for anything to settle.
local function measureMinute(name: string, seconds: number)
	pace(tonumber(process.env.PACE))
	lengths = {}
	minute.begin()
	play(seconds * 60)
	minute.finish(name)
	lengths, apart, behind = nil, 1, 0
end

-- What the longest frames of run did (tools/frame/spikes.luau), which plays something.
local function measureSpikes(name: string, run: () -> ())
	if spikes.profiler ~= nil and not spikes.profiler.on then
		spikes.profiler:start()
	end
	spikes.begin(name)
	run()
	spikes.finish()
end

-- How long the picture takes to be whole after go has put the camera elsewhere (tools/frame/jump.luau).
local function measureJump(name: string, go: () -> ())
	jump.measure(
		name,
		go,
		function(): number
			play(1)
			return lastFrame
		end,
		stage.view,
		world.load("roblox/client/render/ChunkGrid"),
		function(): { number }
			local camera = Core.camera
			local x, y = camera.position.x, camera.position.y
			return { x - camera.width / 2, y - camera.height / 2, x + camera.width / 2, y + camera.height / 2 }
		end
	)
end

local quitting = false
-- kept is what a script leaves for the next one, which has its own globals.
local environment: any
environment = {
	kept = {},
	Vars = Vars,
	Core = Core,
	Groups = Groups,
	Icon = Icon,
	Vec2 = Vec2,
	player = player,
	-- For a script that moves the engine's own way: what a player's hand does, as tests/roblox/players has it.
	events = players.event,
	env = process.env,
	print = print,
	play = play,
	pass = pass,
	server = server,
	at = at,
	move = move,
	click = click,
	down = down,
	up = up,
	drag = drag,
	right = right,
	scroll = scroll,
	key = key,
	hold = hold,
	keyDown = keyDown,
	keyUp = keyUp,
	pad = pad,
	tap = tap,
	swipe = swipe,
	finger = finger,
	pinch = pinch,
	check = check,
	photo = function(name: string)
		if out ~= nil then
			capture(name)
		end
	end,
	answer = answer,
	buttons = buttons,
	press = press,
	say = say,
	has = has,
	write = write,
	fill = fill,
	pick = pick,
	built = built,
	parts = parts,
	standing = standing,
	longest = longest,
	stretches = stretches,
	pace = pace,
	measure = function(name: string, count: number, each: (() -> ())?)
		if process.env.TRIAL ~= nil and (meter.side == nil or meter.side == "now") then
			environment.include(process.env.TRIAL)
		end
		if spikes.on then
			measureSpikes(name, function()
				for _ = 1, if each ~= nil then count else 1 do
					if each ~= nil then
						each()
					end
					play(if each ~= nil then 1 else count)
				end
			end)
			return
		end
		if process.env.FPS == "real" then
			-- Six seconds of a game say how often a frame is long.
			measureReal(name, count * 3, each)
			return
		end
		apart = math.max(1, math.round(60 / (tonumber(process.env.FPS) or 60)))
		meter.measure(name, count // apart, function(frames: number)
			if each == nil then
				play(frames * apart)
				return
			end
			for _ = 1, frames do
				each()
				play(apart)
			end
		end)
		apart = 1
	end,
	minute = measureMinute,
	spikes = measureSpikes,
	jump = measureJump,
	load = world.load,
	texts = texts,
	warnings = function(): { string }
		return world.warnings
	end,
	module = module,
	look = look,
	view = function(name: string)
		world.services.Players.LocalPlayer:SetAttribute("RodustryLook", name)
	end,
	seen = function(how: string)
		world.services.Players.LocalPlayer:SetAttribute("RodustrySeen", how)
	end,
	hud = hud,
	chat = chat,
	reads = reads,
	join = join,
	friend = if lead then friend else nil,
	quit = function()
		quitting = true
	end,
}
function environment.include(path: string)
	luau.load(fs.readFile(path), { debugName = path, environment = environment })()
end
local function run(path: string): (boolean, any)
	return xpcall(function()
		luau.load(fs.readFile(path), { debugName = path, environment = environment })()
	end, debug.traceback :: any)
end

ask("/ready", "")
if lead and not straight then
	-- Before anything else is over the world: what the menu loads takes some frames.
	play(30)
end
if process.env.MENU == nil and not straight then
	join()
end

local ran, fault = true, nil :: any
if not lead then
	while not quitting do
		if #runs == 0 then
			play(1)
			continue
		end
		local one = table.remove(runs, 1)
		local ok, answer_ = xpcall(function(): any
			return luau.load(one.code, { debugName = me, environment = environment })()
		end, debug.traceback :: any)
		table.insert(answered, { number = one.number, ok = ok, text = tostring(answer_) })
	end
elseif script == "-" then
	while true do
		local line = string.gsub(stdio.readLine(), "%s+$", "")
		if line == "" then
			break
		end
		local ok, problem = run(line)
		if not ok then
			print(`the script failed: {problem}`)
		end
		print("done")
	end
else
	ran, fault = run(script)
end

print(`{ticks} ticks, {math.round(bytes / math.max(ticks, 1) * 60 / 1024 * 10) / 10} kB a second from the server`)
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

if lead then
	if out ~= nil then
		capture("")
	end
	for _, one in friends do
		one.quit()
	end
end
ask("/bye", "")
if not ran then
	error(fault, 0)
end
