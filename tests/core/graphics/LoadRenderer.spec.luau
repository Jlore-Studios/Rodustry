--!strict
-- Rodustry: original file (GPL-3.0).
-- LoadRenderer against Java's, by loadrenderer.json (tools/extract/VectorsViewLoading.java, which says what is in it):
-- a frame of the loading screen, step by step, for 48 screens.
local AssetManager = require("../../../src/core/arc/assets/AssetManager") :: any
local assert = require("../../assert")
local Bloom = require("../../../src/core/arc/graphics/g2d/Bloom")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../drawn")
local DrawList = require("../../../src/view/DrawList")
local Font = require("../../../src/core/arc/graphics/g2d/Font")
local frames = require("../../frames")
local fs = require("@lune/fs")
local gamefonts = require("../../gamefonts")
local Gl = require("../../../src/core/arc/graphics/Gl")
local GlyphLayout: any = require("../../../src/core/arc/graphics/g2d/GlyphLayout")
local json = require("../../../tools/json")
local keep = require("../../keep")
local LoadRenderer = require("../../../src/core/graphics/LoadRenderer")
local MockApplication = require("../../../src/core/arc/mock/MockApplication") :: any
local MockGraphics = require("../../../src/core/arc/mock/MockGraphics")
local Music = require("../../../src/core/arc/audio/Music")
local OS: any = require("../../../src/core/arc/util/OS")
local Pixmap = require("../../../src/core/arc/graphics/Pixmap")
local Pools: any = require("../../../src/core/arc/util/pooling/Pools")
local Scl = require("../../../src/core/arc/scene/ui/layout/Scl")
local Shaders = require("../../../src/core/graphics/Shaders")
local Sound = require("../../../src/core/arc/audio/Sound")
local Texture = require("../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../src/core/arc/graphics/g2d/TextureAtlas")
local Time: any = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")
local Version: any = require("../../../src/core/core/Version")

-- The first mesh of a planet loads PlanetGenerator, and that loads the keys, which read Core.settings as they are made.
-- They are loaded here, while there are none: setup()'s have only a size.
require("../../../src/core/input/Binding")

local vectors: any = json.decode(fs.readFile("data/upstream/vectors/loadrenderer.json"))

-- VectorsViewLoading.files.
local TYPES: { [string]: any } = {
	["sprites/sprites.aatls"] = TextureAtlas,
	["sounds/wind.ogg"] = Sound,
	["music/menu.ogg"] = Music,
	["sprites/space.png"] = Texture,
	["maps/veins.msav"] = Pixmap,
	["mods/some/preview.png"] = Texture,
	Modern = Sound,
	["home/loader/x/loader.png"] = Texture,
	["cubemaps/stars/"] = Texture,
	["previews/a.png"] = Pixmap,
	outline = Font,
	plain = Sound,
}

-- A mesh's step as Java's: its first 40 numbers' bits, and a hash of them all.
local function meshStep(step: any): { any }
	local first, hash = {}, 7
	for i = 0, step.vertexCount * 4 - 1 do
		local bits = buffer.readu32(step.vertices, i * 4)
		if i < 40 then
			table.insert(first, bits)
		end
		hash = (hash * 31 + bits) % 4294967296
	end
	assert.equal(step.shader.name, "mesh")
	assert.equal(step.offset, 0)
	return { "mesh", step.primitive, step.count, step.shader.uniforms.u_proj, first, hash } :: { any }
end

