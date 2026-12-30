--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/LoadRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: Bloom in the place of arc.fx; no OpenGL version; the preview left out; the matrix as stripes, if a host asks.

-- The loading screen: how far the assets are, over panels of what is loaded, how fast, and on what. A host makes one,
-- calls draw() for each frame until Core.assets is done, then dispose(). The panels wait for the font "tech".
--
-- The translation:
--   - Upstream draws it into an FxProcessor of arc.fx, an extension of Arc's that is OpenGL's, whose one effect is a
--     BloomFilter. Here it is Bloom (arc/graphics/g2d/Bloom) with that filter's numbers, so a host has one glow to do.
--     saturation, 2, is how much more colorful the glow is than what glows. clear(black) is Bloom's clear color.
--   - Upstream tries for a stencil buffer (renderStencil). A host always does the stencil steps (Batch.stencil).
--   - There is no OpenGL to have a version: g_vtype and g_vcomp# are what Java shows for GLVersion's type NONE.
--   - `preview`, upstream's constant false, is left out, with testprogress.
--   - The square matrix can be drawn as the stripes that its squares make together (LoadRenderer.stripes).
--   - OS.username is nil until a host gives one, and then no name is hidden.
local Align = require("../arc/util/Align")
local Angles = require("../arc/math/Angles")
local AssetDescriptor = require("../arc/assets/AssetDescriptor")
local Bloom = require("../arc/graphics/g2d/Bloom")
local Camera3D = require("../arc/graphics/g3d/Camera3D")
local Color = require("../arc/graphics/Color")
local Core: any = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Fill = require("../arc/graphics/g2d/Fill")
local FloatSeq = require("../arc/struct/FloatSeq")
local Gl = require("../arc/graphics/Gl")
local GlyphLayout = require("../arc/graphics/g2d/GlyphLayout")
local Lines = require("../arc/graphics/g2d/Lines")
local Mathf = require("../arc/math/Mathf")
local MeshBuilder = require("./g3d/MeshBuilder")
local Num = require("../java/Num")
local OS = require("../arc/util/OS")
local Pal = require("./Pal")
local PlanetGrid = require("./g3d/PlanetGrid")
local Pools = require("../arc/util/pooling/Pools")
local Scaling = require("../arc/util/Scaling")
local Scl = require("../arc/scene/ui/layout/Scl")
local Shaders = require("./Shaders")
local Strings = require("../arc/util/Strings")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Vars: any = require("../Vars")
local Version = require("../core/Version")
local WindowedMean = require("../arc/math/WindowedMean")

local f32, toInt = Num.f32, Num.toInt

local color = Color.new(Pal.accent):lerp(Color.black, 0.5)
local colorRed = Pal.breakInvalid:cpy():lerp(Color.black, f32(0.3))
local red = `[#{colorRed:toString()}]`
local orange = `[#{color:toString()}]`
local floats = FloatSeq.new()

type Bar = {
	text: string,
	valid: () -> boolean,
	value: () -> number,
	red: () -> boolean,
}

-- Bar(text, value, red), whose value doesn't change.
local function fixed(text: string, value: number, isRed: boolean): Bar
	return {
		text = text,
		valid = function()
			return true
		end,
		value = function()
			return Mathf.clamp(value)
		end,
		red = function()
			return isRed
		end,
	}
end

-- Bar(text, valid, value, red).
local function live(text: string, valid: () -> boolean, value: () -> number, isRed: () -> boolean): Bar
	return {
		text = text,
		valid = valid,
		value = function()
			return Mathf.clamp(f32(value()))
		end,
		red = isRed,
	}
end

local LoadRenderer = {}
LoadRenderer.__index = LoadRenderer

-- Whether the square matrix is drawn as stripes, for a host that makes a sprite of each shape. Off, it is drawn as upstream does.
LoadRenderer.stripes = false
-- Whether of the names of what is loaded only those are laid out that are in their panel, which shows the last ones. Off, all are, as upstream does.
LoadRenderer.tail = false

export type LoadRenderer = typeof(setmetatable(
	{} :: {
		assetText: string,
		bars: { Bar },
		mesh: any,
		cam: Camera3D.Camera3D,
		lastLength: number,
		fx: any,
		renderTimes: WindowedMean.WindowedMean,
		lastFrameTime: number,
	},
	LoadRenderer
))

