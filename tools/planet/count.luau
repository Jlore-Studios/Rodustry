--!strict
-- Rodustry: original file (GPL-3.0).
-- What the client tells Roblox to show the map of the planets, frame by frame, as a player turns it, zooms it or leaves it alone. The dialog's
-- own draw list goes through the client's own Scene, SpriteFrame and ScreenBackend, whose objects only count here (tools/frame/standins).
-- These are counts, so they are the same on every machine.
--
--   local map = count.open(it, 1140, 520)      in a client that was loaded (tests/roblox/screens.luau). Of Erekir with a third, "erekir"
--   map.opening(90)                            the first frames, each with what was told and how long it took, if nothing was drawn before
--   map.rest()                                 lets it come to rest, however many frames that takes
--   map.frames("turned", 30)                   { told = what was told a frame, objects = how many heard of it a frame, most =
--                                              the most told in one of them, by = the same by what was told, and vertices, mostVertices,
--                                              heavy and quiet: how large the meshes were that were told anything, which is what Roblox's
--                                              own part of the frame goes by }
--   count.parts                                how long the parts of a frame took since it was cleared, by their names, in seconds
local host = require("../../tests/roblox/host")
local standins = require("../frame/standins")

local Core = require("../../src/core/arc/Core") :: any
local DrawList = require("../../src/view/DrawList") :: any
local HostFonts = require("../../src/view/HostFonts") :: any
local Items = require("../../src/core/content/Items") :: any
local PlanetDialog = require("../../src/core/ui/dialogs/PlanetDialog") :: any
local PlanetRenderer = require("../../src/core/graphics/g3d/PlanetRenderer") :: any
local Mathf = require("../../src/core/arc/math/Mathf") :: any
local OwnedCampaign = require("../../src/core/net/OwnedCampaign") :: any
local SectorPresets = require("../../src/core/content/SectorPresets") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Tmp = require("../../src/core/arc/util/Tmp") :: any
local Vars = require("../../src/core/Vars") :: any
local Vec3 = require("../../src/core/arc/math/geom/Vec3") :: any

local count = {}

-- How long the port has drawn into the list, and the client shown it, in seconds.
count.drawing, count.showing = 0, 0
-- And how long what waits for a frame to go by, as the making of the meshes does, has run.
count.making = 0
count.parts = {} :: { [string]: number }
-- What a mesh may have that is told in every frame.
count.FEW = 1000
-- Whether what lies on a planet comes by name (PlanetRenderer.marks), as it does in the game.
count.marks = true
-- Whether the parts of a frame are timed, from open on.
count.times = false

local LIGHT = { "CFrame", "Color3", "Enum", "Instance", "UDim2", "Vector2", "Vector3" }

export type Kind = "standing" | "turned" | "zoomed"
export type Told = {
	told: number,
	objects: number,
	most: number,
	by: { [string]: number },
	-- How many vertices are in the meshes that were told anything, a frame and in the worst one, and in how many of 100 frames there were
	-- more than a few (count.FEW).
	vertices: number,
	mostVertices: number,
	heavy: number,
	-- And in how many none was told anything.
	quiet: number,
}
export type Map = {
	scene: any,
	draw: (kind: Kind) -> (),
	rest: () -> number,
	frames: (kind: Kind, frames: number) -> Told,
	opening: (frames: number) -> { First },
}

-- One of the first frames: how long it took in Lune, for which the meshes' threads, the dialog and the scene are, and what was told.
export type First = { made: number, drawn: number, shown: number, told: number, by: { [string]: number } }

-- What was told since it was cleared, and by whom.
local told: { [string]: number } = {}
local objects: { [any]: boolean } = {}
-- How many vertices a mesh has. Roblox takes in all of them again if one color or one place of it is told.
local sizes: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any

local function touched(): number
	local sum = 0
	for object in objects do
		sum += sizes[object] or 0
	end
	return sum
end

local function tell(object: any, name: string)
	told[name] = (told[name] or 0) + 1
	objects[object] = true
end

-- An object whose methods and properties count: a mesh, an image, a part of a mesh.
local function counted(class: string, own: { [string]: any }): any
	local object: any = {}
	return setmetatable(object, {
		__index = function(_: any, name: string): any
			local value = own[name]
			if value ~= nil then
				return value
			end
			return function(): any
				tell(object, `{class}:{name}`)
				return nil
			end
		end,
		__newindex = function(_: any, name: string, value: any)
			tell(object, `{class}.{name}`)
			own[name] = value
		end,
	})
end

local function service(): any
	local ids = 0
	local function id(object: any, name: string): number
		tell(object, name)
		ids += 1
		return ids
	end
	local function mesh(): any
		local own: any = {}
		local object = counted("EditableMesh", own)
		sizes[object] = 0
		for _, name in { "AddVertex", "AddColor", "AddTriangle" } do
			own[name] = function(): number
				if name == "AddVertex" then
					sizes[object] += 1
				end
				return id(object, `EditableMesh:{name}`)
			end
		end
		return object
	end
	return {
		CreateEditableMesh = mesh,
		CreateEditableMeshAsync = function(_self: any, content: any): any
			return content
		end,
		CreateMeshPartAsync = function(): any
			return standins.Instance.new("MeshPart")
		end,
		CreateEditableImage = function(_self: any, options: any): any
			return counted("EditableImage", { Size = options.Size })
		end,
	}
