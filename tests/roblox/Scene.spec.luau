--!strict
-- Rodustry: original file (GPL-3.0).
-- The planets on Roblox (roblox/client/render/Scene): the port's own PlanetRenderer draws the solar system, and meshes.luau
-- holds the meshes made of it. Serpulo and Erekir have small meshes here, as their own take a second to make.
local assert = require("../assert")
local Assets = require("../../roblox/client/render/Assets")
local backend = require("./backend")
local Camera3D: any = require("../../src/core/arc/graphics/g3d/Camera3D")
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core: any = require("../../src/core/arc/Core")
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local DrawList = require("../../src/view/DrawList")
local Eye = require("../../roblox/client/render/Eye")
local FrameBuffer = require("../../src/core/arc/graphics/gl/FrameBuffer")
local Gl = require("../../src/core/arc/graphics/Gl")
local HexMesh = require("../../src/core/graphics/g3d/HexMesh") :: any
local host = require("./host")
local keep = require("../keep")
local maptiles = require("../maptiles")
local MeshBuilder = require("../../src/core/graphics/g3d/MeshBuilder")
local meshes = require("./meshes")
local PlanetGrid = require("../../src/core/graphics/g3d/PlanetGrid")
local PlanetParams = require("../../src/core/graphics/g3d/PlanetParams") :: any
local PlanetRenderer = require("../../src/core/graphics/g3d/PlanetRenderer") :: any
local Planets: any = require("../../src/core/content/Planets")
local roblox: any = require("@lune/roblox")
local Settings = require("../../src/core/arc/Settings") :: any
local Shaders = require("../../src/core/graphics/Shaders") :: any
local Sprites = require("../../src/view/Sprites")
local Time: any = require("../../src/core/arc/util/Time")
local Universe: any = require("../../src/core/game/Universe")
local Vars: any = require("../../src/core/Vars")
local Vec3: any = require("../../src/core/arc/math/geom/Vec3")

local WIDTH, HEIGHT = 1280, 720
local STUDS = 4

type Setup = {
	scene: any,
	service: any,
	world: any,
	assets: any,
	list: any,
	params: any,
	-- How many times the scene let a frame go by.
	paused: number,
	-- Draws a frame, and gives it to the scene: what it shows.
	frame: () -> any,
}

-- Runs a test with the planets loaded, which it puts back.
local function planets(test: (set: any) -> ()): () -> ()
	return function()
		maptiles.withContent()
		Core.settings = Settings.new()
		Core.settings:put("atmosphere", true)
		Core.atlas = Sprites.atlas()
		Vars.universe = Universe.new()
		local shaders = table.clone(Shaders)
		Shaders.init()
		Core.graphics = {
			getWidth = function(): number
				return WIDTH
			end,
			getHeight = function(): number
				return HEIGHT
			end,
		}
		Core.input = {
			mouseX = function(): number
				return WIDTH / 2
			end,
			mouseY = function(): number
				return HEIGHT / 2
			end,
		}
		local list = DrawList.new()
		Core.batch = list
		local before: { [any]: { fields: any, position: any } } = {}
		for _, planet in Vars.content:planets() do
			before[planet] = { fields = table.clone(planet), position = planet.position:cpy() }
		end
		Vars.headless = false
		for _, planet in Vars.content:planets() do
			if planet == Planets.serpulo or planet == Planets.erekir then
				planet.meshLoader = function(): any
					return HexMesh.new(planet, 4)
				end
			end
			planet:load()
			planet:getWorldPosition(planet.position)
		end
		local world = host.new()
		local service = meshes.service(world.contents)
		world.services.AssetService = service
		local assets = Assets.new()
		local params = PlanetParams.new()
		params.planet, params.drawUi, params.drawSkybox = Planets.serpulo, true, true
		local renderer = PlanetRenderer.new()
		Vars.renderer = { planets = renderer }
		local set: any = { service = service, world = world, assets = assets, list = list, params = params, paused = 0 }
		set.scene = world.load("roblox/client/render/Scene").new(assets, function()
			set.paused += 1
		end)
		function set.frame(): any
			list:begin()
			renderer:render(params)
			list:finish()
			local shown = nil
			for i = 0, list.count - 1 do
				if list:kind(i) == list.CALL then
					shown = set.scene:step(list:source(i), 0, 0, WIDTH, HEIGHT) or shown
				end
			end
			return shown
		end
		local ok, err = pcall(test, set)
		for name, shader in shaders do
			Shaders[name] = shader
		end
		for planet, was in before do
			for field in table.clone(planet) do
				planet[field] = was.fields[field]
			end
			planet.position:set(was.position)
		end
		if not ok then
			error(err, 0)
		end
	end