function LoadRenderer.new(): LoadRenderer
	local fx = Bloom.new(0, 0, false, false)
	-- BloomFilter's: two passes over a copy of a quarter of the size, of everything there is.
	fx.blurPasses = 2
	fx.saturation = 2
	fx:setThreshold(0)
	fx:setBloomIntensity(2)
	fx:setClearColor(0, 0, 0, 1)

	return setmetatable({
		assetText = "",
		mesh = MeshBuilder.buildPlanetGrid(PlanetGrid.create(2), colorRed, 1),
		cam = Camera3D.new(),
		lastLength = -1,
		fx = fx,
		renderTimes = WindowedMean.new(20),
		lastFrameTime = 0,
		bars = {
			fixed("s_proc#", OS.cores / 16, OS.cores < 4),
			live("c_aprog", function()
				return Core.assets ~= nil
			end, function()
				return Core.assets:getProgress()
			end, function()
				return false
			end),
			fixed("g_vtype", 1, false),
			live("s_mem#", function()
				return true
			end, function()
				return Core.app:getJavaHeap() / 1024 / 1024 / 200
			end, function()
				return Core.app:getJavaHeap() > 1024 * 1024 * 110
			end),
			live("v_ver#", function()
				return Version.build ~= 0
			end, function()
				return if Version.build == -1 then f32(0.3) else (Version.build - 103) / 10
			end, function()
				return Version.modifier ~= "release"
			end),
			fixed(
				"s_osv",
				f32(if OS.isWindows then 0.35 elseif OS.isLinux then 0.9 elseif OS.isMac then 0.5 else 0.2),
				OS.isMac
			),
			live("v_worlds#", function()
				return Vars.control ~= nil and Vars.control.saves ~= nil
			end, function()
				return Vars.control.saves:getSaveSlots().size / 30
			end, function()
				return Vars.control.saves:getSaveSlots().size > 30
			end),
			live("c_datas#", function()
				return Core.settings:keySize() > 0
			end, function()
				return Core.settings:keySize() / 50
			end, function()
				return Core.settings:keySize() > 20
			end),
			live("v_alterc", function()
				return Vars.mods ~= nil
			end, function()
				return (Vars.mods:list().size + 1) / 6
			end, function()
				return Vars.mods:list().size > 0
			end),
			fixed("g_vcomp#", 0, true),
		},
	}, LoadRenderer)
end

function LoadRenderer.dispose(self: LoadRenderer)
	self.mesh:dispose()
	self.fx:dispose()
	-- It wrote the names of all assets at once, some 9,000 letters. The font's cache and the runs that wait for the next text have kept
	-- room for all of those: 6 MB that no text of the game needs again.
	if Core.assets:isLoaded("tech") then
		local cache = Core.assets:get("tech"):getCache()
		cache:clear()
		cache.pageVertices = {}
	end
	Pools.get(GlyphLayout.GlyphRun, GlyphLayout.GlyphRun.new :: any):clear()
end

-- The names of what is loaded, one on a line, with their types.
local function listAssets(): string
	local assets = Core.assets
	local out = {}
	for _, name: string in assets:getAssetNames() do
		local typeName: string = AssetDescriptor.classOf(assets:getAssetType(name)):getSimpleName()
		local isRed = string.find(string.lower(name), "mod", 1, true) ~= nil
			or string.find(string.lower(typeName), "mod", 1, true) ~= nil
			or string.find(name, "preview", 1, true) ~= nil
		local shown = name
		if OS.username ~= nil then
			shown = Strings.replace(shown, OS.username, "<<host>>")
		end
		table.insert(out, `{if isRed then red else orange}{Strings.replace(shown, "/", "::")}{red}::[]{typeName}\n`)
	end
	return table.concat(out)
end

-- How far into its step a bar of the middle display is, 0 to 1.
local function barAlpha(progress: number, fract: number, pscale: number): number
	return if progress >= fract then 1 else Mathf.clamp((pscale - (fract - progress)) / pscale)
end