-- The list's steps, from where Bloom begins to where it ends, as Java's events. Each has the list's number for a draw.
local function events(list: any): { any }
	local out: { any } = {}
	local projection, noted: any, noting = nil, {}, false
	for i = 0, list.count - 1 do
		local kind, source = list:kind(i), list:source(i)
		if kind == DrawList.CALL and source.name == "bloomBegin" then
			assert.equal({ source.clear.r, source.clear.g, source.clear.b, source.clear.a }, { 0, 0, 0, 1 })
			assert.equal(noting, false)
			noting = true
		elseif kind == DrawList.PROJECTION then
			projection = source.val
		elseif not noting then
			-- What Bloom leaves.
			assert.equal(source.name, "gl")
		elseif kind == DrawList.STENCIL then
			table.insert(out, { "stencil", source })
		elseif kind == DrawList.CALL and source.name == "bloomEnd" then
			noting = false
		elseif kind == DrawList.CALL and source.name == "mesh" then
			table.insert(out, meshStep(source))
		elseif kind == DrawList.CALL then
			assert.equal(source.name, "gl")
			if source.call == "clear" then
				table.insert(out, { "clear", source.mask } :: { any })
			else
				assert.equal(source.call, "viewport")
				table.insert(out, { "viewport", source.x, source.y, source.width, source.height } :: { any })
			end
		else
			local m = projection
			if not (m[1] == noted[1] and m[5] == noted[2] and m[7] == noted[3] and m[8] == noted[4]) then
				noted = { m[1], m[5], m[7], m[8] }
				table.insert(out, { "proj", m[1], m[5], m[7], m[8] } :: { any })
			end
			table.insert(out, { "draw", i } :: { any })
		end
	end
	assert.equal(noting, false)
	return out
end

local function sameStep(list: any, got: any, want: any): boolean
	if got[1] == "draw" then
		return (want[1] == "r" or want[1] == "q") and drawn.unlike(drawn.command(list, got[2]), want) == nil
	elseif got[1] ~= want[1] then
		return false
	elseif got[1] == "proj" then
		for k = 2, 5 do
			if not drawn.near(got[k], want[k]) then
				return false
			end
		end
		return true
	elseif got[1] == "mesh" then
		for k = 1, 16 do
			if math.abs(got[4][k] - want[4][k]) > 1e-6 then
				return false
			end
		end
		got, want = table.clone(got), table.clone(want)
		got[4], want[4] = nil, nil
	end
	return (pcall(assert.equal, got, want))
end

local function show(list: any, step: any): string
	if step == nil then
		return "nothing"
	end
	return frames.show(if step[1] == "draw" then drawn.command(list, step[2]) else step)
end

-- The screen, the assets and the rest of a case, as they are for Java.
local function setup(case: any): any
	local list = drawn.setup()
	OS.cores, OS.username, OS.isLinux = 6, "loader", true
	Scl.setProduct(case.scale)
	Time.setMillis(1.6e12)

	local graphics: any = MockGraphics.new()
	graphics.getWidth = function()
		return case.screen[1]
	end
	graphics.getHeight = function()
		return case.screen[2]
	end
	Core.graphics = graphics

	local app: any = setmetatable({}, MockApplication)
	app.getJavaHeap = function()
		return case.heap
	end
	Core.app = app
	Core.settings = {
		keySize = function()
			return case.keys
		end,
	}

	local assets = AssetManager.new(function(name: string)
		error(`no file is asked for: {name}`)
	end, false)
	for _, name in case.assets do
		assets:addAsset(name, TYPES[name], {})
	end
	if case.tech then
		assets:addAsset("tech", Font, gamefonts.font("tech", vectors.font))
	end
	assets.getProgress = function()
		return case.progress
	end
	assets.getCurrentLoading = function()
		return if case.loading == nil then nil else { fileName = case.loading }
	end
	Core.assets = assets

	local function sized(size: number): () -> any
		return function()
			return { size = size }
		end
	end
	Vars.control = if case.saves < 0 then nil else { saves = { getSaveSlots = sized(case.saves) } }
	Vars.mods = if case.mods < 0 then nil else { list = sized(case.mods) }
	Version.build, Version.revision, Version.modifier = case.version[1], case.version[2], case.version[3]
	return list
end

local function kept(body: () -> ()): () -> ()
	return function()
		local date = Time.timeSinceMillis(0)
		local ok, why = pcall(body)
		Time.setMillis(date)
		Scl.setProduct(1)
		Draw.reset()
		if not ok then
			error(why, 0)
		end
	end
end