end

-- The parts of the bodies that show, and the mesh of each.
local function bodies(set: any): { { part: any, mesh: any } }
	local out = {}
	for _, part in set.scene.frame:GetDescendants() do
		local mesh = set.service.meshOf[part]
		if mesh ~= nil then
			table.insert(out, { part = part, mesh = mesh })
		end
	end
	return out
end

local function at(part: any): any
	return part.CFrame.Position / STUDS
end

-- The meshes that show where a planet is.
local function of(set: any, planet: any): { any }
	local out, p = {}, planet.position
	for _, body in bodies(set) do
		if (at(body.part) - roblox.Vector3.new(p.x, p.y, p.z)).Magnitude < 1e-3 then
			table.insert(out, body.mesh)
		end
	end
	return out
end

local function count(t: any): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

return keep({ Core, Vars, Time }, {
	["each planet is a mesh where it is, and the camera sees it as upstream's does"] = planets(function(set)
		local shown = set.frame()
		assert.equal(shown.frame, set.scene.frame)
		assert.truthy(#of(set, Planets.serpulo) >= 1)
		for _, body in bodies(set) do
			assert.truthy(body.part.Anchored and not body.part.CanCollide and not body.part.CanQuery)
		end
		-- Where a corner of a mesh is on the screen, by the ViewportFrame's camera and by upstream's.
		local cam = Camera3D.new()
		cam.fov, cam.far = 60, 150
		cam:resize(WIDTH, HEIGHT)
		cam.up:set(0, 1, 0)
		cam.position:set(Planets.serpulo.position):add(set.params.camPos)
		cam:lookAt(Planets.serpulo.position)
		cam:update()
		local camera, seen = set.scene.camera, 0
		local tall = math.tan(math.rad(camera.FieldOfView) / 2)
		for _, body in bodies(set) do
			for i = 1, #body.mesh.vertices, 5 do
				local point = body.part.CFrame * body.mesh.vertices[i]
				local inside = camera.CFrame:PointToObjectSpace(point)
				local x, y, w = Eye.project(cam.combined.val, point.X / STUDS, point.Y / STUDS, point.Z / STUDS)
				assert.near(w * STUDS, -inside.Z, 0.01)
				if w > 0.5 then
					seen += 1
					assert.near(inside.X / -inside.Z / tall * HEIGHT / WIDTH, x, 0.002)
					assert.near(inside.Y / -inside.Z / tall, y, 0.002)
				end
			end
		end
		assert.truthy(seen > 50)
	end),

	["each part is in a character of its own, so that one that moves leaves the others as they are"] = planets(
		function(set)
			set.assets:add({ ["cubemaps/stars/top.png"] = { image = "rbxassetid://1", width = 1024, height = 1024 } })
			set.frame()
			local seen = 0
			for _, part in set.scene.frame:GetDescendants() do
				if part:IsA("BasePart") then
					seen += 1
					assert.equal(part.Parent.ClassName, "Model")
					assert.equal(part.Parent.Parent, set.scene.frame)
					assert.truthy(part.Parent:FindFirstChildOfClass("Humanoid") ~= nil)
					assert.equal(#part.Parent:GetChildren(), 2)
				end
			end
			assert.truthy(seen > 2, `{seen} parts`)
		end
	),

	["a planet that turns a little keeps its colors, and one that turned further is lit anew"] = planets(function(set)
		local function lit(): number
			local n = 0
			for mesh in set.service.meshes do
				n += mesh.set
			end
			return n
		end
		for _ = 1, 40 do
			set.frame()
		end
		local rest, turned = lit(), Planets.serpulo.rotateTime / 360
		-- A third of a degree.
		Vars.universe.secondsField = turned / 3
		for _ = 1, 40 do
			set.frame()
		end
		assert.equal(lit(), rest)
		Vars.universe.secondsField = turned * 30
		for _ = 1, 40 do
			set.frame()
		end
		assert.truthy(lit() > rest + 20, `{lit() - rest} tiles were lit anew`)
		rest = lit()
		set.frame()
		assert.equal(lit(), rest)
	end),

	["a mesh faces out, and has its two specks that keep it around its middle"] = planets(function(set)
		set.frame()
		local mesh = of(set, Planets.serpulo)[1]
		local least, most = roblox.Vector3.one * math.huge, roblox.Vector3.one * -math.huge
		local clear = 0
		for face, corners in mesh.faces do
			local a, b, c = mesh.vertices[corners[1]], mesh.vertices[corners[2]], mesh.vertices[corners[3]]
			for _, v in { a, b, c } do
				least, most = least:Min(v), most:Max(v)
			end
			if mesh.alphas[mesh.of[face][1]] == 0 then
				clear += 1
			else
				local out = (b - a):Cross(c - a)
				assert.truthy(out:Dot(a + b + c) > -1e-3, `face {face} is turned in`)
			end
		end
		assert.equal(clear, 2)
		assert.truthy((least + most).Magnitude < 1e-3)
	end),

	["a body shows once all of its mesh is there, and it is made while frames go by"] = planets(function(set)
		local waiting: { thread } = {}
		set.scene.pause = function()
			table.insert(waiting, coroutine.running())
			coroutine.yield()
		end
		set.frame()
		local first = #bodies(set)
		assert.truthy(#waiting > 0)
		local rounds = 0
		while #waiting > 0 do
			rounds += 1
			local now = waiting
			waiting = {}
			for _, thread in now do
				assert.truthy(coroutine.resume(thread))
			end
			set.frame()
		end
		assert.truthy(rounds > 1 and #bodies(set) > first, `{rounds} rounds, {first} bodies, then {#bodies(set)}`)
		-- Then nothing is made again.
		local made = count(set.service.meshes)
		set.frame()
		assert.equal(count(set.service.meshes), made)
	end),

	["a mesh there is no memory for is told, and the rest shows"] = planets(function(set)
		set.service.room = 1
		set.frame()
		assert.truthy(#set.world.warnings > 0)
		assert.truthy(string.find(set.world.warnings[1], "no memory for a mesh", 1, true) ~= nil)
		assert.truthy(#bodies(set) <= 1)
		local told = #set.world.warnings
		assert.truthy(set.frame() ~= nil)
		assert.equal(#set.world.warnings, told)
	end),

	["the light follows, some tiles a frame, and rests when nothing moves"] = planets(function(set)
		local function lit(): number
			local n = 0
			for mesh in set.service.meshes do
				n += mesh.set
			end
			return n
		end
		for _ = 1, 40 do
			set.frame()
		end
		local rest = lit()
		set.frame()
		assert.equal(lit(), rest)
		-- The sun is another color.
		Planets.sun.lightColor = Color.new(0.7, 0.8, 0.9, 1)
		local most, last = 0, rest
		for _ = 1, 40 do
			set.frame()
			most, last = math.max(most, lit() - last), lit()
		end
		assert.truthy(last - rest > 1500, `{last - rest} tiles were lit anew`)
		assert.truthy(most <= 1500, `{most} tiles in a frame`)
		set.frame()
		assert.equal(lit(), last)
	end),

	["the planets take a third of the memory that a client has, and what isn't shown takes none"] = planets(
		function(set)
			local service, scene = set.service, set.scene
			for _ = 1, 40 do
				set.frame()
				scene:next()
			end
			local meshed = #bodies(set)
			assert.truthy(meshed >= 3, `{meshed} meshes`)
			for mesh in service.meshes do
				assert.equal(mesh.FixedSize, true)
			end
			-- One that can grow is made at a time.
			assert.truthy(service.most < 15, `{service.most} MB at once`)
			local lit = service.used()
			assert.truthy(lit > 0.5 and lit < 5, `{lit} MB`)

			-- Another dialog is there for two seconds.
			for _ = 1, 119 do
				scene:next()
			end
			assert.equal(service.used(), lit)
			scene:next()
			assert.equal({ service.used(), count(service.meshes), service.count() }, { 0, 0, 0 })
			for _ = 1, 300 do
				scene:next()
			end
			-- And they come again.
			for _ = 1, 40 do
				set.frame()
				scene:next()
			end
			assert.equal({ #bodies(set), service.used() }, { meshed, lit })
			assert.equal(#set.world.warnings, 0)
			-- A picture of them that stays (Background) keeps its meshes.
			for _ = 1, 300 do
				scene:settled()
				scene:next()
			end
			assert.equal(service.used(), lit)
		end
	),

	["an atmosphere is an image around its planet, drawn anew only when it changes"] = planets(function(set)
		local shown
		for _ = 1, 40 do
			shown = set.frame()
		end
		assert.truthy(#shown.airs >= 1)
		local air = shown.airs[1]
		-- Serpulo is in the middle of the screen.
		assert.near(air.x, WIDTH / 2, 1)
		assert.near(air.y, HEIGHT / 2, 1)
		assert.near(air.width, air.height, 1)
		assert.truthy(air.width > 100)
		local writes = air.image.writes
		assert.equal(set.frame().airs[1].image, air.image)
		assert.equal(air.image.writes, writes)
		Core.settings:put("atmosphere", false)
		assert.equal(#set.frame().airs, 0)
	end),

	["sectors side by side that are darkened are one image without a gap"] = planets(function(set)
		local renderer = Vars.renderer.planets
		local dark = Color.new(0, 0, 0, 0.7)
		local hovered = false
		local fills = {
			renderSectors = function(_self: any, planet: any)
				for _, sector in planet.sectors do
					renderer:fill(sector, dark, -0.001)
				end
				if hovered then
					for i = 0, planet.sectors.size - 1, 8 do
						renderer:fill(planet.sectors:get(i), Color.new(1, 0, 0, 0.5), 0.001)
					end
				end
				renderer.batch:flush(Gl.triangles)
			end,
			renderProjections = function() end,
		}
		set.params.renderer = fills
		local shown = set.frame()
		assert.truthy(#shown.airs > 1)
		-- Under the atmosphere, whose light upstream adds to them, and no shape of its own is left on the screen.
		local filled, airs = shown.airs[1], {}
		set.params.renderer = nil
		for _, air in set.frame().airs do
			airs[air.image] = true
		end
		set.params.renderer = fills
		assert.equal(airs[filled.image], nil)
		for n = 2, #shown.airs do
			assert.equal(airs[shown.airs[n].image], true)
		end
		shown = set.frame()
		filled = shown.airs[1]
		local function left(list: any): number
			local count_ = 0
			for i = 0, list.count - 1 do
				local color = if list:kind(i) == list.QUAD then select(3, list:corner(i, 0)) else nil
				count_ += if color == 0xb2000000 or color == 0x7e0000ff then 1 else 0
			end
			return count_
		end
		assert.equal(left(shown.list), 0)
		local size = filled.image.Size
		local function alpha(x: number, y: number): number
			return buffer.readu8(filled.image.data, (y * size.X + x) * 4 + 3)
		end
		-- The planet's middle is the screen's, and all but its rim is dark alike.
		local coarse = filled.width / size.X
		local middleX = (WIDTH / 2 - filled.x + filled.width / 2) / coarse
		local middleY = (filled.y + filled.height / 2 - HEIGHT / 2) / coarse
		local radius = middleX * 0.8
		local seen = 0
		for y = 0, size.Y - 1 do
			for x = 0, size.X - 1 do
				if (x + 0.5 - middleX) ^ 2 + (y + 0.5 - middleY) ^ 2 < radius * radius then
					seen += 1
					assert.equal(alpha(x, y), 179, `{x} {y}`)
				end
			end
		end
		assert.truthy(seen > 10000)
		-- Another color over some of them.
		hovered = true
		shown = set.frame()
		assert.equal(left(shown.list), 0)
		filled = shown.airs[1]
		local red = 0
		for i = 0, buffer.len(filled.image.data) - 4, 4 do
			red += if buffer.readu8(filled.image.data, i) > 0 then 1 else 0
		end
		assert.truthy(red > 200 and red < seen / 4, `{red} of {seen}`)
	end),

	["a map that is turned or zoomed has plain lines and sectors half as sharp, and is as ever once it stands"] = planets(
		function(set)
			local renderer = Vars.renderer.planets
			set.params.renderer = {
				renderSectors = function(_self: any, planet: any)
					for _, sector in planet.sectors do
						renderer:fill(sector, Color.new(0, 0, 0, 0.7), -0.001)
					end
					renderer.batch:flush(Gl.triangles)
				end,
				renderProjections = function() end,
			}
			-- How many lines run from one color to another, how many there are, and how many of the screen's pixels one of the sectors' covers.
			local function look(): (number, number, number)
				local shown = set.frame()
				local runs, lines = 0, 0
				for i = 0, shown.list.count - 1 do
					if shown.list:kind(i) == shown.list.QUAD then
						lines += 1
						local first, last = select(3, shown.list:corner(i, 0)), select(3, shown.list:corner(i, 2))
						runs += if first ~= last then 1 else 0
					end
				end
				return runs, lines, shown.airs[1].width / shown.airs[1].image.Size.X
			end
			for _ = 1, 40 do
				set.frame()
			end
			local runs, lines, coarse = look()
			assert.truthy(runs > 50 and lines > 50, `{runs} of {lines}`)
			assert.equal({ coarse, set.scene:settled() }, { 1, true })
			local position = set.params.camPos
			for name, move in
				{
					turned = function()
						position:rotate(Vec3.Y, 2)
					end,
					zoomed = function()
						set.params.zoom *= 1.02
					end,
				}
			do
				move()
				local some, all, wide = look()
				assert.equal({ some, wide }, { 0, 2 }, name)
				assert.truthy(all > 50, name)
				assert.equal(set.scene:settled(), false, name)
				for _ = 1, 40 do
					set.frame()
				end
				some, all, wide = look()
				assert.truthy(some > 50, name)
				assert.equal({ wide, set.scene:settled() }, { 1, true }, name)
			end
		end
	),

	["a new atmosphere is there at once, roughly, and is drawn as it is in the frames after"] = planets(function(set)
		local image = set.frame().airs[1].image
		-- How many of its squares of 4 by 4 pixels aren't of one color.
		local function mixed(): number
			local size, count_ = image.Size.X, 0
			for y = 0, size - 4, 4 do
				for x = 0, size - 4, 4 do
					local color = buffer.readu32(image.data, (y * size + x) * 4)
					for n = 1, 15 do
						if buffer.readu32(image.data, ((y + n // 4) * size + x + n % 4) * 4) ~= color then
							count_ += 1
							break
						end
					end
				end
			end
			return count_
		end
		local some = 0
		for at = 0, buffer.len(image.data) - 4, 4 do
			some += if buffer.readu32(image.data, at) ~= 0 then 1 else 0
		end
		assert.truthy(some > 1000, tostring(some))
		assert.equal(mixed(), 0)
		assert.equal(set.scene:settled(), false)
		for _ = 1, 40 do
			set.frame()
		end
		assert.truthy(mixed() > 50, tostring(mixed()))
		assert.equal(set.scene:settled(), true)
	end),

	["what is down from a filled sector is hidden by it: a color below, and the sides of a sector"] = planets(
		function(set)
			local renderer, serpulo = Vars.renderer.planets, Planets.serpulo
			local red, green, dark = Color.new(1, 0, 0, 0.5), Color.new(0, 1, 0, 0.5), Color.new(0, 0, 0, 0.7)
			local middle = nil
			for _, sector in serpulo.sectors do
				if middle == nil or sector.tile.v.z > middle.tile.v.z then
					middle = sector
				end
			end
			local open = false
			-- PlanetDialog.renderSectors', of a sector that is locked, or not, with the mouse on it.
			set.params.renderer = {
				renderSectors = function(_self: any, planet: any)
					for _, sector in planet.sectors do
						if sector ~= middle or not open then
							renderer:fill(sector, dark, -0.001)
						end
					end
					if not open then
						renderer:fill(middle, dark, -0.003)
						renderer:fill(middle, red, -0.003)
					end
					renderer:drawBorders(middle, green, 1)
					renderer.batch:flush(Gl.triangles)
				end,
				renderProjections = function() end,
			}
			serpulo:lookAt(middle, set.params.camPos)
			-- From the side, or a sector's own are seen from their edges.
			set.params.camPos:rotate(Vec3.new(0, 1, 0), 40)
			local function look(): (number, number)
				local shown = set.frame()
				local sides, reds = 0, 0
				for i = 0, shown.list.count - 1 do
					local color = if shown.list:kind(i) == shown.list.QUAD
						then select(3, shown.list:corner(i, 0))
						else 0
					sides += if bit32.band(color, 0xffffff) == 0x00ff00 then 1 else 0
				end
				local data = shown.airs[1].image.data
				for i = 0, buffer.len(data) - 4, 4 do
					reds += if buffer.readu8(data, i) > 0 or buffer.readu8(data, i + 3) > 179 then 1 else 0
				end
				return sides, reds
			end
			local sides, reds = look()
			assert.equal({ sides, reds }, { 0, 0 })
			-- With nothing over it, those that face the camera from its far end are seen, and not those before it.
			open = true
			sides = look()
			local corners = #middle.tile.corners
			assert.truthy(sides >= 2 and sides <= corners * 2 - 2, `{sides} for {corners}`)
		end
	),

	["a sector's icon is over the planet, on the side that is seen"] = planets(function(set)
		local renderer, serpulo = Vars.renderer.planets, Planets.serpulo
		local near, far = nil, nil
		for _, sector in serpulo.sectors do
			local tile = sector.tile.v
			if near == nil or tile.z > near.tile.v.z then
				near = sector
			end
			if far == nil or tile.z < far.tile.v.z then
				far = sector
			end
		end
		local icon = Core.atlas:find("router")
		-- PlanetDialog.renderProjections': once the glow is over the planets.
		set.params.renderer = {
			renderSectors = function() end,
			renderProjections = function()
				for _, sector in { near, far } do
					renderer:drawPlane(sector, function()
						Draw.rect(icon, 0, 0, 16, 16)
					end)
				end
			end,
		}
		serpulo:lookAt(near, set.params.camPos)
		local list, found = set.frame().list, {}
		for i = 0, list.count - 1 do
			if list:kind(i) == list.SPRITE and list:source(i) == icon.texture then
				table.insert(found, i)
			end
		end
		assert.equal(#found, 1)
		local x, y, width, height = list:rect(found[1])
		assert.near(x, WIDTH / 2, 1)
		assert.near(y, HEIGHT / 2, 1)
		assert.truthy(width > 10 and height > 10, `{width} by {height}`)
	end),

	["the sky is around the camera, as each side's image says"] = planets(function(set)
		local function sides(): { any }
			local out = {}
			for _, part in set.scene.frame:GetDescendants() do
				if part.ClassName == "Part" then
					table.insert(out, part)
				end
			end
			return out
		end
		set.frame()
		assert.equal(#sides(), 0)
		assert.equal(set.scene.frame.BackgroundTransparency, 0)
		local pack: any = {}
		for i, side in { "right", "left", "top", "bottom", "front", "back" } do
			pack[`cubemaps/stars/{side}.png`] = { image = `rbxassetid://{i}`, width = 1024, height = 1024 }
		end
		set.assets:add(pack)
		set.frame()
		local all = sides()
		assert.equal(#all, 6)
		local camera = set.scene.camera.CFrame.Position
		for _, part in all do
			local decal = part:FindFirstChildOfClass("Decal")
			assert.equal(decal.Face, roblox.Enum.NormalId.Front)
			-- Its front looks at the camera, from within the camera's reach of the largest part.
			local to = camera - part.CFrame.Position
			assert.near(to.Unit:Dot(part.CFrame.LookVector), 1, 1e-4)
			assert.near(to.Magnitude * 2, part.Size.X, 0.01)
		end
		set.params.drawSkybox = false
		set.frame()
		assert.equal(#sides(), 0)
		assert.equal(set.scene.frame.BackgroundTransparency, 1)
	end),

	["what isn't drawn goes, and its mesh with the game's"] = planets(function(set)
		set.frame()
		local mesh = of(set, Planets.serpulo)[1]
		-- Its mesh stays for when it is seen again.
		local visible = Planets.serpulo.visible
		Planets.serpulo.visible = false
		set.frame()
		assert.equal(#of(set, Planets.serpulo), 0)
		assert.equal(set.service.meshes[mesh], true)
		Planets.serpulo.visible = visible
		set.frame()
		assert.equal(of(set, Planets.serpulo)[1], mesh)
		-- The game makes another, and lets go of the old one.
		Planets.serpulo.mesh:dispose()
		Planets.serpulo.mesh = HexMesh.new(Planets.serpulo, 2)
		set.frame()
		assert.equal(set.service.meshes[mesh], nil)
		assert.truthy(#of(set, Planets.serpulo) >= 1 and of(set, Planets.serpulo)[1] ~= mesh)
		set.scene:destroy()
		assert.equal(count(set.service.meshes), 0)
		assert.equal(set.service.count(), 0)
	end),

	["the screen shows them over what was drawn before, and what comes later over them"] = planets(function(set)
		local shownBy = backend()
		local sprites = set.world.load("roblox/client/render/SpriteFrame").new(shownBy, { scenes = set.scene })
		local renderer = Vars.renderer.planets
		local list = set.list
		for _ = 1, 3 do
			list:begin()
			Draw.proj(0, 0, WIDTH, HEIGHT)
			Draw.rect(Core.atlas:find("router"), 100, 100, 32, 32)
			renderer:render(set.params)
			Draw.rect(Core.atlas:find("duo"), 640, 360, 32, 32)
			list:finish()
			sprites:show(list, 0, 0, WIDTH, HEIGHT)
		end
		local below, frame, airs, flat, above = nil, nil, 0, 0, nil
		for _, sprite in shownBy.visible() do
			if sprite.look.scene ~= nil then
				assert.equal(frame, nil)
				frame = sprite
			elseif sprite.look.object ~= nil then
				airs += 1
			elseif sprite.look.image == "router" then
				below = sprite
			elseif sprite.look.image == "duo" then
				above = sprite
			else
				flat += 1
				assert.truthy(sprite.level > frame.level)
				assert.truthy(sprite.level < math.huge)
			end
		end
		assert.equal(frame.look.scene, set.scene.frame)
		assert.equal({ frame.x, frame.y, frame.width, frame.height }, { WIDTH / 2, HEIGHT / 2, WIDTH, HEIGHT })
		assert.truthy(airs >= 1 and flat > 50, `{airs} airs, {flat} lines`)
		assert.truthy(below.level < frame.level and above.level > frame.level)
	end),

	["the loading screen's planet is lines in its viewport"] = planets(function(set)
		local mesh = MeshBuilder.buildPlanetGrid(PlanetGrid.create(2), Color.scarlet, 1)
		local shownBy = backend()
		local sprites = set.world.load("roblox/client/render/SpriteFrame").new(shownBy, { scenes = set.scene })
		-- LoadRenderer's drawPlanet.
		local cam = Camera3D.new()
		cam.position:set(2, 0, 2)
		cam:resize(300, 300)
		cam:lookAt(Vec3.new(0, 0, 0))
		cam.fov = 42
		cam:update()
		local list = set.list
		list:begin()
		Draw.proj(0, 0, WIDTH, HEIGHT)
		Gl.viewport(100, 200, 300, 300)
		Shaders.mesh:bind()
		Shaders.mesh:setUniformMatrix4("u_proj", cam.combined.val)
		mesh:render(Shaders.mesh, Gl.lines)
		Gl.viewport(0, 0, WIDTH, HEIGHT)
		list:finish()
		sprites:show(list, 0, 0, WIDTH, HEIGHT)
		local all = shownBy.visible()
		assert.equal(#all, mesh:getNumVertices() / 2)
		-- As large as a ball of 1 is from there: its edge is at the sine, not the tangent.
		local reach = 150 * math.tan(math.asin(1 / math.sqrt(8))) / math.tan(math.rad(21))
		local farthest = 0
		for _, line in all do
			local x, y = line.x - 250, line.y - 350
			farthest = math.max(farthest, math.sqrt(x * x + y * y))
			assert.near(math.min(line.width, line.height), 1, 1e-3)
		end
		assert.truthy(farthest < reach + 1 and farthest > reach * 0.93, `{farthest} of {reach}`)
	end),

	["a planet behind a map stands where its buffer's picture is, and comes along by itself"] = planets(function(set)
		local renderer = Vars.renderer.planets
		local own: any = nil
		local waiting: { thread } = {}
		local background = set.world.load("roblox/client/render/Background").new(set.assets, function(): any
			return own
		end, function()
			table.insert(waiting, coroutine.running())
			coroutine.yield()
		end)
		local shownBy = backend()
		local sprites = set.world.load("roblox/client/render/SpriteFrame").new(shownBy, {
			images = set.world.load("roblox/client/render/Images").new(function(): any
				return nil
			end, function(): (number, number)
				return WIDTH, HEIGHT
			end),
			background = background,
		})
		set.params.viewW, set.params.viewH, set.params.drawUi = WIDTH, WIDTH, false
		-- Another planet with an atmosphere, over it.
		Planets.erekir.position:set(Planets.serpulo.position):add(0, 2, 0)
		local list = set.list
		-- Renderer.drawBackground's: the planet is drawn into it once.
		local function frame(): any
			list:begin()
			Draw.proj(0, 0, 400, 200)
			if own == nil then
				own = FrameBuffer.new(WIDTH, WIDTH)
				own:begin(Color.clear)
				renderer:render(set.params)
				own:end_()
			end
			Draw.proj(0, 0, 400, 200)
			Draw.rect(Draw.wrap(own:getTexture()), 200, 100, 400, -400)
			list:finish()
			sprites:show(list, 0, 0, 400, 200)
			local visible = shownBy.visible()
			assert.equal(#visible, 1)
			return visible[1]
		end
		local sprite = frame()
		assert.equal(sprite.look.scene, background.holder)
		assert.equal({ sprite.x, sprite.y, sprite.width, sprite.height }, { 200, 100, 400, 400 })
		local function count_(): number
			local n = 0
			for _, child in background.scene.frame:GetDescendants() do
				n += if set.service.meshOf[child] ~= nil then 1 else 0
			end
			return n
		end
		local first, frames = count_(), 0
		while #waiting > 0 or not background.scene:settled() do
			local now = waiting
			waiting = {}
			for _, thread in now do
				assert.truthy(coroutine.resume(thread))
			end
			frame()
			frames += 1
			assert.truthy(frames < 200, "it never ends")
		end
		assert.truthy(count_() > first, `{first} meshes, then {count_()}`)
		-- The planet is in the middle, and so is its air.
		local labels = {}
		for _, child in background.holder:GetChildren() do
			if child:IsA("ImageLabel") then
				table.insert(labels, child)
			end
		end
		table.sort(labels, function(a, b): boolean
			return a.Position.Y.Scale > b.Position.Y.Scale
		end)
		assert.equal(#labels, 2)
		assert.truthy(labels[2].Position.Y.Scale + labels[2].Size.Y.Scale / 2 < 0.4)
		local label = labels[1]
		assert.near(label.Position.X.Scale + label.Size.X.Scale / 2, 0.5, 1e-3)
		assert.near(label.Position.Y.Scale + label.Size.Y.Scale / 2, 0.5, 1e-3)
		assert.near(label.Size.X.Scale, label.Size.Y.Scale, 1e-3)
		-- Then it rests.
		local steps = background.scene.count
		frame()
		assert.equal(background.scene.count, steps)
		-- New images of the sky wake it.
		set.assets:add({ ["cubemaps/stars/top.png"] = { image = "rbxassetid://1", width = 1024, height = 1024 } })
		frame()
		assert.equal(background.scene.count, steps + 1)
		frame()
		assert.equal(background.scene.count, steps + 1)
	end),
})