-- The panel of all that is loaded, its end if there is no room for all.
local function drawAssets(self: LoadRenderer, font: any, layout: any, minx: number, miny: number, maxy: number)
	local pad = 4
	local text, above = self.assetText, 0
	if LoadRenderer.tail then
		-- The lines that end above the panel, all of which are as high as the next.
		local down = math.abs(font:getData().down)
		local most = math.ceil((maxy - miny) / down) + 2
		local lines = string.split(text, "\n")
		if #lines > most then
			above = (#lines - most) * down
			text = table.concat(lines, "\n", #lines - most + 1)
		end
	end
	layout:setText(font, text)
	font:draw(text, minx + pad, maxy - pad + math.max(0, layout.height + above - (maxy - miny)) - above)
end

-- The panel of bars.
local function drawBars(
	self: LoadRenderer,
	font: any,
	layout: any,
	s: number,
	minx: number,
	miny: number,
	maxx: number,
	maxy: number
)
	local height = f32(maxy - miny)
	local barpad = f32(s * 8)

	local barsUsed = math.min(toInt(f32(f32(height - barpad) / f32(font:getLineHeight() * f32(1.4)))), #self.bars)

	local barspace = (height - barpad) / barsUsed
	local barheight = barspace * 0.8

	for i = 0, barsUsed - 1 do
		local bar = self.bars[i + 1]
		if bar.valid() then
			Draw.color(if bar.red() then colorRed else color)
			local y = maxy - i * barspace - barpad - barheight
			local width = Mathf.clamp(bar.value())
			local baseWidth = if Core.graphics:isPortrait()
				then maxx - minx
				else (maxx - minx) - (maxy - y) - barpad * 2 - s * 4
			local cx, cy = minx + barpad, y
			local topY, botY = cy + barheight, cy

			Lines.square(cx + barheight / 2, botY + barheight / 2, barheight / 2)

			Fill.quad(
				cx + barheight,
				cy,
				cx + barheight,
				topY,
				cx + width * baseWidth + barheight,
				topY,
				cx + width * baseWidth,
				botY
			)

			Draw.color(Color.black)

			Fill.quad(
				cx + width * baseWidth + barheight,
				topY,
				cx + width * baseWidth,
				botY,
				cx + baseWidth,
				botY,
				cx + baseWidth + barheight,
				topY
			)

			font:setColor(Color.black)
			layout:setText(font, bar.text)
			font:draw(bar.text, cx + barheight * 1.5, botY + barheight / 2 + layout.height / 2)
		end
	end

	Draw.color(color)
end

-- The panel of how long the last frames took, from the right.
local function drawTimes(self: LoadRenderer, s: number, minx: number, miny: number, maxx: number, maxy: number)
	local renderTimes = self.renderTimes
	local barw = 30 * s
	local barspace = f32(40 * s)
	local barpad = 10 * s
	local bars = toInt(f32(maxx - f32(minx / barspace))) + 1
	local barmax = toInt(f32(f32(maxy - miny) / barspace))

	for i = 0, bars - 1 do
		local index = i % renderTimes:getWindowSize()
		local val = renderTimes:get(index)
		local scale = Mathf.clamp(
			if not renderTimes:hasEnoughData() then Mathf.randomSeed(i) else f32(f32(val / renderTimes:mean()) - 0.5)
		)

		local dst = if scale > f32(0.8) then colorRed else color
		local height = math.max(toInt(f32(scale * barmax)), 1)
		local cx = maxx - barw / 2 - barpad - i * barspace
		for j = 0, barmax - 1 do
			if j >= height then
				Draw.color(color, Color.black, f32(0.7))
			else
				Draw.color(dst)
			end
			Fill.square(cx, miny + j * barspace + barw / 2 + barpad, barw / 2)
		end
	end
	Draw.color(color)
end

-- The panel of a planet that turns out ready, and of squares that go from red as the assets load.
-- viewport is where the panels are on the screen: x, y, width and height.
local function drawPlanet(
	self: LoadRenderer,
	font: any,
	layout: any,
	s: number,
	progress: number,
	viewport: { number },
	maxx: number,
	maxy: number
)
	Draw.flush()

	local vx, vy = floats:get(6), floats:get(7)
	local vw, vh = f32(maxx - vx), f32(maxy - vy)
	local cx, cy = f32(vx + f32(vw / 2)), f32(vy + f32(vh / 2))
	local vpad = f32(30 * s)
	local vcont = math.min(vw, vh)
	local vsize = f32(vcont - f32(vpad * 2))
	local rx, ry = toInt(f32(cx - f32(vsize / 2))), toInt(f32(cy - f32(vsize / 2)))
	local rw, rh = toInt(vsize), toInt(vsize)

	local vrad = vsize / 2 + vpad

	--planet + bars
	if not Core.graphics:isPortrait() then
		local text = "<<ready>>"
		layout:setText(font, text)

		--draw only when text fits
		if f32(layout.width * 1.5) < vw then
			if rw > 0 and rh > 0 then
				Gl.viewport(viewport[1] + rx, viewport[2] + ry, rw, rh)

				local cam = self.cam
				cam.position:set(2, 0, 2)
				cam:resize(rw, rh)
				cam:lookAt(0, 0, 0)
				cam.fov = 42
				cam:update()
				Shaders.mesh:bind()
				Shaders.mesh:setUniformMatrix4("u_proj", cam.combined.val)
				self.mesh:render(Shaders.mesh, Gl.lines)

				--restore viewport
				Gl.viewport(viewport[1], viewport[2], viewport[3], viewport[4])
			end

			-- Before the mesh upstream, whose batch only draws it now: nothing has flushed it.
			Lines.circle(cx, cy, vsize / 2)

			local points = 4
			for i = 0, points - 1 do
				local ang = i * 360 / points + 45
				Fill.poly(cx + Angles.trnsx(ang, vrad), cy + Angles.trnsy(ang, vrad), 3, 20 * s, ang)
			end

			Draw.color(Color.black)
			Fill.rect(cx, cy, layout.width + 14 * s, layout.height + 14 * s)

			font:setColor(color)
			font:draw(text, cx - layout.width / 2, cy + layout.height / 2)

			Draw.color(color)

			Lines.square(cx, cy, vcont / 2)

			Lines.line(vx, vy, vx, vy + vh)

			local pspace = f32(70 * s)
			local pcount = toInt(f32(f32(vh / pspace) / 2)) + 2
			local pw = (vw - vcont) / 2
			local slope = pw / 2

			--side bars for planet
			for _, i in Mathf.signs do
				local px = cx + i * (vcont / 2 + pw / 2)
				local xleft, xright = px - pw / 2, px + pw / 2

				for j = -2, pcount * 2 - 1 do
					local py = vy + j * pspace * 2
					local ybot, ytop = py - slope, py + slope
					Fill.quad(xleft, ybot, xleft, ybot + pspace, xright, ytop + pspace, xright, ytop)
				end
			end
		else
			--X
			Lines.line(vx, vy, vx + vw, vy + vh)
			Lines.line(vx, vy + vh, vx + vw, vy)
		end
	end

	--fill the triangle with some stuff
	local trispace, tpad = f32(70 * s), 5 * s
	local tris = toInt(f32(vh / trispace)) + 1
	for tx = 0, tris - 1 do
		for ty = 0, tris - 1 do
			local trix = vx - trispace / 2 - trispace * tx - tpad
			local triy = vy + vh - trispace / 2 - trispace * ty - tpad

			-- Pack.longInt(tx + 91, ty + 55), which a double holds.
			local seed = (tx + 91) * 4294967296 + (ty + 55)
			Draw.color(if Mathf.randomSeed(seed) < 0.5 * f32(1 - progress) then colorRed else color)
			Fill.square(trix, triy, trispace / 2.5, 0)
			Draw.color(Color.black)
			Fill.square(trix, triy, trispace / 2.5 / Mathf.sqrt2, 0)
		end
	end
	Draw.color(color)
end

-- The square matrix as what is seen of it. A side of a square goes on as a side of the next one, from one end of the screen to the other, so all of
-- them together are stripes both ways: 100 on a screen of 1920 by 1080, where the squares have 2,508 sides.
local function drawStripes(w: number, h: number, space: number, stroke: number)
	-- Beyond the screen, so that no end is seen.
	local left, right, bottom, top = -stroke, w + stroke, -stroke, h + stroke
	for _, way in { -1, 1 } do
		-- Those where y + way * x is one number: the corners of the squares have half a space more or less than their middles.
		local middle = h / 2 + way * w / 2
		local reach = (w + h) / 2 + stroke
		local most = math.ceil(reach / space)
		for k = -most, most - 1 do
			local sum = middle + (k + 0.5) * space
			local first, last = way * (sum - bottom), way * (sum - top)
			local x1 = math.max(left, math.min(first, last))
			local x2 = math.min(right, math.max(first, last))
			if x2 > x1 then
				Lines.line(x1, sum - way * x1, x2, sum - way * x2, false)
			end
		end
	end
end

function LoadRenderer.draw(self: LoadRenderer)
	local graphics, assets = Core.graphics, Core.assets
	if self.lastFrameTime == 0 then
		self.lastFrameTime = Time.millis()
	end

	local timespace = f32(f32(Time.timeSinceMillis(self.lastFrameTime)) / 1000)
	self.renderTimes:add(timespace)
	self.lastFrameTime = Time.millis()

	local screenWidth: number, screenHeight: number = graphics:getWidth(), graphics:getHeight()
	self.fx:resize(screenWidth, screenHeight)

	if assets:getLoadedAssets() ~= self.lastLength then
		self.assetText = listAssets()
		self.lastLength = assets:getLoadedAssets()
	end

	Draw.flush()
	self.fx:capture()

	local w, h, s = screenWidth, screenHeight, Scl.scl()

	Draw.proj(0, 0, screenWidth, screenHeight)

	local lightVerts = 20
	local lightRad = math.max(w, h) * 0.6
	local stroke = f32(5 * s)

	--light
	Fill.light(w / 2, h / 2, lightVerts, lightRad, Tmp.c1:set(color):aFloat(f32(0.15)), Color.clear)

	local space = f32(s * 60)
	local progress: number = assets:getProgress()
	local dotw = toInt(f32(w / space)) // 2 + 1
	local doth = toInt(f32(h / space)) // 2 + 1

	--square matrix
	Draw.color(Pal.accent, Color.black, f32(0.9))

	Lines.stroke(stroke)

	if LoadRenderer.stripes then
		drawStripes(w, h, space, stroke)
	else
		for cx = -dotw, dotw do
			for cy = -doth, doth do
				local dx, dy = cx * space + w / 2, cy * space + h / 2

				Lines.poly(dx, dy, 4, space / 2)
			end
		end
	end

	Draw.flush()

	local aspect = f32(1.94)

	local size = Scaling.fit:apply(screenWidth, f32(screenWidth / aspect), screenWidth, screenHeight)

	local viewportWidth, viewportHeight = toInt(size.x), toInt(size.y)
	local viewportX = toInt(f32(screenWidth / 2 - f32(size.x / 2)))
	local viewportY = toInt(f32(screenHeight / 2 - f32(size.y / 2)))

	--portrait? no viewport
	if screenHeight > screenWidth then
		viewportHeight = screenHeight
		viewportWidth = screenWidth
		viewportX, viewportY = 0, 0
	end

	w = viewportWidth
	h = viewportHeight

	Gl.viewport(viewportX, viewportY, viewportWidth, viewportHeight)
	Draw.proj(0, 0, viewportWidth, viewportHeight)

	--background text and indicator
	local rads = f32(110 * s)
	local rad = math.min(f32(math.min(w, h) / f32(3.1)), f32(math.min(w, h) / 2 - rads))
	local rad2 = f32(rad + rads)
	local epad = f32(60 * s)
	local mpad = f32(100 * s)

	Draw.color(color)
	Lines.stroke(stroke)

	Lines.poly(w / 2, h / 2, 4, rad)
	Lines.poly(w / 2, h / 2, 4, rad2)

	if assets:isLoaded("tech") then
		local font = assets:get("tech")
		font:getData().markupEnabled = true

		local panei = 0

		for _, sx in Mathf.signs do
			for _, sy in Mathf.signs do
				local y1, y2 = f32(h / 2 + sy * rad2), f32(h / 2 + sy * 120)
				floats:clear()

				local inner = f32(w / 2 + sx * mpad)
				if w > h then --non-portrait
					local outer = f32(w / 2 + f32(w / 2 - epad) * sx)
					floats:add(inner, y1)
					floats:add(outer, y1)
					floats:add(outer, y2)
					floats:add(f32(inner + sx * math.abs(f32(y2 - y1))), y2)
				else --portrait
					local py2 = f32(h / 2 + f32(h / 2 - epad) * sy)
					local testval = if sy < 0 then math.min(y2, y1) else math.max(y2, y1)

					if py2 * sy < testval * sy then
						continue
					end

					local outer = Mathf.clamp(
						f32(w / 2 + sx * f32(mpad + math.abs(f32(y2 - y1)))),
						f32(stroke / 2),
						f32(w - f32(stroke / 2))
					)
					floats:add(inner, y1)
					floats:add(inner, py2)
					floats:add(outer, py2)
					floats:add(outer, y2)
				end

				local minx, miny, maxx, maxy = math.huge, math.huge, 0, 0
				for i = 0, floats.size - 1, 2 do
					local x, y = floats:get(i), floats:get(i + 1)
					minx = math.min(x, minx)
					miny = math.min(y, miny)

					maxx = math.max(x, maxx)
					maxy = math.max(y, maxy)
				end

				Draw.flush()
				Gl.clear(Gl.stencilBufferBit)
				Draw.beginStencil()

				Fill.poly(floats)

				Draw.beginStenciled()

				local layout = GlyphLayout.obtain()

				if panei == 0 then
					drawAssets(self, font, layout, minx, miny, maxy)
				elseif panei == 1 then
					drawBars(self, font, layout, s, minx, miny, maxx, maxy)
				elseif panei == 2 then
					drawTimes(self, s, minx, miny, maxx, maxy)
				elseif panei == 3 then
					local viewport = { viewportX, viewportY, viewportWidth, viewportHeight }
					drawPlanet(self, font, layout, s, progress, viewport, maxx, maxy)
				end

				layout:free()

				Draw.endStencil()

				Lines.polyline(floats, true)

				panei += 1
			end
		end
	end

	--middle display always has correct ratio, ignores viewport
	Draw.flush()
	Gl.viewport(0, 0, screenWidth, screenHeight)
	Draw.proj(0, 0, screenWidth, screenHeight)
	w = screenWidth
	h = screenHeight

	--middle display

	local bspace = f32(s * 100)
	local bsize = s * 80
	local bars = toInt(f32(f32(w / bspace) / 2)) + 1
	local pscale = f32(1 / bars)
	local barScale = 1.5

	Draw.color(Color.black)
	Fill.rect(w / 2, h / 2, w, bsize * barScale)
	Lines.stroke(stroke)
	Draw.color(color)
	Lines.rect(0, h / 2 - bsize * barScale / 2, w, bsize * barScale, 10, 0)

	for i = 1, bars - 1 do
		local cx = i * bspace
		local fract = f32(1 - f32((i - 1) / (bars - 1)))
		Draw.color(Color.black, color, barAlpha(progress, fract, pscale))

		for _, dir in Mathf.signs do
			local width = bsize / 1.7
			local skew = bsize / 2

			local v = w / 2 + cx * dir - width / 2
			Fill.rects(v + dir * skew, h / 2, width, bsize / 2, -dir * skew)
			Fill.rects(v, h / 2 - bsize / 2, width, bsize / 2, dir * skew)
		end
	end

	--centerpiece has different rendering
	Draw.color(Color.black, color, barAlpha(progress, f32(1 - f32(-1 / (bars - 1))), pscale))
	Fill.square(w / 2, h / 2, bsize / 3, 45)

	--note for translators: this text is unreadable and for debugging/show anyway, so it's not translated
	if assets:isLoaded("tech") then
		local current = assets:getCurrentLoading()
		local name = if current ~= nil then string.lower(current.fileName) else "system"
		local function has(part: string): boolean
			return string.find(name, part, 1, true) ~= nil
		end

		local key = if has("script")
			then "scripts"
			elseif has("content") then "content"
			elseif has("mod") then "mods"
			elseif has("msav") or has("maps") then "map"
			elseif has("ogg") or has("mp3") then "sound"
			elseif has("png") then "image"
			else "system"

		local font = assets:get("tech")
		font:getData().markupEnabled = true
		font:setColor(Pal.accent)
		Draw.color(Color.black)
		local build = if Version.build == 0 then "[init]" else Version.buildString()
		font:draw(`{red}[[[[ {key} ]]\n{orange}<{Version.modifier}  {build}>`, w / 2, h / 2 + 110 * s, Align.center)
	end

	Draw.flush()

	self.fx:render()
end

return LoadRenderer
