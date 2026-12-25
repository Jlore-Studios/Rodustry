--!strict
-- Rodustry: original file (GPL-3.0).
-- The planets of the campaign: what the client shows of a moment of their dialog, beside the same moment as upstream's OpenGL and shaders
-- draw it (space.luau). Both are given the one draw list that PlanetDialog and PlanetRenderer leave.
--
--   lune run tools/sight/globe                 every moment
--   lune run tools/sight/globe erekir          those whose names begin so
--   AIR=1 lune run tools/sight/globe           each with the planets' air, to look at
--   SIZE=1280x720 lune run tools/sight/globe   as large as that, in place of 640x360
--
-- build/sight/globe-<moment>.png has the client's on the left, then upstream's, then how far they are apart.
local fs = require("@lune/fs")
local process = require("@lune/process")

local compare = require("./compare")
local glass = require("./glass")
local host = require("../../tests/roblox/host")
local Images = require("./images")
local paint = require("./paint")
local screens = require("../../tests/roblox/screens")
local space = require("./space")

local Core = require("../../src/core/arc/Core") :: any
local DrawList = require("../../src/view/DrawList") :: any
local HostFonts = require("../../src/view/HostFonts") :: any
local Items = require("../../src/core/content/Items") :: any
local Planets = require("../../src/core/content/Planets") :: any
local SectorPresets = require("../../src/core/content/SectorPresets") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any
local roblox: any = require("@lune/roblox")

local FOLDER = "build/sight"
local MOST = tonumber(process.env.MOST) or 6
local WIDE, HIGH = string.match(process.env.SIZE or "640x360", "^(%d+)x(%d+)$")
assert(WIDE ~= nil, "SIZE is a width and a height, as 640x360")
local WIDTH, HEIGHT = tonumber(WIDE) :: number, tonumber(HIGH) :: number

-- How many pixels are known to differ, at the size that is taken if none is said (docs/lanes/sight.md says why): where a line goes behind a
-- planet, which is left out by its middle and not by the pixel, the feet of a sector's sides, that go through the ground, the far half of a
-- way that is seen from its end, and the edges of what is turned.
local KNOWN: { [string]: number } = {
	betweenSoon = 33,
	erekir = 91,
	erekirNear = 79,
	erekirNight = 68,
	erekirSide = 89,
	gier = 15,
	launch = 194,
	serpuloAirNight = 151,
	serpuloArc = 118,
	serpuloFar = 58,
	serpuloNear = 664,
	serpuloNight = 45,
	serpuloOwn = 225,
	serpuloOwnSide = 233,
	serpuloPole = 185,
	serpuloSide = 85,
}
-- And how many more are nothing.
local ROOM = 15

type Moment = {
	-- What the dialog looks at.
	look: any,
	-- How far the camera is turned from there, in degrees, to the side and up.
	aside: number?,
	above: number?,
	zoom: number?,
	alpha: number?,
	selected: any?,
	hovered: any?,
	mode: string?,
	launch: any?,
	-- From another planet, and how far on the way.
	from: any?,
	way: number?,
	-- In place of a sector's own planet.
	planet: any?,
	time: number?,
	-- With the atmospheres, and nothing over them.
	air: boolean?,
	-- Where the sun is, by the universe's seconds.
	seconds: number?,
	ready: (() -> ())?,
}

-- A sector that is the player's.
local function own(sector: any, wave: boolean?)
	sector.save = sector.save or {}
	sector.info.hasCore, sector.info.waves, sector.info.attack = true, wave == true, false
end