end

-- Has a method's time counted, less what is counted of others in it.
local inside: { number } = {}
local function timed(owner: any, name: string, as: string)
	local run = owner[name]
	owner[name] = function(...: any): ...any
		local began = os.clock()
		table.insert(inside, 0)
		local out = table.pack(run(...))
		local took = os.clock() - began
		local others = table.remove(inside) :: number
		count.parts[as] = (count.parts[as] or 0) + took - others
		if #inside > 0 then
			inside[#inside] += took
		end
		return table.unpack(out, 1, out.n)
	end
end

-- The instances are tools/frame's, which count by their class. Here who was told counts too.
local function instances(): any
	return {
		new = function(class: string): any
			local inner = standins.Instance.new(class)
			local object: any = {}
			tell(object, `new {class}`)
			return setmetatable(object, {
				__index = function(_: any, name: string): any
					local value = inner[name]
					if type(value) ~= "function" then
						return value
					end
					return function(_self: any, ...: any): any
						if name == "Destroy" then
							tell(object, `{class}:Destroy`)
						end
						return value(inner, ...)
					end
				end,
				__newindex = function(_: any, name: string, value: any)
					tell(object, `{class}.{name}`)
					inner[name] = value
				end,
			})
		end,
	}
end

-- A campaign with some sectors of the player's own, one that sends to another, and one chosen. planet: "erekir", or "all" for Serpulo with
-- everything researched and its owner on a server, where each sector that has a name pulses twice.
local function campaign(planet: string?)
	if planet == "all" then
		OwnedCampaign.ask = function() end
		for _, one in Vars.content:planets() do
			if one.techTree ~= nil then
				one.techTree:each(function(node: any)
					node.content:quietUnlock()
				end)
			end
		end
	end
	if planet == "erekir" then
		local onset, aegis = SectorPresets.onset.sector, SectorPresets.aegis.sector
		for _, sector in { onset, aegis } do
			sector.save = sector.save or {}
			sector.info.hasCore, sector.info.waves, sector.info.attack = true, false, false
		end
		SectorPresets.aegis:quietUnlock()
		SectorPresets.lake:quietUnlock()
		aegis.info.destination = onset
		aegis.info.export:put(Items.beryllium, { mean = 1 })
		return onset
	end
	local zero, forest = SectorPresets.groundZero.sector, SectorPresets.frozenForest.sector
	local shores = SectorPresets.ruinousShores.sector
	for _, sector in { zero, forest, shores } do
		sector.save = sector.save or {}
		sector.info.hasCore, sector.info.waves, sector.info.attack = true, sector == forest, false
	end
	SectorPresets.frozenForest:quietUnlock()
	SectorPresets.ruinousShores:quietUnlock()
	forest.info.destination = zero
	forest.info.export:put(Items.copper, { mean = 1 })
	return zero
end

-- Whether nothing of a scene is late. Not Scene.settled: planets go on turning, so some piece of one waits for its light in nearly every frame of
-- a map that has stood for longer than some two seconds.
local function caughtUp(scene: any): boolean
	for _, body in scene.bodies do
		if not body.ready or body.late then
			return false
		end
	end
	for _, picture in scene.pictures do
		if picture.next ~= nil or picture.rough or picture.finer then
			return false
		end
	end
	return scene.surface:settled()
end

function count.open(it: any, width: number, height: number, of: string?): Map
	Core.settings:put("campaignselect", true)
	Core.settings:put("atmosphere", true)
	local dialog = Vars.ui.planet
	dialog:show()
	for _ = 1, 3 do
		it.settle()
	end
	local zero = campaign(of)
	local state = dialog.state
	state.planet = zero.planet
	zero.planet:lookAt(zero, state.camPos)
	state.zoom, state.uiAlpha, state.otherCamPos, state.otherCamAlpha = 1, 1, nil, 0
	dialog.selected, dialog.hoveredField = zero, nil

	local world = host.new()
	world.services.AssetService = service()
	local run = host.run
	function host.run(path: string, source: string, environment: { [string]: any }): any
		for _, name in LIGHT do
			environment[name] = (standins :: any)[name]
		end
		environment.Instance = instances()
		environment.Content = {
			fromObject = function(object: any): any
				return object
			end,
			fromUri = function(uri: string): any
				return uri
			end,
		}
		return run(path, source, environment)
	end
	local assets = world.load("roblox/client/render/Assets").new()
	-- Every image is there, as in a place that has upstream's.
	assets.assets = setmetatable({}, {
		__index = function(_all: any, name: string): any
			return { image = `rbxasset://{name}`, width = 64, height = 64 }
		end,
	})
	local backend = world.load("roblox/client/render/ScreenBackend").new(assets, instances().new("Folder"))
	-- A mesh is made while frames go by.
	local waiting: { thread } = {}
	local scene = world.load("roblox/client/render/Scene").new(assets, function()
		if coroutine.isyieldable() then
			table.insert(waiting, coroutine.running())
			coroutine.yield()
		end
	end)
	local frame = world.load("roblox/client/render/SpriteFrame").new(backend, {
		find = HostFonts.find,
		cell = 100,
		scenes = scene,
	})
	host.run = run
	if count.times then
		local Scene, surface = getmetatable(scene), getmetatable(scene.surface)
		for _, name in { "begin", "marks", "grid", "finish" } do
			timed(surface.__index, name, `Surface.{name}`)
		end
		timed(Scene.__index, "step", "Scene")
		timed(world.load("roblox/client/render/Air"), "write", "Air.write")
		timed(getmetatable(frame).__index, "show", "SpriteFrame")
		for _, name in { "renderSectors", "renderOverProjections", "renderProjections" } do
			dialog[name] = dialog[name]
			timed(dialog, name, `PlanetDialog.{name}`)
		end
		timed(dialog.planets, "render", "PlanetRenderer.render")
	end

	local list = DrawList.new()
	local mouseX, mouseY = width / 2 + 40, height / 2 + 30
	local frames = 0
	local function draw(kind: Kind)
		local start = os.clock()
		for _, thread in waiting do
			waiting = {}
			local ok, err = coroutine.resume(thread)
			if not ok then
				error(err, 0)
			end
		end
		frames += 1
		Time.time += 1
		Time.globalTime += 1
		Vars.universe.secondsField += 1 / 60
		for _, planet in Vars.content:planets() do
			planet:getWorldPosition(planet.position)
		end
		local before, graphics, input = Core.batch, Core.graphics, Core.input
		if kind == "turned" then
			-- PlanetDialog's own way with a drag of 6 and 1 pixels, there and back.
			local cx, cy = if frames % 80 < 40 then 6 else -6, if frames % 40 < 20 then 1 else -1
			local pos = state.camPos
			local up = pos:angle(Vec3.Y)
			pos:rotate(state.camUp, cx / 9 * (1 - math.abs(up - 90) / 90))
			pos:rotate(Tmp.v31:set(state.camUp):rotate(state.camDir, 90), Mathf.clamp(up + cy / 10, 1, 179) - up)
			mouseX, mouseY = mouseX + cx, mouseY + cy
		elseif kind == "zoomed" then
			state.zoom = 1 + 0.35 * math.sin(frames / 15)
		end
		Core.graphics = setmetatable({
			getWidth = function(): number
				return width
			end,
			getHeight = function(): number
				return height
			end,
		}, { __index = graphics })
		Core.input = setmetatable({
			mouseX = function(): number
				return mouseX
			end,
			mouseY = function(): number
				return mouseY
			end,
		}, { __index = input })
		Core.batch = list
		dialog.hoveredField =
			state.planet:getSector(dialog.planets.cam:getMouseRay(), dialog.planets.outlineRad * state.planet.radius)
		local began = os.clock()
		count.making += began - start
		list:begin()
		-- As roblox/client/init.client has it.
		PlanetRenderer.marks, PlanetDialog.stands = count.marks, 15
		dialog.planets:render(state)
		list:finish()
		local drawn = os.clock()
		Core.batch, Core.graphics, Core.input = before, graphics, input
		frame:show(list, 0, 0, width, height)
		PlanetRenderer.marks, PlanetDialog.stands = false, 0
		count.drawing += drawn - began
		count.showing += os.clock() - drawn
		scene:next()
	end
	return {
		scene = scene,
		draw = draw,
		rest = function(): number
			local turns = 0
			repeat
				draw("standing")
				turns += 1
			until (turns > 60 and caughtUp(scene) and #waiting == 0) or turns > 1000
			return turns
		end,
		-- Before all else: the first frames of the map.
		opening = function(much: number): { First }
			local out = {}
			for n = 1, much do
				table.clear(told)
				count.making, count.drawing, count.showing = 0, 0, 0
				draw("standing")
				local all = 0
				for _, times in told do
					all += times
				end
				out[n] = {
					made = count.making,
					drawn = count.drawing,
					shown = count.showing,
					told = all,
					by = table.clone(told),
				}
			end
			return out
		end,
		frames = function(kind: Kind, much: number): Told
			local by: { [string]: number } = {}
			local sum, heard, most = 0, 0, 0
			local vertices, mostVertices, heavy, quiet = 0, 0, 0, 0
			for _ = 1, much do
				table.clear(told)
				table.clear(objects)
				draw(kind)
				local all = 0
				for name, n in told do
					by[name] = (by[name] or 0) + n / much
					all += n
				end
				for _ in objects do
					heard += 1
				end
				sum += all
				most = math.max(most, all)
				local now = touched()
				vertices += now
				mostVertices = math.max(mostVertices, now)
				heavy += if now > count.FEW then 1 else 0
				quiet += if now == 0 then 1 else 0
			end
			return {
				told = sum / much,
				objects = heard / much,
				most = most,
				by = by,
				vertices = vertices / much,
				mostVertices = mostVertices,
				heavy = heavy / much * 100,
				quiet = quiet / much * 100,
			}
		end,
	}
end

return count