return keep({ Core, Vars, OS, Version }, {
	["a frame is Java's, for every screen"] = kept(function()
		for n, case in vectors.cases do
			local where = `case {n - 1}`
			local list = setup(case)
			local loader = LoadRenderer.new()
			for _, span in case.times do
				loader.renderTimes:add(span)
			end
			loader.lastFrameTime = Time.millis() - case.span * 1000
			list:begin()
			loader:draw()
			list:finish()

			assert.equal(loader.assetText, case.text, `{where}: the assets' names`)
			local got = events(list)
			for _, want in case.steps do
				local step = got[want[1] + 1]
				if step == nil or not sameStep(list, step, want[2]) then
					error(`{where}, step {want[1]}: got {show(list, step)}, Java {frames.show(want[2])}`)
				end
			end
			assert.equal(#got, case.count, `{where}: how many steps`)
			loader:dispose()
			assert.truthy(loader.mesh.disposed)
		end
	end),

	["what it took to write all assets' names goes with it"] = kept(function()
		local case = nil
		for _, one in vectors.cases do
			if case == nil or #one.text > #case.text then
				case = one
			end
		end
		local list = setup(case)
		local loader = LoadRenderer.new()
		list:begin()
		loader:draw()
		list:finish()
		local font = Core.assets:get("tech")
		local cache = font:getCache()
		local color, runs = cache:getColor():toString(), Pools.get(GlyphLayout.GlyphRun, GlyphLayout.GlyphRun.new)
		assert.truthy(#cache.pageVertices[1] > 24 and runs:getFree() > 0, "there is some")
		loader:dispose()
		assert.equal({ #cache.pageVertices, runs:getFree() }, { 0, 0 })
		-- And the font writes on, in the color it had.
		assert.equal(cache:getColor():toString(), color)
		font:draw("ab", 10, 10)
		assert.truthy(cache.idx[1] > 0 and #cache.pageVertices[1] == cache.idx[1])
	end),

	["the glow is BloomFilter's, and its size the screen's"] = kept(function()
		local case = table.clone(vectors.cases[1])
		local list = setup(case)
		local loader = LoadRenderer.new()
		local function glow(): any
			list:begin()
			loader:draw()
			list:finish()
			for i = 0, list.count - 1 do
				if list:kind(i) == DrawList.CALL and list:source(i).name == "bloomEnd" then
					return list:source(i).bloom
				end
			end
			return nil
		end
		local bloom = glow()
		assert.equal(getmetatable(loader.fx) == Bloom, true)
		assert.equal({ bloom.blurPasses, bloom.threshold, bloom.bloomIntensity }, { 2, 0, 2 })
		assert.equal({ bloom.originalIntensity, bloom.saturation }, { 1, 2 })
		assert.equal({ bloom.width, bloom.height, bloom.glowWidth, bloom.glowHeight }, { 1280, 720, 320, 180 })
		assert.equal(bloom.blending, false)
		case.screen = { 800, 600 }
		bloom = glow()
		assert.equal({ bloom.width, bloom.height, bloom.glowWidth, bloom.glowHeight }, { 800, 600, 200, 150 })
	end),

	["the names are listed anew when there are more, and none is hidden without a user's name"] = kept(function()
		local list = setup(vectors.cases[1])
		OS.username = nil
		local loader = LoadRenderer.new()
		list:begin()
		loader:draw()
		local before = loader.assetText
		Core.assets:addAsset("home/loader/late.png", Texture, {})
		loader:draw()
		list:finish()
		assert.equal(string.find(before, "late", 1, true), nil)
		assert.truthy(string.find(loader.assetText, "home::loader::late.png", 1, true))
	end),

	["the first frame took no time"] = kept(function()
		local list = setup(vectors.cases[1])
		local loader = LoadRenderer.new()
		list:begin()
		loader:draw()
		list:finish()
		assert.equal(loader.renderTimes:getCount(), 1)
		assert.equal(loader.renderTimes:get(0), 0)
		assert.equal(loader.lastFrameTime, Time.millis())
		assert.equal(Shaders.mesh.name, "mesh")
		assert.equal(Gl.stencilBufferBit, 0x400)
	end),
})