local function moments(): { [string]: Moment }
	local zero, forest = SectorPresets.groundZero.sector, SectorPresets.frozenForest.sector
	local onset = SectorPresets.onset.sector
	local shores = SectorPresets.ruinousShores.sector
	-- A field of the player's own beside others.
	local function campaign()
		own(zero)
		own(forest, true)
		own(shores)
		SectorPresets.frozenForest:quietUnlock()
		SectorPresets.ruinousShores:quietUnlock()
		forest.info.destination = zero
		forest.info.export:put(Items.copper, { mean = 1 })
	end
	local target = zero:near():first()
	return {
		serpulo = { look = zero },
		serpuloArc = { look = zero, hovered = forest },
		serpuloFar = { look = zero, zoom = 1.6 },
		serpuloAway = { look = zero, zoom = 2, alpha = 0 },
		serpuloAir = { look = zero, zoom = 0.8, air = true },
		serpuloAirSide = { look = zero, aside = 80, air = true },
		serpuloAirNight = { look = zero, aside = 180, air = true },
		erekirAir = { look = onset, zoom = 0.8, air = true },
		erekirAirSide = { look = onset, aside = 80, air = true },
		erekirAirNight = { look = onset, aside = 180, air = true },
		serpuloNight = { look = zero, aside = 180, selected = target },
		serpuloSide = { look = zero, aside = 70, selected = zero },
		serpuloPole = { look = zero, above = 60, zoom = 0.8 },
		serpuloOwn = { look = zero, selected = zero, ready = campaign },
		serpuloOwnSide = { look = zero, aside = 50, above = 20, selected = zero, time = 40, ready = campaign },
		serpuloNear = { look = forest, zoom = 0.6, hovered = shores, selected = zero, time = 60, ready = campaign },
		erekir = { look = onset, selected = onset },
		erekirNight = { look = onset, aside = 180 },
		erekirSide = { look = onset, aside = 60, hovered = onset },
		erekirNear = { look = onset, zoom = 0.6, aside = 20 },
		erekirFar = { look = onset, zoom = 1.9, alpha = 0.3 },
		launch = {
			look = onset,
			mode = "planetLaunch",
			launch = zero,
			selected = onset,
			time = 30,
			ready = campaign,
		},
		between = { look = onset, from = Planets.serpulo, way = 0.5, mode = "planetLaunch", launch = zero },
		betweenSoon = { look = onset, from = Planets.serpulo, way = 0.9, mode = "planetLaunch", launch = zero },
		sun = { look = zero, planet = Planets.sun },
		gier = { look = zero, planet = Vars.content:planet("gier") },
		tantros = { look = zero, planet = Vars.content:planet("tantros") },
		verilus = { look = zero, planet = Vars.content:planet("verilus") },
	}
end

local function set(moment: Moment)
	local dialog = Vars.ui.planet
	local state = dialog.state
	if moment.ready ~= nil then
		moment.ready()
	end
	Vars.universe.secondsField = moment.seconds or 0
	for _, planet in Vars.content:planets() do
		planet:getWorldPosition(planet.position)
	end
	Time.time, Time.globalTime = moment.time or 0, moment.time or 0
	state.planet = moment.planet or moment.look.planet
	moment.look.planet:lookAt(moment.look, state.camPos)
	state.camPos:rotate(state.camPos:cpy():setZero():set(0, 1, 0), moment.aside or 0)
	state.camPos.y += math.sin(math.rad(moment.above or 0)) * state.camPos:len() * 1.5
	state.zoom, state.uiAlpha = moment.zoom or 1, moment.alpha or if moment.air then 0 else 1
	Core.settings:put("atmosphere", moment.air == true or process.env.AIR ~= nil)
	state.otherCamPos, state.otherCamAlpha = nil, 0
	if moment.from ~= nil then
		state.otherCamPos, state.otherCamAlpha = moment.from.position:cpy(), moment.way :: number
	end
	dialog.selected, dialog.hoveredField = moment.selected, moment.hovered
	dialog.mode, dialog.launchSector = dialog.Mode[moment.mode or "look"], moment.launch
end

-- The draw list of the planets alone, on a screen of the pictures' size.
local function record(): any
	local list, before, graphics = DrawList.new(), Core.batch, Core.graphics
	Core.batch = list
	Core.graphics = setmetatable({
		getWidth = function(): number
			return WIDTH
		end,
		getHeight = function(): number
			return HEIGHT
		end,
	}, { __index = graphics })
	list:begin()
	Vars.ui.planet.planets:render(Vars.ui.planet.state)
	list:finish()
	Core.batch, Core.graphics = before, graphics
	return list
end

type Client = { target: (list: any) -> space.Target }

