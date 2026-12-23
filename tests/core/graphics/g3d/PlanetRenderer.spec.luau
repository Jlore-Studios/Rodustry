--!strict
-- Rodustry: original file (GPL-3.0).
-- PlanetRenderer and all that it draws with (the meshes, Planet's draw methods, Camera3D, VertexBatch3D, PlaneBatch3D,
-- CubemapMesh, Mesh and the planets' Shaders) against Java's, by planetdraws.json (tools/extract/VectorsMapsDraw.java,
-- which says what is in it). Whatever reaches the screen is compared in order: which mesh, to the bit, with what
-- uniforms and what of OpenGL's state. The planets' ruleSetters are here too, which are code as their meshes are.
local assert = require("../../../assert")
local Blending = require("../../../../src/core/arc/graphics/Blending")
local Camera3D = require("../../../../src/core/arc/graphics/g3d/Camera3D")
local Color = require("../../../../src/core/arc/graphics/Color")
local ContentParser = require("../../../../src/core/mod/ContentParser") :: any
local Core: any = require("../../../../src/core/arc/Core")
local Draw: any = require("../../../../src/core/arc/graphics/g2d/Draw")
local DrawList = require("../../../../src/view/DrawList")
local EventType = require("../../../../src/core/game/EventType")
local Events = require("../../../../src/core/arc/Events")
local Fill = require("../../../../src/core/arc/graphics/g2d/Fill")
local Gl = require("../../../../src/core/arc/graphics/Gl")
local HexMesher = require("../../../../src/core/graphics/g3d/HexMesher")
local json = require("../../../../tools/json")
local JsonReader = require("../../../../src/core/arc/util/serialization/JsonReader") :: any
local keep = require("../../../keep")
local maptiles = require("../../../maptiles")
local Mat3D: any = require("../../../../src/core/arc/math/geom/Mat3D")
local MatMesh = require("../../../../src/core/graphics/g3d/MatMesh")
local MeshBuilder = require("../../../../src/core/graphics/g3d/MeshBuilder")
local MultiMesh = require("../../../../src/core/graphics/g3d/MultiMesh")
local NoiseMesh = require("../../../../src/core/graphics/g3d/NoiseMesh")
local PlanetGrid = require("../../../../src/core/graphics/g3d/PlanetGrid")
local PlanetParams = require("../../../../src/core/graphics/g3d/PlanetParams")
local PlanetRenderer = require("../../../../src/core/graphics/g3d/PlanetRenderer")
local Planets = require("../../../../src/core/content/Planets")
local Ray = require("../../../../src/core/arc/math/geom/Ray")
local Rules = require("../../../../src/core/game/Rules")
local Settings = require("../../../../src/core/arc/Settings")
local Shaders = require("../../../../src/core/graphics/Shaders")
local Strings = require("../../../../src/core/arc/util/Strings") :: any
local Texture = require("../../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../../src/core/arc/graphics/g2d/TextureAtlas")
local Throwable = require("../../../../src/core/java/Throwable") :: any
local Time: any = require("../../../../src/core/arc/util/Time")
local Universe = require("../../../../src/core/game/Universe")
local Vars: any = require("../../../../src/core/Vars")
local Vec3 = require("../../../../src/core/arc/math/geom/Vec3")

local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/planetdraws.json"))

local word = buffer.create(4)

local function bits(x: number): number
	buffer.writef32(word, 0, x)
	return buffer.readu32(word, 0)
end

local function float(b: number): number
	buffer.writeu32(word, 0, b)
	return buffer.readf32(word, 0)
end

local function vec(b: { number }): any
	return Vec3.new(float(b[1]), float(b[2]), float(b[3]))
end

local function color(b: { number }): any
	return Color.new(float(b[1]), float(b[2]), float(b[3]), float(b[4]))
end

local function same(got: { number }, want: { number }, what: string)
	if #got ~= #want then
		error(`{what}: {#got} numbers, Java {#want}`, 2)
	end
	for i, x in got do
		if bits(x) ~= want[i] then
			error(`{what}, number {i - 1}: {x}, Java {float(want[i])}`, 2)
		end
	end
end

local function sameVec(got: any, want: { number }, what: string)
	same({ got.x, got.y, got.z }, want, what)
end

-- VectorsMapsDraw.digest, of a buffer's first count numbers: how many, a hash, and the first 16.
local function digest(data: buffer, count: number, size: number): (number, { number })
	local hash, first = 7, {}
	for i = 0, count - 1 do
		local x = if size == 4 then buffer.readu32(data, i * 4) else buffer.readu16(data, i * 2)
		hash = (hash * 31 + x) % 4294967296
		if i < 16 then
			table.insert(first, x)
		end
	end
	return hash, first
end

local function sameBuffer(data: buffer, count: number, size: number, want: any, what: string)
	assert.equal(count, want[1], `{what}: how many numbers`)
	local hash, first = digest(data, count, size)
	for i, x in first do
		if x ~= want[3][i] then
			local shown = if size == 4 then `{float(x)}, Java {float(want[3][i])}` else `{x}, Java {want[3][i]}`
			error(`{what}, number {i - 1}: {shown}`, 2)
		end
	end
	if hash ~= want[2] then
		error(`{what}: the numbers after the first 16 differ`, 2)
	end
end

local CAPS = { [Gl.depthTest] = "depthTest", [Gl.cullFaceCap] = "cullFace", [Gl.blend] = "blend" }

-- What the frame's steps are, held to a scene's events. factors is the blending as it was left.
local function compare(list: any, events: { any }, factors: { number }, what: string): { number }
	local state: any = { depthTest = false, cullFace = false, blend = false, depthMask = true, bloom = false }
	local texture, at = nil, 0
	local function next(): any
		at += 1
		return events[at]
	end
	for i = 0, list.count - 1 do
		assert.equal(list:kind(i), DrawList.CALL, `{what}: step {i} is a call`)
		local step = list:source(i)
		if step.name == "gl" then
			if step.call == "enable" or step.call == "disable" then
				state[CAPS[step.cap]] = step.call == "enable"
			elseif step.call == "depthMask" then
				state.depthMask = step.flag
			elseif step.call == "cullFace" then
				state.culled = step.mode
			elseif step.call == "clear" then
				assert.equal({ "clear", step.mask } :: { any }, next(), `{what}: event {at}`)
			elseif step.call == "blend" then
				local b = step.blending
				state.blend = b ~= Blending.disabled
				factors = { b.src, b.dst, b.srcAlpha, b.dstAlpha }
			elseif step.call == "bindTexture" then
				texture = step.texture.name
			else
				error(`{what}: an unknown step {step.call}`)
			end
		elseif step.name == "bloomBegin" then
			state.bloom = true
		elseif step.name == "bloomEnd" then
			state.bloom = false
			local b = step.bloom
			assert.equal(
				{ "bloom", bits(b.threshold), b.blurPasses, b.blending } :: { any },
				next(),
				`{what}: event {at}`
			)
		elseif step.name == "told" then
			assert.equal(step.event, next(), `{what}: event {at}`)
		elseif step.name == "mesh" then
			local want = next()
			local where = `{what}: event {at} ({step.shader.name})`
			assert.truthy(want ~= nil and want.shader ~= nil, `{where}: a mesh here`)
			assert.equal(
				{ step.shader.name, step.primitive, step.count } :: { any },
				{ want.shader, want.mode, want.count } :: { any },
				where
			)
			assert.equal(step.offset, 0)
			sameBuffer(
				step.vertices,
				step.vertexCount * step.mesh.vertexSize // 4,
				4,
				want.vertices,
				`{where}, vertices`
			)
			assert.equal(step.indices ~= nil, want.indices ~= nil, `{where}: has indices`)
			if want.indices ~= nil then
				sameBuffer(step.indices, step.mesh:getNumIndices(), 2, want.indices, `{where}, indices`)
			end
			local uniforms = step.shader.uniforms
			for name in uniforms do
				assert.truthy(want.uniforms[name] ~= nil, `{where}: Java has no {name}`)
			end
			for name, value in want.uniforms do
				local got = uniforms[name]
				assert.truthy(got ~= nil, `{where}: no {name}`)
				if type(value) == "table" then
					same(got, value, `{where}, {name}`)
				elseif got ~= value and bits(got) ~= value then
					error(`{where}, {name}: {got}, Java {float(value)}, or {value}`)
				end
			end
			state.factors = factors
			assert.equal(state, want.state, `{where}: OpenGL's state`)
			if want.texture ~= nil then
				assert.equal(texture, want.texture, `{where}: the texture`)
			end
		else
			error(`{what}: an unknown step {step.name}`)
		end
	end
	assert.equal(at, #events, `{what}: how many events`)
	return factors
end

-- VectorsMapsDraw.all, up to the scenes: the game's content with the renderer, and all of it back as it was after. Only
-- the scenes need the planets' own meshes, which take a while.
local function setup(run: (planets: { any }, renderer: any) -> (), withMeshes: boolean?)
	maptiles.withContent()
	local mouse = { 0, 0 }
	Core.settings = Settings.new()
	Core.graphics = {
		getWidth = function()
			return 1280
		end,
		getHeight = function()
			return 720
		end,
	}
	Core.input = {
		at = mouse,
		mouseX = function()
			return mouse[1]
		end,
		mouseY = function()
			return mouse[2]
		end,
	}
	local atlas = TextureAtlas.new()
	for _, name in { "white", "error", "plain" } do
		atlas:addRegion(name, Texture.new(name, 32, 32), 0, 0, 32, 32)
	end
	atlas:setErrorRegion("error")
	Core.atlas = atlas
	Core.batch = DrawList.new()
	Vars.universe = Universe.new()

	local colors: { [any]: any } = {}
	for _, block in Vars.content:blocks() do
		local id = block.id
		colors[block] = block.mapColor:cpy()
		block.mapColor:set(
			float(bits(id * 37 % 256 / 255)),
			float(bits(id * 91 % 256 / 255)),
			float(bits(id * 53 % 256 / 255)),
			1 - (id % 4) * 0.125
		)
	end
	local shaders = table.clone(Shaders)
	Shaders.init()
	local planets, before = {}, {}
	for _, planet in Vars.content:planets() do
		table.insert(planets, planet)
		before[planet] = { fields = table.clone(planet), position = planet.position:cpy() }
	end
	-- What drawSelection moves (VectorsMapsDraw.all): the grids are kept, and share their points.
	local points: { [any]: any } = {}
	for size = 0, 3 do
		local grid = PlanetGrid.create(size)
		for _, list in { grid.tiles, grid.corners } do
			for _, point in list do
				points[point.v] = point.v:cpy()
			end
		end
	end

	local ok, message = pcall(function()
		local renderer = PlanetRenderer.new()
		Vars.renderer = { planets = renderer }
		Vars.headless = false
		if withMeshes then
			for _, planet in planets do
				planet:load()
			end
		end
		run(planets, renderer)
	end)

	for block, was in colors do
		block.mapColor:set(was)
	end
	for point, was in points do
		point:set(was)
	end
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
		error(message, 0)
	end
end

local function place(planets: { any }, seconds: number, globalTime: number)
	Vars.universe:setSeconds(float(seconds))
	Time.globalTime = float(globalTime)
	for _, planet in planets do
		planet:getWorldPosition(planet.position)
	end
end

-- Draw.rect(name, x, y, w, h, rotation), with the floats that Java's gives the batch. The port's Draw works in doubles.
local function rect(name: string, x: number, y: number, w: number, h: number, rotation: number)
	local left, bottom = float(bits(x - w / 2)), float(bits(y - h / 2))
	Core.batch:draw(Core.atlas:find(name), left, bottom, w / 2, h / 2, w, h, rotation)
end

-- VectorsMapsDraw.action.
local function act(renderer: any, planet: any, told: any)
	local kind, id, other, fromBits, toBits, xBits, yBits, zBits, points = table.unpack(told)
	local sector = planet.sectors:get(id)
	local a, b = sector.tile.v, planet.sectors:get(other).tile.v
	local from, to = color(fromBits), color(toBits)
	local x, y, z = float(xBits), float(yBits), float(zBits)
	if kind >= 5 and kind <= 9 then
		renderer.batch:flush(Gl.triangles)
	end
	if kind == 0 then
		renderer:drawBorders(sector, from, x)
	elseif kind == 1 then
		renderer:fill(sector, from, z)
	elseif kind == 2 then
		renderer:drawSelection(sector, x)
	elseif kind == 3 then
		renderer:drawSelection(sector, from, y, z)
	elseif kind == 4 then
		renderer:drawSpecialSelection(sector, from, y, z)
	elseif kind == 5 then
		renderer:drawArc(planet, a, b)
	elseif kind == 6 then
		renderer:drawArc(planet, a, b, from, to, x)
	elseif kind == 7 then
		renderer:drawArc(planet, a, b, from, to, x, float(bits(y * 1000)), points)
	elseif kind == 8 then
		renderer:drawArcLine(planet, a, b)
	elseif kind == 9 then
		renderer:drawArcLine(planet, a, b, from, to, x, float(bits(y * 1000)), points, z)
	else
		local f32 = function(v: number): number
			return float(bits(v))
		end
		renderer:drawPlane(sector, function()
			Draw.color(from)
			rect("plain", f32(x * 10), f32(z * 100), 20, 30, f32(x * 360))
			rect("error", f32(z * 10), f32(x * 100), 12, 8, 0)
			Draw.color(to)
			Fill.quad(0, 0, f32(10 * x), 1, 9, 10, -3, f32(8 * x))
			if points > 15 then
				for i = 0, 149 do
					rect("plain", i, x, 1, 1, i)
				end
			end
			Draw.reset()
		end)
	end
end

local function told(...: any)
	Core.batch:call({ name = "told", event = { ... } })
end

local function interface(renderer: any, scene: any): any
	local function acts(name: string, key: string, flush: boolean): (any, any) -> ()
		return function(_, planet)
			told(name, planet.name)
			for _, action in scene[key] do
				act(renderer, planet, action)
			end
			if flush then
				renderer.batch:flush(Gl.triangles)
			end
		end
	end
	return {
		renderSectors = acts("sectors", "sectors", true),
		renderOverProjections = acts("over", "over", true),
		renderProjections = acts("projections", "projections", false),
	}
end

local function sameMesh(got: any, want: any, name: string)
	local attributes = {}
	for _, a in got.attributes do
		table.insert(attributes, { a.alias, a.components, a.type, a.normalized, a.size } :: { any })
	end
	assert.equal(attributes, want.attributes, `{name}: its attributes`)
	assert.equal(
		{ got.vertexSize, got:getNumVertices(), got:getMaxVertices(), got:getMaxIndices() },
		want.sizes,
		`{name}: its sizes`
	)
	sameBuffer(got:getVerticesBuffer().data, got:getVerticesBuffer():limit(), 4, want.vertices, `{name}, vertices`)
	sameBuffer(got:getIndicesBuffer().data, got:getNumIndices(), 2, want.indices, `{name}, indices`)
end

local function mesh(got: any, name: string)
	sameMesh(got, vectors.meshes[name], name)
end

-- What VectorsMapsDraw.describe says of a planet's mesh.
local function described(got: any, want: any, what: string)
	if want.mat ~= nil then
		assert.equal(getmetatable(got), MatMesh, what)
		same(got.mat.val, want.mat, `{what}: its matrix`)
		described(got.mesh, want.of, `{what}, in it`)
	elseif want.all ~= nil then
		assert.equal(getmetatable(got), MultiMesh, what)
		assert.equal(#got.meshes, #want.all, `{what}: how many`)
		for i, one in want.all do
			described(got.meshes[i], one, `{what}, {i - 1}`)
		end
	else
		assert.equal(got.planet, Planets.gier, `{what}: its planet`)
		assert.equal(got.shader.name, want.shader, `{what}: its shader`)
		if want.speed ~= nil then
			same({ got.speed }, { want.speed }, `{what}: its speed`)
		end
		sameMesh(got.mesh, want.mesh, what)
	end
end

-- VectorsMapsDraw.Bumps.
local function bumps(emissive: boolean): any
	local mesher: any = table.clone(HexMesher)
	function mesher.getHeight(_: any, v: any): number
		return float(bits(float(bits(v.x * v.y)) + v.z))
	end
	function mesher.getColor(_: any, v: any, out: any)
		if v.x > 0 then
			out:set(math.abs(v.x), math.abs(v.y), math.abs(v.z), 0.5)
		end
	end
	function mesher.getEmissiveColor(_: any, v: any, out: any)
		if v.y > 0 then
			out:set(math.abs(v.z), 0.25, math.abs(v.x), math.abs(v.y))
		end
	end
	function mesher.isEmissive(_: any): boolean
		return emissive
	end
	function mesher.skip(_: any, v: any): boolean
		return v.z > 0.5
	end
	return mesher
end

-- VectorsMapsDraw.camera, from what it told.
local function camera(from: any): any
	local cam = Camera3D.new()
	cam.fov, cam.near, cam.far = float(from[1]), float(from[2]), float(from[3])
	cam.perspective = from[4]
	cam.position:set(vec(from[5]))
	cam:resize(from[6], from[7])
	cam:lookAt(vec(from[8]))
	cam:update()
	return cam
end

local function sameRay(ray: any, want: { any }, at: number, what: string)
	sameVec(ray.origin, want[at], `{what}: origin`)
	sameVec(ray.direction, want[at + 1], `{what}: direction`)
end

return keep({ Core, Vars, Time }, {
	["render draws the planets as Java's does"] = function()
		setup(function(planets, renderer)
			local list = Core.batch
			Events.run(EventType.Trigger.universeDrawBegin, function()
				told("event", "universeDrawBegin")
			end)
			Events.run(EventType.Trigger.universeDraw, function()
				told("event", "universeDraw")
			end)
			Events.run(EventType.Trigger.universeDrawEnd, function()
				told("event", "universeDrawEnd")
			end)
			local factors = { 770, 771, 1, 771 }
			for i, scene in vectors.scenes do
				local what = `scene {i - 1}`
				place(planets, scene.seconds, scene.globalTime)
				Core.input.at[1], Core.input.at[2] = scene.mouse[1], scene.mouse[2]
				Core.settings:put("atmosphere", scene.atmosphere)
				local params = PlanetParams.new()
				params.planet = Planets[scene.planet]
				params.camPos = vec(scene.camPos)
				params.zoom, params.uiAlpha = float(scene.zoom), float(scene.uiAlpha)
				if scene.otherCamPos ~= nil then
					params.otherCamPos, params.otherCamAlpha = vec(scene.otherCamPos), float(scene.otherCamAlpha)
				end
				params.drawUi, params.drawSkybox = scene.drawUi, scene.drawSkybox
				params.viewW, params.viewH = scene.view[1], scene.view[2]
				params.alwaysDrawAtmosphere = scene.alwaysDrawAtmosphere
				if scene.acts then
					params.renderer = interface(renderer, scene)
				end
				list:begin()
				renderer:render(params)
				list:finish()
				factors = compare(list, scene.events, factors, what)
				sameVec(params.camPos, scene.after[1], `{what}: camPos after`)
				sameVec(params.camUp, scene.after[2], `{what}: camUp after`)
				sameVec(params.camDir, scene.after[3], `{what}: camDir after`)
			end
		end, true)
	end,

	["MeshBuilder and NoiseMesh make Java's meshes"] = function()
		setup(function()
			local tint = Color.new(0.2, 0.4, 0.6, 0.8)
			for d = 0, 3 do
				mesh(MeshBuilder.buildIcosphere(d, float(bits(1.3))), `sphere {d}`)
				mesh(MeshBuilder.buildPlanetGrid(PlanetGrid.create(d), tint, float(bits(1.7))), `grid {d}`)
				if d < 3 then
					mesh(MeshBuilder.buildHex(tint, d, float(bits(1.7))), `color {d}`)
				end
				mesh(MeshBuilder.buildHex(bumps(false), d, float(bits(1.7)), float(bits(0.3))), `bumps {d}`)
				mesh(MeshBuilder.buildHex(bumps(true), d, float(bits(0.7)), float(bits(0.3))), `glow {d}`)
			end
			mesh(MeshBuilder.buildHex(bumps(false), 7, float(bits(1.7)), float(bits(0.3))), "bumps 7")
			mesh(MeshBuilder.buildHex(bumps(true), 7, float(bits(1.7)), float(bits(0.3))), "glow 7")
			mesh(NoiseMesh.new(Planets.gier, 5, 2, tint, float(bits(0.4)), 3, 0.5, float(bits(0.45)), 3).mesh, "noise")
		end)
	end,

	["a mod's meshes are what Java's parser makes of them"] = function()
		setup(function()
			for _, case in vectors.modMeshes do
				local text, want = case[1], case[2]
				local ok, got = pcall(function()
					return ContentParser.new():parseMesh(Planets.gier, JsonReader.new():parse(text))
				end)
				if want.error ~= nil then
					assert.equal(ok, false, `{text}: an error`)
					assert.equal(Strings.getFinalCause(Throwable.of(got)):getMessage(), want.error, text)
				elseif not ok then
					error(`{text}: {Throwable.of(got):printStackTrace()}`)
				else
					described(got, want, text)
				end
			end
		end)
	end,

	["a planet answers about rays and sectors as Java's does"] = function()
		setup(function(planets, renderer)
			for i, query in vectors.queries do
				local what = `query {i - 1}`
				place(planets, query.seconds, 0)
				local planet = Planets[query.planet]
				local ray = Ray.new(vec(query.origin), Vec3.new())
				ray.direction:set(vec(query.direction))
				local radius = float(query.radius)
				local hit = planet:intersect(ray, radius)
				assert.equal(hit ~= nil, query.hit ~= nil, `{what}: hits`)
				if hit ~= nil then
					sameVec(hit, query.hit, `{what}: hit`)
				end
				local near, far = planet:getSector(ray), planet:getSector(ray, radius)
				assert.equal(if near == nil then -1 else near.id, query.near, `{what}: getSector(ray)`)
				assert.equal(if far == nil then -1 else far.id, query.far, `{what}: getSector(ray, radius)`)
				local sector = planet.sectors:get(query.sector)
				sameVec(planet:lookAt(sector, Vec3.new()), query.lookAt, `{what}: lookAt`)
				sameVec(planet:project(sector, camera(query.camera), Vec3.new()), query.project, `{what}: project`)
				same(planet:getTransform(Mat3D.new()).val, query.transform, `{what}: getTransform`)
				planet:setPlane(sector, renderer.projector)
				for k, name in { "origin", "up", "right" } do
					sameVec(renderer.projector[name], query.plane[k], `{what}: the plane's {name}`)
				end
			end
		end)
	end,

	["the planets' ruleSetters set what Java's do"] = function()
		setup(function(planets)
			for _, planet in planets do
				for flip, want in vectors.rules[planet.name] do
					local rules: any = Rules.new()
					for name, value in want do
						if type(value) == "boolean" and flip == 2 then
							rules[name] = not rules[name]
						end
					end
					planet.ruleSetter(rules)
					for name, value in want do
						local got = if type(value) == "number" then rules[name].id else rules[name]
						assert.equal(got, value, `{planet.name}, rules {flip}: {name}`)
					end
				end
			end
		end)
	end,

	["Camera3D sees as Java's does"] = function()
		setup(function()
			for i, want in vectors.cameras do
				local what = `camera {i - 1}`
				local cam = camera(want.camera)
				Core.input.at[1], Core.input.at[2] = want.mouse[1], want.mouse[2]
				sameVec(cam.direction, want.direction, `{what}: direction`)
				sameVec(cam.up, want.up, `{what}: up`)
				same(cam.projection.val, want.projection, `{what}: projection`)
				same(cam.view.val, want.lens, `{what}: view`)
				same(cam.combined.val, want.combined, `{what}: combined`)
				same(cam.invProjectionView.val, want.inverse, `{what}: invProjectionView`)
				local x, y, w, h = float(want.view[1]), float(want.view[2]), float(want.view[3]), float(want.view[4])
				local point, screen = vec(want.point), vec(want.screen)
				sameVec(cam:project(point:cpy()), want.project[1], `{what}: project`)
				sameVec(cam:project(point:cpy(), x, y, w, h), want.project[2], `{what}: project in a viewport`)
				sameVec(cam:unproject(screen:cpy()), want.unproject[1], `{what}: unproject`)
				sameVec(cam:unproject(screen:cpy(), x, y, w, h), want.unproject[2], `{what}: unproject in a viewport`)
				sameRay(cam:getMouseRay(), want.rays, 1, `{what}: getMouseRay`)
				sameRay(cam:getPickRay(screen.x, screen.y), want.rays, 3, `{what}: getPickRay`)
				sameRay(
					cam:getPickRay(screen.x, screen.y, x, y, w, h),
					want.rays,
					5,
					`{what}: getPickRay in a viewport`
				)
				assert.equal(
					{ cam.frustum:containsPoint(point), cam.frustum:containsSphere(point, 1.5) },
					want.inside,
					`{what}: frustum`
				)
			end
		end)
	end,
})