-- The client's own way to show a list, on a screen of its own.
local function client(): Client
	local world = host.new()
	local images = Images.new(world, false)
	local assets = world.load("roblox/client/render/Assets").new()
	-- An icon's image is uploaded by its name.
	assets.assets = setmetatable({}, {
		__index = function(_all: any, name: string): any
			return if string.sub(name, 1, 10) == "icon-font/"
				then { image = `rbxasset://{name}`, width = 64, height = 64 }
				else images.assets[name]
		end,
	})
	local backend = world.load("roblox/client/render/ScreenBackend").new(assets, roblox.Instance.new("Folder"))
	local scene = world.load("roblox/client/render/Scene").new(assets, function() end)
	local frame = world.load("roblox/client/render/SpriteFrame").new(backend, {
		find = HostFonts.find,
		cell = 100,
		scenes = scene,
	})
	local function find(object: any): glass.Pixels?
		local content = object.ImageContent
		local uri = if content ~= nil then content.Uri else nil
		if uri ~= nil and string.sub(uri, 1, 7) == "object:" then
			return images.pixelsOf(uri)
		end
		return nil
	end
	return {
		target = function(list: any): space.Target
			local turns = 0
			repeat
				frame:show(list, 0, 0, WIDTH, HEIGHT)
				scene:next()
				turns += 1
			until scene:settled() or turns > 400
			frame:show(list, 0, 0, WIDTH, HEIGHT)
			local target = space.target(WIDTH, HEIGHT)
			glass.draw(target, backend.gui, {
				image = find,
				mesh = function(part: any): any
					return images.service.meshOf[part]
				end,
			})
			return target
		end,
	}
end

local function picture(target: space.Target): paint.Picture
	local data = buffer.create(buffer.len(target.color))
	for i = 0, buffer.len(data) - 4, 4 do
		buffer.writef32(data, i, buffer.readf32(target.color, i) * 255)
	end
	return { width = WIDTH, height = HEIGHT, data = data } :: any
end

local function apart(one: paint.Picture, other: paint.Picture): paint.Picture
	local data = buffer.create(buffer.len(one.data))
	for i = 0, buffer.len(data) - 4, 4 do
		buffer.writef32(data, i, math.abs(buffer.readf32(one.data, i) - buffer.readf32(other.data, i)) * 2)
	end
	return { width = WIDTH, height = HEIGHT, data = data } :: any
end

local wrong, told = 0, process.env.SIZE == nil and process.env.AIR == nil
screens.playing("window", function(it)
	fs.writeDir(FOLDER)
	Core.settings:put("campaignselect", true)
	Vars.ui.planet:show()
	for _ = 1, 3 do
		it.settle()
	end
	local all = moments()
	local names = {}
	for name in all do
		local wanted = #process.args == 0
		for _, start in process.args do
			wanted = wanted or string.sub(name, 1, #start) == start
		end
		if wanted then
			table.insert(names, name)
		end
	end
	table.sort(names)
	local shows = client()
	for _, name in names do
		local began = os.clock()
		set(all[name])
		local list = record()
		local kept = picture(shows.target(list))
		local target = space.target(WIDTH, HEIGHT)
		space.draw(target, list, { lies = true })
		local plain = picture(target)
		local view = { x = WIDTH / 2, y = HEIGHT / 2, scale = 1, width = WIDTH, height = HEIGHT } :: any
		local patches = compare.patches(
			{ things = {}, picture = kept },
			{ things = {}, picture = plain },
			view,
			function(uri: string): string
				return uri
			end,
			MOST
		)
		fs.writeFile(`{FOLDER}/globe-{name}.png`, paint.png(kept, plain, apart(kept, plain)))
		local pixels, known = 0, KNOWN[name] or 0
		for _, patch in patches do
			pixels += patch.pixels
		end
		local more = pixels > known * 1.15 + ROOM
		print(
			string.format(
				"%s: %d pixels differ%s, %.1f s",
				name,
				pixels,
				if told then `, {known} are known{if more then ": WRONG" else ""}` else "",
				os.clock() - began
			)
		)
		if more then
			wrong += 1
			print(compare.text(patches, MOST))
		end
	end
end)()
print(`{wrong} moments differ by more than is known`)
process.exit(if wrong > 0 then 1 else 0)
