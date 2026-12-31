--!strict
-- Rodustry: original file (GPL-3.0).
-- The client's world on Roblox: a game with a base and units (busyworld.luau), drawn by the port's own renderer, on
-- parts and images as Roblox has them (host.luau, pixels.luau).
local assert = require("../assert")
local busyworld = require("./busyworld")
local host = require("./host")
local keep = require("../keep")
local meshes = require("./meshes")
local pixels = require("./pixels")
local roblox: any = require("@lune/roblox")
local Board = require("../../src/view/Board")
local Assets = require("../../roblox/client/render/Assets")
local Blocks = require("../../src/core/content/Blocks") :: any
local BlockRenderer = require("../../src/core/graphics/BlockRenderer") :: any
local Space = require("../../roblox/shared/Space")
local Color = require("../../src/core/arc/graphics/Color") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local DrawList = require("../../src/view/DrawList") :: any
local MenuRenderer = require("../../src/core/graphics/MenuRenderer") :: any
local Core = require("../../src/core/arc/Core") :: any
local OverlayRenderer = require("../../src/core/graphics/OverlayRenderer") :: any
local PlanetParams = require("../../src/core/graphics/g3d/PlanetParams") :: any
local PlanetRenderer = require("../../src/core/graphics/g3d/PlanetRenderer") :: any
local Planets = require("../../src/core/content/Planets") :: any
local Appearance = require("../../src/net/Appearance")
local FarUnits = require("../../src/view/FarUnits") :: any
local Fill = require("../../src/core/arc/graphics/g2d/Fill") :: any
local FogRenderer = require("../../src/core/graphics/FogRenderer") :: any
local Fonts = require("../../src/core/ui/Fonts") :: any
local gamefonts = require("../gamefonts")
local Groups = require("../../src/core/gen/Groups") :: any
local Load = require("../../src/view/Load") :: any
local NetClient = require("../../src/core/core/NetClient") :: any
local Team = require("../../src/core/game/Team") :: any
local Texture = require("../../src/core/arc/graphics/Texture") :: any
local Threads = require("../../src/core/arc/util/Threads")
local Time: any = require("../../src/core/arc/util/Time")
local Turrets = require("../../src/view/Turrets") :: any
local Vars = require("../../src/core/Vars") :: any

local WIDTH, HEIGHT = 1280, 720

type Shown = {
	busy: busyworld.Busy,
	view: any,
	folder: any,
	service: any,
	host: any,
	assets: any,
	-- How many parts the last frame moved.
	moved: number,
	frame: (x: number, y: number, scale: number?) -> any,
	parts: () -> { any },
	-- The parts whose decal shows an image.
	showing: (image: any) -> { any },
	close: () -> (),
}

-- Whether a part is seen from above: one that waits is far below, or lies there with its picture down (PartBackend.backOf).
local function up(part: any): boolean
	return part.CFrame.Y > 0 and part.CFrame.UpVector.Y > -0.5
end

-- Every sprite has an image, if images is true.
local function setup(images: boolean, rules: { [string]: any }?): Shown
	local world = host.new()
	local self: any = { host = world, service = meshes.service(world.contents), moved = 0 }
	world.services.AssetService = self.service
	world.workspace.BulkMoveTo = function(_self: any, parts: { any }, frames: { any })
		self.moved += #parts
		for i, part in parts do
			part.CFrame = frames[i]
		end
	end
	self.folder = roblox.Instance.new("Folder")
	self.assets = Assets.new()
	if images then
		self.assets.assets = setmetatable({}, {
			__index = function(_self: any, name: any): any
				return { image = `rbxassetid://{name}`, width = 32, height = 32 }
			end,
		})
	end
	self.busy = busyworld.new(4, WIDTH, HEIGHT, rules)
	self.view = world.load("roblox/client/render/WorldView").new(self.assets, self.folder)
	function self.frame(x: number, y: number, scale: number?): any
		busyworld.frame(self.busy, x, y, scale or 4)
		self.moved = 0
		if self.wait ~= nil then
			self.view:ready(self.busy.list, nil, self.wait)
		end
		local seen = self.view:show(self.busy.list, WIDTH)
		self.busy.list:begin()
		return seen
	end
	function self.parts(): { any }
		return self.folder:FindFirstChild("Sprites"):GetChildren()
	end
	function self.showing(image: any): { any }
		local out = {}
		local content = world.contents[image]
		for _, part in self.folder:GetDescendants() do
			local decal = if part:IsA("BasePart") then part:FindFirstChildOfClass("Decal") else nil
			if decal ~= nil and content ~= nil and decal.TextureContent == content and up(part) then
				table.insert(out, part)
			end
		end
		return out
	end
	function self.close()
		self.busy.close()
	end
	return self
end

-- The image of one of the renderer's buffers.
local function imageOf(shown: Shown, frameBuffer: any): any
	return shown.view.images:find(frameBuffer:getTexture())
end

local function floors(shown: Shown): number
	local count = 0
	for _, child in shown.folder:GetChildren() do
		if child.Name == "Floor" then
			count += #child:GetChildren()
		end
	end
	return count
end

-- The asset a part's decal shows, or "" for none. Lune has no value for one that wasn't set.
local function textureOf(part: any): string
	local decal = part:FindFirstChildOfClass("Decal")
	if decal == nil then
		return ""
	end
	local ok, texture = pcall(function()
		return decal.Texture
	end)
	return if ok then texture else ""
end

local function with(images: boolean, rules: { [string]: any }?, run: (shown: Shown) -> ())
	local shown = setup(images, rules)
	local ok, err = pcall(run, shown)
	shown.close()
	if not ok then
		error(err, 0)
	end
end

local tests = {
	["a world that stands still is made once, and its floor is baked a chunk a frame"] = function()
		with(true, nil, function(shown)
			local seen = shown.frame(240, 200)
			assert.near(seen.x, 240, 1e-3)
			assert.near(seen.y, 200, 1e-3)
			assert.near(seen.width, 320, 1e-3)
			assert.near(seen.height, 180, 1e-3)
			assert.equal(shown.moved, #shown.parts())
			assert.truthy(shown.moved > 100)
			assert.equal(floors(shown), 1)
			shown.frame(240, 200)
			assert.equal(floors(shown), 2)
			for _ = 1, 4 do
				shown.frame(240, 200)
			end
			-- 320 by 180 around there reaches four chunks of 240.
			assert.equal(floors(shown), 4)
			local parts = shown.parts()
			for _ = 1, 3 do
				shown.frame(240, 200)
				assert.equal(shown.moved, 0)
			end
			assert.equal(#shown.parts(), #parts)
			-- No sprite of the floor is left: each lies in a chunk's image, where the world has it.
			for _, part in parts do
				if up(part) then
					assert.equal(string.find(textureOf(part), "grass", 1, true), nil)
				end
			end
			-- The camera's next place has most of it, and only what is new is made.
			shown.frame(248, 200)
			assert.truthy(shown.moved < #parts / 2, tostring(shown.moved))
			assert.equal(#shown.host.warnings, 0)
		end)
	end,

	["shadows and darkness are images of the map, a pixel to a tile"] = function()
		with(false, nil, function(shown)
			shown.frame(240, 200)
			local world, blocks = Vars.world, shown.busy.renderer.blocks
			local shadows, dark = imageOf(shown, blocks.shadows), imageOf(shown, blocks.dark)
			-- As a color is packed: rounded down.
			local shade = 255 - math.floor(BlockRenderer.blendShadowColor.r * 255)
			local shaded, darkened = 0, 0
			for x = 0, world:width() - 1 do
				for y = 0, world:height() - 1 do
					local tile = world:tile(x, y)
					local _, _, _, alpha = pixels.at(shadows, x, world:height() - 1 - y)
					local want = if tile:block():displayShadow(tile) then shade else 0
					if alpha ~= want then
						error(`the shadow at {x}, {y} is {alpha}, not {want}`)
					end
					shaded += if want > 0 then 1 else 0
					_, _, _, alpha = pixels.at(dark, x, world:height() - 1 - y)
					local darkness = world:getDarkness(x, y)
					if (alpha > 0) ~= (darkness > 0) then
						error(`the darkness at {x}, {y} is {alpha}, and the world's is {darkness}`)
					end
					darkened += if darkness > 0 then 1 else 0
				end
			end
			assert.truthy(shaded > 200 and darkened > 200, `{shaded} {darkened}`)
			for name, image in { shadows = shadows, dark = dark } do
				local on = shown.showing(image)
				assert.equal(#on, 1, name)
				local part = on[1]
				local size = world:width() * 8
				assert.near(part.Size.X, size * Space.STUDS_PER_UNIT, 1e-3, name)
				local x, y = Space.toWorld(part.CFrame.X, part.CFrame.Z)
				-- A tile's middle is where it is, so the map starts half a tile before 0.
				assert.near(x, size / 2 - 4, 1e-2, name)
				assert.near(y, size / 2 - 4, 1e-2, name)
				assert.near(part:FindFirstChildOfClass("Decal").Color3.R, 0, 1e-6, name)
			end
			assert.truthy(shown.showing(dark)[1].CFrame.Y > shown.showing(shadows)[1].CFrame.Y)

			-- A wall goes: its rows of the shadow are written again, and little moves.
			shown.frame(240, 200)
			local written = shadows.written
			world:tile(27, 52):setAir()
			shown.frame(240, 200)
			assert.equal(select(4, pixels.at(shadows, 27, world:height() - 1 - 52)), 0)
			assert.truthy(shadows.written - written <= 3 * world:width(), tostring(shadows.written - written))
		end)
	end,

	["a world's shadows and darkness drawn with fewer rectangles have the same pixels"] = function()
		with(false, nil, function(shown)
			local blocks = shown.busy.renderer.blocks
			local images, rectangles = {}, {}
			local ok, err = pcall(function()
				for n, joins in { false, true } do
					BlockRenderer.joins = joins
					Core.batch:begin()
					blocks:reload()
					local list, count = Core.batch, 0
					for i = 0, list.count - 1 do
						count += if list:kind(i) == list.SPRITE or list:kind(i) == list.QUAD then 1 else 0
					end
					rectangles[n] = count
					shown.frame(240, 200)
					images[n] = {}
					for _, frameBuffer in { blocks.shadows, blocks.dark } do
						local image = imageOf(shown, frameBuffer)
						local data = image:ReadPixelsBuffer(roblox.Vector2.zero, image.Size)
						table.insert(images[n], buffer.tostring(data))
					end
				end
			end)
			BlockRenderer.joins = false
			assert.truthy(ok, tostring(err))
			assert.truthy(images[1][1] == images[2][1], "the shadows differ")
			assert.truthy(images[1][2] == images[2][2], "the darkness differs")
			assert.truthy(rectangles[2] < rectangles[1] / 3, `{rectangles[2]} of {rectangles[1]}`)
		end)
	end,

	["the fog is an image in the rules' color, clear where the team sees"] = function()
		with(false, { waveTimer = false, fog = true, staticFog = true }, function(shown)
			for _ = 1, 5 do
				busyworld.step(shown.busy)
			end
			shown.frame(240, 360)
			local world, fog = Vars.world, shown.busy.renderer.fog
			local seen = imageOf(shown, fog.dynamicFog)
			local core = Vars.player.team:core()
			assert.equal(select(4, pixels.at(seen, core.tile.x, world:height() - 1 - core.tile.y)), 0)
			assert.equal(select(4, pixels.at(seen, 88, 1)), 255)
			local on = shown.showing(seen)
			assert.equal(#on, 1)
			local color = Vars.state.rules.dynamicColor
			local decal = on[1]:FindFirstChildOfClass("Decal")
			assert.near(decal.Color3.B, color.b, 0.01)
			assert.near(decal.Transparency, 1 - math.max(0.5, color.a), 0.01)
			-- It is drawn again now and then, not each frame.
			local writes = seen.writes
			for _ = 1, 12 do
				shown.frame(240, 360)
			end
			assert.equal(seen.writes - writes, 2)
			-- And one that asks draws it only then, to the same picture.
			local function rows(): { number }
				local out = {}
				for x = 0, world:width() - 1, 3 do
					for y = 0, world:height() - 1, 3 do
						table.insert(out, (select(4, pixels.at(seen, x, y))))
					end
				end
				return out
			end
			local before, circles, poly = rows(), 0, Fill.poly
			function Fill.poly(...: any)
				circles += 1
				poly(...)
			end
			shown.frame(240, 360)
			local each = circles
			assert.truthy(each > 0)
			circles, writes = 0, seen.writes
			FogRenderer.stands = function(frameBuffer: any): boolean
				return shown.view.images:stands(frameBuffer)
			end
			local ok, fault = pcall(function()
				for _ = 1, 12 do
					shown.frame(240, 360)
				end
			end)
			FogRenderer.stands, Fill.poly = nil, poly
			assert.truthy(ok, tostring(fault))
			assert.equal(seen.writes - writes, 2)
			assert.equal(circles, 2 * each)
			assert.equal(rows(), before)
		end)
	end,

	["a map's planet is behind all of it, and stays there"] = function()
		with(false, nil, function(shown)
			local params = PlanetParams.new()
			params.planet = Planets.gier
			-- Meshes keep the shader they were made with, and busyworld has made others. The rest take a while to make.
			local visible = {}
			for _, planet in Vars.content:planets() do
				visible[planet] = planet.visible
				planet.visible = planet == Planets.gier or planet == Planets.sun
				if planet.visible then
					planet:load()
				end
			end
			Vars.state.rules.planetBackground = params
			-- Renderer.init makes it.
			Vars.renderer.planets = PlanetRenderer.new()
			shown.frame(200, 160, 1)
			for planet, was in visible do
				planet.visible = was
			end
			local buffer = Vars.renderer.backgroundBuffer
			assert.equal(buffer:getWidth(), WIDTH)
			local function behind(): any
				local out = nil
				for _, part in shown.parts() do
					local gui = part:FindFirstChildOfClass("SurfaceGui")
					if gui ~= nil and gui:FindFirstChild("Background") ~= nil then
						assert.equal(out, nil)
						out = part
					end
				end
				return out
			end
			local part = behind()
			assert.truthy(part ~= nil and up(part))
			-- As wide as the camera sees, and square.
			assert.near(part.Size.X, WIDTH * Space.STUDS_PER_UNIT, 0.01)
			assert.near(part.Size.Z, WIDTH * Space.STUDS_PER_UNIT, 0.01)
			for _, other in shown.parts() do
				assert.truthy(other == part or other.CFrame.Y < 0 or other.CFrame.Y > part.CFrame.Y)
			end
			assert.truthy(next(shown.service.meshes) ~= nil)
			-- It is drawn once, and goes where the camera does.
			local at = part.CFrame.Position
			shown.frame(240, 160, 1)
			assert.equal(Vars.renderer.backgroundBuffer, buffer)
			assert.equal(behind(), part)
			assert.near(part.CFrame.X - at.X, 40 * Space.STUDS_PER_UNIT, 1e-3)
			-- Nothing behind a menu, and it is there again afterwards.
			shown.view:hide(shown.busy.list)
			assert.equal(behind(), nil)
			shown.frame(240, 160, 1)
			assert.truthy(behind() ~= nil)
		end)
	end,

	["a shield has a border, and a unit's own is clear in the middle and strong at the rim"] = function()
		with(false, nil, function(shown)
			local world = Vars.world
			local projector = world:build(50, 40)
			projector.broken, projector.radscl, projector.hit = false, 1, 0
			local radius = projector:realRadius()
			local unit = Vars.content:unit("dagger"):create(projector.team)
			unit:set(330, 200)
			unit:add()
			unit.shieldAlpha = 1
			shown.frame(projector.x, projector.y, 4)
			local around = 0
			for _, part in shown.parts() do
				local x, y = Space.toWorld(part.CFrame.X, part.CFrame.Z)
				local far = math.sqrt((x - projector.x) ^ 2 + (y - projector.y) ^ 2)
				-- Two of the screen's pixels wide, and as solid as a border is.
				if up(part) and part.Transparency < 0.01 and far > radius * 0.8 then
					local wide = math.min(part.Size.X, part.Size.Z) / Space.STUDS_PER_UNIT
					if math.abs(wide - 0.5) < 1e-3 then
						around += math.max(part.Size.X, part.Size.Z) / Space.STUDS_PER_UNIT
					end
				end
			end
			-- Each side goes on past both its corners, as far as the border is wide.
			assert.near(around, 6 * (radius + 2 * 0.5), 1)
			local on = nil
			for _, part in shown.parts() do
				local x, y = Space.toWorld(part.CFrame.X, part.CFrame.Z)
				local size = unit.hitSize * 2.6 * Space.STUDS_PER_UNIT
				if
					math.abs(x - unit.x) < 0.01
					and math.abs(y - unit.y) < 0.01
					and math.abs(part.Size.X - size) < 1e-2
				then
					on = part
				end
			end
			assert.truthy(on ~= nil, "the unit's shield is one image")
			local rim = shown.view.sprites.options.discs:get("rim")
			assert.equal(shown.showing(rim)[1], on)
			assert.truthy(select(4, pixels.at(rim, 64, 64)) < 5)
			assert.truthy(select(4, pixels.at(rim, 125, 64)) > 240)
			assert.equal(select(4, pixels.at(rim, 1, 1)), 0)
		end)
	end,

	["a unit that is hit flashes white"] = function()
		with(true, nil, function(shown)
			local unit = Vars.content:unit("dagger"):create(Vars.player.team)
			unit:set(330, 200)
			unit:add()
			local body = Vars.content:unit("dagger").region.texture.name
			-- How solid the white parts of the unit's body are.
			local function flash(): number
				shown.frame(330, 200)
				local image = nil
				for _, kept in shown.view.whites.kept do
					image = if kept.name == body then kept.image else image
				end
				local on = if image ~= nil then shown.showing(image) else {}
				return if #on == 0 then 0 else 1 - on[1]:FindFirstChildOfClass("Decal").Transparency
			end
			assert.equal(flash(), 0)
			unit.hitTime = 1
			-- The first frame asks for the images.
			flash()
			assert.near(flash(), 1, 0.01)
			unit.hitTime = 0.5
			assert.near(flash(), 0.5, 0.01)
			unit.hitTime = 0
			assert.equal(flash(), 0)
		end)
	end,

	["the dark is one image over what is seen, lit where the renderer's lights are"] = function()
		with(false, nil, function(shown)
			Vars.state.rules.lighting = true
			Vars.state.rules.ambientLight = Color.valueOf("000000cc")
			local lights, cast = shown.busy.renderer.lights, 0
			local draw = lights.draw
			lights.draw = function(self: any)
				self:add(204, 204, 60, Color.valueOf("ff0000"), 1)
				self:line(300, 160, 340, 160, 20, Color.valueOf("00ff00"), 1)
				cast = self.circleIndex
				draw(self)
			end
			shown.frame(240, 200)
			assert.truthy(cast >= 1)
			local drawn = shown.view.lights
			local image, x, y, width, height = drawn:shown()
			local on = shown.showing(image)
			assert.equal(#on, 1)
			local part = on[1]
			assert.near(part.Size.X, width * Space.STUDS_PER_UNIT, 1e-3)
			assert.near(part.Size.Z, height * Space.STUDS_PER_UNIT, 1e-3)
			local px, py = Space.toWorld(part.CFrame.X, part.CFrame.Z)
			assert.near(px, x, 1e-2)
			assert.near(py, y, 1e-2)
			assert.truthy(
				x - width / 2 <= 80 and x + width / 2 >= 400 and y - height / 2 <= 110 and y + height / 2 >= 290
			)
			local function at(wx: number, wy: number): (number, number, number, number)
				local cell = drawn.map.cell
				return pixels.at(image, (wx - x + width / 2) // cell, (y + height / 2 - wy) // cell)
			end
			local r, g, _, a = at(204, 204)
			assert.truthy(r > 230 and g < 30 and a < 20, `{r} {g} {a}`)
			r, g, _, a = at(320, 164)
			assert.truthy(g > 200 and r < 30 and a < 50, `{r} {g} {a}`)
			-- Beside the line, and past its end.
			assert.truthy(select(4, at(320, 188)) > 200)
			assert.truthy(select(4, at(372, 160)) > 200)
			-- Drawn every other frame, and at once where the camera has gone.
			local writes = image.writes
			for _ = 1, 4 do
				shown.frame(240, 200)
			end
			assert.equal(image.writes - writes, 2)
			assert.equal(#shown.showing(image), 1)
			shown.frame(500, 200)
			shown.frame(240, 200)
			assert.equal(image.writes - writes, 4)
		end)
	end,

	["lights that are worked out before the world is shown are the same, and show with it"] = function()
		with(false, nil, function(shown)
			Vars.state.rules.lighting = true
			Vars.state.rules.ambientLight = Color.valueOf("000000cc")
			local lights = shown.busy.renderer.lights
			local draw, red = lights.draw, 0
			lights.draw = function(self: any)
				for i = 0, 39 do
					self:add(
						100 + i * 7,
						150 + i % 5 * 20,
						60,
						Color.valueOf(if i < red then "ff0000" else "00ff00"),
						1
					)
				end
				self:line(300, 160, 340, 160, 20, Color.valueOf("0000ff"), 1)
				draw(self)
			end
			-- What is shown after a frame that has all of it at once, or that waits.
			local waits = 0
			local function picture(waiting: boolean): string
				-- From somewhere else, so that they are drawn whatever the frame before did.
				shown.wait = nil
				shown.frame(500, 200)
				local image = shown.view.lights:shown()
				local writes = image.writes
				if waiting then
					shown.wait = function()
						waits += 1
						-- These lights belong to the frame that isn't shown yet.
						assert.equal(image.writes, writes)
					end
				end
				shown.frame(240, 200)
				local own, x, y = shown.view.lights:shown()
				assert.equal(own, image)
				assert.equal(image.writes, writes + 1)
				assert.equal(#shown.showing(image), 1)
				local out = { `{x} {y}` }
				for py = 0, image.Size.Y - 1, 3 do
					for px = 0, image.Size.X - 1, 3 do
						table.insert(out, table.concat({ pixels.at(image, px, py) }, " "))
					end
				end
				return table.concat(out, ",")
			end
			local last = ""
			for round = 1, 3 do
				red = round * 10
				local whole = picture(false)
				assert.truthy(whole ~= last)
				assert.truthy(picture(true) == whole, `round {round}`)
				last = whole
			end
			assert.truthy(waits >= 9, tostring(waits))
		end)
	end,

	["without an image for the lights, the dark is a rectangle"] = function()
		with(false, nil, function(shown)
			Vars.state.rules.lighting = true
			Vars.state.rules.ambientLight = Color.valueOf("000000cc")
			shown.frame(240, 200)
			local before = #shown.showing(shown.view.lights:shown())
			assert.equal(before, 1)
			shown.view.lights.images = setmetatable({}, {
				__index = function(): any
					return {}
				end,
			})
			shown.frame(240, 200)
			local dark = 0
			for _, part in shown.parts() do
				local decal = part:FindFirstChildOfClass("Decal")
				if up(part) and math.abs(part.Size.X - 320 * Space.STUDS_PER_UNIT) < 1e-3 then
					assert.near(if decal ~= nil then decal.Transparency else part.Transparency, 0.2, 0.01)
					dark += 1
				end
			end
			assert.equal(dark, 1)
		end)
	end,

	["the dark goes on beyond what the last picture saw, for a camera that zooms out before the next"] = function()
		with(false, nil, function(shown)
			Vars.state.rules.lighting = true
			Vars.state.rules.ambientLight = Color.valueOf("000000cc")
			local function covered(where: string)
				shown.frame(240, 200, 8)
				local spans = {}
				for _, part in shown.parts() do
					local decal = part:FindFirstChildOfClass("Decal")
					local alpha = 1 - (if decal ~= nil then decal.Transparency else part.Transparency)
					local x, y = Space.toWorld(part.CFrame.X, part.CFrame.Z)
					if up(part) and math.abs(alpha - 0.8) < 0.01 then
						table.insert(spans, {
							x - part.Size.X / Space.STUDS_PER_UNIT / 2,
							x + part.Size.X / Space.STUDS_PER_UNIT / 2,
							y - part.Size.Z / Space.STUDS_PER_UNIT / 2,
							y + part.Size.Z / Space.STUDS_PER_UNIT / 2,
						})
					end
				end
				-- 160 by 90 is seen. Three times that is dark, and nowhere twice.
				for dx = -235, 235, 5 do
					for dy = -130, 130, 5 do
						local x, y, on = 240 + dx + 0.3, 200 + dy + 0.3, 0
						for _, span in spans do
							on += if x > span[1] and x < span[2] and y > span[3] and y < span[4] then 1 else 0
						end
						local own, mx, my, width, height = shown.view.lights:shown()
						if own ~= nil and math.abs(x - mx) < width / 2 and math.abs(y - my) < height / 2 then
							on += 1
						end
						assert.equal(on, 1, `{where}: {dx}, {dy}`)
					end
				end
			end
			covered("an image")
			shown.view.lights.images = setmetatable({}, {
				__index = function(): any
					return {}
				end,
			})
			covered("a rectangle")
		end)
	end,

	["the stage shows the game, with the camera where a shake put it, and a menu without it"] = function()
		with(false, nil, function(shown)
			local camera: any = { ViewportSize = roblox.Vector2.new(WIDTH, HEIGHT) }
			local folder = roblox.Instance.new("Folder")
			local atlas, seen = Core.atlas, Core.camera
			local stage = shown.host.load("roblox/client/Stage").new(camera, folder)
			-- They are the game's here.
			Core.atlas, Core.camera = atlas, seen
			local renderer = Vars.renderer
			local draws = 0
			renderer.update = function()
				if not Vars.state:isMenu() then
					draws += 1
					busyworld.look(240, 200, 4)
					Core.camera.position:add(3, -2)
					renderer:draw()
					Core.camera.position:sub(3, -2)
				end
			end
			-- Drawn before the first frame, as a world that loads does: into the frame.
			renderer.blocks:reload()
			stage:game()
			assert.equal(draws, 1)
			local x, y = Space.toWorld(camera.CFrame.X, camera.CFrame.Z)
			assert.near(x, 243, 1e-2)
			assert.near(y, 198, 1e-2)
			assert.near(camera.CFrame.Y, (Space.camera(180)), 0.1)
			local sprites = folder:FindFirstChild("Sprites")
			assert.truthy(#sprites:GetChildren() > 100)
			local shadows = stage.view.images:find(renderer.blocks.shadows:getTexture())
			local world = Vars.world
			assert.truthy(select(4, pixels.at(shadows, 27, world:height() - 1 - 52)) > 0)

			local state = Vars.state:getState()
			Vars.state:set(require("../../src/core/core/GameState").State.menu)
			stage:game()
			assert.equal(#sprites:GetChildren(), 0)
			Vars.state:set(state)
			stage:game()
			assert.truthy(#sprites:GetChildren() > 100)
			-- Its sprites, the floor's two folders, and the black below.
			assert.equal(#folder:GetChildren(), 4)
		end)
	end,

	["a core far up is as large on the screen as ever, and nothing is larger than Roblox can show"] = function()
		with(false, nil, function(shown)
			local wide, high = 1920, 1080
			local camera: any = { ViewportSize = roblox.Vector2.new(wide, high) }
			local folder = roblox.Instance.new("Folder")
			local atlas, seen, assets = Core.atlas, Core.camera, Core.assets
			local stage = shown.host.load("roblox/client/Stage").new(camera, folder)
			Core.atlas, Core.camera = atlas, seen
			local clouds = Texture.new("clouds.png", 256, 256)
			clouds:setWrap(Texture.TextureWrap["repeat"])
			local renderer, rules = Vars.renderer, Vars.state.rules
			local core = Vars.player.team:core()
			local ok, why = pcall(function()
				stage.assets.assets = setmetatable({}, {
					__index = function(_all: any, name: any): any
						return { image = `rbxassetid://{name}`, width = 32, height = 32 }
					end,
				})
				Core.assets = setmetatable({
					get = function(): any
						return clouds
					end,
				}, { __index = assets })
				rules.cloudColor:set(0.5, 0.3, 0.8, 0.5)
				core.cloudSeed = 0.3
				renderer.launchAnimator, renderer.launching = core, false
				renderer.update = function()
					renderer.camerascale = core:zoomLaunch()
					Core.camera.position:set(core)
					Core.camera.width, Core.camera.height = wide / renderer.camerascale, high / renderer.camerascale
					renderer:draw()
				end
				for _, part in { 1, 0.95, 0.9, 0.85, 0.7, 0.2 } do
					renderer.landTime = core:launchDuration() * part
					stage:game()
					-- Roblox takes no more than these, and makes what is given it as large as that.
					assert.truthy(camera.FieldOfView <= 120, `{part}: {camera.FieldOfView} degrees`)
					local across = high / (2 * camera.CFrame.Y * math.tan(math.rad(camera.FieldOfView) / 2))
					local cores, largest = 0, 0
					for _, object in folder:GetDescendants() do
						if not object:IsA("BasePart") or object.CFrame.Y < -2 then
							continue
						end
						largest = math.max(largest, object.Size.X, object.Size.Z)
						if textureOf(object) == `rbxassetid://{core.block.name}` then
							-- Four pixels to a world unit, however far away.
							local size = core.block.region.width * core.block.region:scl()
							cores += if math.abs(object.Size.X * across - size * 4) < 0.5 then 1 else 0
						elseif object.Name == "Ground" then
							assert.truthy(object.Size.X * across >= wide, `{part}: black for {object.Size.X * across}`)
						end
					end
					assert.truthy(largest <= 2048, `{part}: {largest} studs`)
					assert.truthy(cores > 0, `{part}: no core of its size`)
				end
			end)
			renderer.update, renderer.launchAnimator, renderer.landTime = nil, nil, 0
			rules.cloudColor:set(0, 0, 0, 0)
			Core.assets = assets
			if not ok then
				error(why, 0)
			end
		end)
	end,

	["the world rests in every other frame, if nothing calls for it"] = function()
		with(false, nil, function(shown)
			local camera: any = { ViewportSize = roblox.Vector2.new(WIDTH, HEIGHT) }
			local folder = roblox.Instance.new("Folder")
			local atlas, seen, input, graphics = Core.atlas, Core.camera, Core.input, Core.graphics
			local stage = shown.host.load("roblox/client/Stage").new(camera, folder)
			Core.atlas, Core.camera = atlas, seen
			local pressed, seconds = 0, 1 / 60
			Core.input = setmetatable({
				getKeyboard = function(): any
					return { justPressed = { size = pressed }, justReleased = { size = 0 }, axes = { size = 0 } }
				end,
			}, { __index = input })
			Core.graphics = setmetatable({
				getDeltaTime = function(): number
					return seconds
				end,
			}, { __index = graphics })
			local renderer, delta = Vars.renderer, Time.delta
			local class = getmetatable(renderer)
			local draw = class.draw
			local drawn: { number }, margins: { number } = {}, {}
			local x, scale = 240, 4
			local ok, why = pcall(function()
				class.draw = function(self: any)
					table.insert(drawn, Time.delta)
					table.insert(margins, Core.camera.margin)
					draw(self)
				end
				renderer.update = function()
					busyworld.look(x, 200, scale)
					renderer:draw()
				end
				-- Which of so many frames draw the world, as 1 and 0.
				local function frames(count: number, each: (() -> ())?): string
					local out = ""
					for _ = 1, count do
						if each ~= nil then
							each()
						end
						local before = #drawn
						Time.delta = 1
						stage:game()
						assert.equal(Time.delta, 1)
						assert.equal(Core.camera.margin, 0)
						assert.equal(stage.rests, #drawn == before)
						assert.near((Space.toWorld(camera.CFrame.X, camera.CFrame.Z)), x, 1e-2)
						out ..= if stage.rests then "0" else "1"
					end
					return out
				end
				-- Until its floor is baked, it is drawn.
				for _ = 1, 200 do
					frames(1)
				end
				if stage.rests then
					frames(1)
				end
				assert.equal(stage.rests, false)
				table.clear(drawn)
				assert.equal(frames(8), "01010101")
				-- It hears of the ticks that went by.
				assert.equal(drawn, { 2, 2, 2, 2 })

				-- A unit goes on meanwhile, with all that it drew.
				local unit: any = nil
				for _, other in Groups.unit do
					unit = other
				end
				unit:set(240, 200)
				frames(if stage.rests then 1 else 2)
				local slots, by = stage.view.sprites.ownedSlots, stage.view.sprites.ownedBy
				local own, places = {}, {}
				for n, slot in slots do
					if stage.view.sprites.entities[by[n]] == unit then
						table.insert(own, slot)
						table.insert(places, slot.x)
					end
				end
				assert.truthy(#own > 2)
				unit.x += 2
				assert.equal(frames(1), "0")
				for n, slot in own do
					assert.near(slot.x, places[n] + 2, 1e-4)
				end
				frames(1)

				-- A press has it at once.
				pressed = 1
				assert.equal(frames(2), "11")
				pressed = 0
				assert.equal(frames(2), "01")
				-- So has a camera that goes further than was drawn. While it moves, more is.
				x += 5
				assert.equal(frames(1), "1")
				table.clear(margins)
				assert.equal(
					frames(6, function()
						x += 5
					end),
					"010101"
				)
				assert.equal(margins, { 10, 10, 10 })
				frames(1)
				-- In the dark and in rain too: what they draw reaches as far. A sky doesn't, so it is drawn in each.
				local rules = Vars.state.rules
				local Weather: any = require("../../src/core/type/Weather")
				local function moving(): string
					frames(if stage.rests then 1 else 2)
					-- The first is further than was drawn.
					x += 5
					assert.equal(frames(1), "1")
					table.clear(margins)
					return frames(6, function()
						x += 5
					end)
				end
				rules.lighting = true
				rules.ambientLight.a = 0.5
				rules.weather:add(Weather.WeatherEntry.new(Vars.content:weather("rain")))
				assert.equal(moving(), "010101")
				assert.equal(margins, { 10, 10, 10 })
				assert.equal(stage.bound, false)
				rules.lighting = false
				rules.weather:clear()
				rules.planetBackground = {}
				local kept = renderer.drawBackground
				renderer.drawBackground = function() end
				local skied = moving()
				renderer.drawBackground = kept
				rules.planetBackground = nil
				assert.equal(skied, "111111")
				assert.equal(margins, { 0, 0, 0, 0, 0, 0 })
				frames(1)
				x += 30
				assert.equal(frames(1), "1")
				frames(2)
				-- A view that grows.
				scale = 3
				assert.equal(frames(1), "1")
				frames(1)
				-- So does a slow client, whose frames are as long as what it did in the last one. From a start at 12 a second,
				-- all of them drawn, one that takes 80 ms to draw and 40 to rest has 17.
				seconds = 1 / 12
				-- The view that grew has its floor baked first.
				for _ = 1, 50 do
					frames(1)
				end
				if stage.rests then
					frames(1)
				end
				for _, full in { 0.08, 0.4 } do
					local time, out = 0, ""
					for _ = 1, 20 do
						out ..= frames(1)
						seconds = if stage.rests then full / 2 else full
						time += seconds
					end
					assert.equal(out, string.rep("01", 10))
					assert.near(time, full * 15, 1e-9)
					-- A frame that hangs, even for long, doesn't end that.
					seconds = 5
					assert.equal(frames(2), "01")
					seconds = full
					assert.equal(frames(6), "010101")
				end
			end)
			class.draw = draw
			renderer.update, Time.delta, Core.input, Core.graphics = nil, delta, input, graphics
			if not ok then
				error(why, 0)
			end
		end)
	end,

	["a slow client's world waits for more of the game's frames, and what glides goes on in each"] = function()
		with(false, nil, function(shown)
			local camera: any = { ViewportSize = roblox.Vector2.new(WIDTH, HEIGHT) }
			local folder = roblox.Instance.new("Folder")
			local atlas, seen, input = Core.atlas, Core.camera, Core.input
			local stage = shown.host.load("roblox/client/Stage").new(camera, folder)
			local Slow, Turns = shown.host.load("roblox/client/Slow"), shown.host.load("roblox/client/Turns")
			Core.atlas, Core.camera = atlas, seen
			local pressed = 0
			-- Nothing in hand.
			local none = { size = 0 }
			local hand: any = { block = nil, commandRect = false, selectPlans = none, linePlans = none }
			Core.input = setmetatable({
				getKeyboard = function(): any
					return { justPressed = { size = pressed }, justReleased = { size = 0 }, axes = { size = 0 } }
				end,
			}, { __index = input })
			local renderer, delta, control = Vars.renderer, Time.delta, Vars.control
			local class = getmetatable(renderer)
			local draw = class.draw
			local drawn: { number }, right = {}, true
			-- In which frames calm units have their update: 1, or 0 for those in which they go without.
			local units, update = "", FarUnits.update
			-- Before each picture whoever was passed over goes where it belongs.
			local settled, settle = 0, FarUnits.settle
			local x, goes = 240, 0
			local unit: any = nil
			for _, other in Groups.unit do
				unit = other
			end
			local ok, why = pcall(function()
				Vars.control = { input = hand, sound = control.sound }
				setmetatable(hand, {
					__index = function(_: any, key: string): any
						return if key == "block" or key == "mode" then nil else control.input[key]
					end,
				})
				function FarUnits.update(_: any, rests: boolean?)
					units ..= if rests == nil then "." elseif rests then "0" else "1"
				end
				function FarUnits.settle()
					settled += 1
				end
				class.draw = function(self: any)
					table.insert(drawn, Time.delta)
					draw(self)
				end
				renderer.update = function()
					busyworld.look(x, 200, 4)
					renderer:draw()
				end
				local function frames(count: number): string
					local out = ""
					for _ = 1, count do
						x += goes
						local before, awaited, settledBefore = #drawn, Turns.draws, settled
						Time.delta = 4
						Turns.updateUnits()
						stage:game()
						assert.equal(stage.rests, #drawn == before)
						assert.equal(settled > settledBefore, not stage.rests)
						-- The camera is where it is now, whether the world is drawn or not.
						assert.near((Space.toWorld(camera.CFrame.X, camera.CFrame.Z)), x, 1e-2)
						-- What has its update as the world is drawn, as bullets, has it in that frame.
						right = right and (stage.rests or awaited)
						out ..= if stage.rests then "0" else "1"
					end
					return out
				end
				for _ = 1, 200 do
					frames(1)
				end
				if stage.rests then
					frames(1)
				end
				right = true
				assert.equal(frames(4), "0101")
				local function untilDrawn()
					for _ = 1, 4 do
						if frames(1) == "1" then
							return
						end
					end
					error("it waits for too long")
				end
				for _ = 1, 300 do
					Slow.cost(true, 0.04)
					Slow.cost(false, 0.02)
				end
				local function late(seconds: number)
					for _ = 1, seconds * 20 do
						Slow.frame(1 / 15, 0.036, 0.06)
					end
				end
				late(1.2)
				table.clear(drawn)
				assert.equal(units:sub(-4), "....")
				frames(3)
				table.clear(drawn)
				units = ""
				assert.equal(frames(9), "001001001")
				-- They have it in the last frame before each picture.
				assert.equal(units, "010010010")
				-- It hears of all the ticks that went by.
				assert.equal(drawn, { 12, 12, 12 })
				late(1.2)
				units = ""
				assert.equal(frames(8), "00010001")
				assert.equal(units, "00100010")
				assert.truthy(right, "an update for the picture came after it")

				-- A camera that goes along sees what was drawn beyond the view for it.
				goes = 2
				untilDrawn()
				assert.equal(frames(8), "00010001")
				goes = 0

				-- A unit goes on in each of them, with all that it drew.
				unit:set(240, 200)
				untilDrawn()
				local sprites = stage.view.sprites
				local own, places = {}, {}
				for n, slot in sprites.ownedSlots do
					if sprites.entities[sprites.ownedBy[n]] == unit then
						table.insert(own, slot)
						table.insert(places, slot.x)
					end
				end
				assert.truthy(#own > 2)
				for i = 1, 3 do
					unit.x += 2
					assert.equal(frames(1), "0")
					for n, slot in own do
						assert.near(slot.x, places[n] + 2 * i, 1e-4)
					end
				end

				-- What is pressed is drawn at once, and what is in hand as often as ever.
				assert.equal(frames(3), "100")
				pressed = 1
				assert.equal(frames(1), "1")
				pressed = 0
				assert.equal(frames(4), "0001")
				hand.block = {}
				assert.equal(frames(4), "0101")
				hand.block = nil
				assert.equal(frames(4), "0001")

				-- It hears once what each of the game's frames cost, and whether that drew the world.
				local heard: { any } = {}
				local cost = Slow.cost
				Slow.cost = function(draws: boolean, seconds: number)
					table.insert(heard, draws)
					table.insert(heard, seconds)
				end
				local pace =
					{ clock = 0, time = 0, seconds = 0, sliced = true, cost = 0.03, typical = 0.03, apart = 0.06 }
				stage.pace = pace
				stage:between(0.01, 1)
				stage:between(0.01, 1.01)
				frames(1)
				pace.cost = 0.02
				stage:between(0.01, 1.02)
				Slow.cost = cost
				assert.equal(heard, { true, 0.03, false, 0.02 })

				-- Turrets look for better targets less often from half of the load on, and not only while frames hold more time (Longer).
				local Stage, on, forced, was = getmetatable(stage).__index, Load.on, Load.forced, Turrets.late
				local net, marks = Vars.net, OverlayRenderer.apart
				Vars.net = {
					client = function(): boolean
						return true
					end,
				}
				local function looks(apart: number, level: number): boolean
					Load.on, Load.forced, pace.apart = true, level, apart
					stage:between(0.01, 1.03)
					return Turrets.late
				end
				local seldom = { looks(0.03, 0), looks(0.03, 0.4), looks(0.03, 0.5), looks(0.03, 0.4), looks(0.05, 0) }
				-- And there are fewer marks around the player.
				local ways = {}
				for i, level in { 0, 0.4, 0.5, 1, 0 } do
					looks(0.03, level)
					ways[i] = OverlayRenderer.apart
				end
				looks(0.02, 0)
				Stage.LATE = math.huge
				table.insert(seldom, looks(0.03, 1))
				Stage.LATE = 0.5
				Load.on, Load.forced, Turrets.late, Vars.net = on, forced, was, net
				OverlayRenderer.apart = marks
				Load.reset()
				assert.equal(ways, { 2, 2, 4, 4, 2 })
				assert.equal(seldom, { false, false, true, false, true, false })
			end)
			Slow.reset()
			FarUnits.update, FarUnits.settle = update, settle
			class.draw = draw
			renderer.update, Time.delta, Core.input, Vars.control = nil, delta, input, control
			if not ok then
				error(why, 0)
			end
		end)
	end,

	["a world that is drawn in slices is shown at once when it is all there, and what glides goes on meanwhile"] = function()
		with(false, nil, function(shown)
			local camera: any = { ViewportSize = roblox.Vector2.new(WIDTH, HEIGHT) }
			local folder = roblox.Instance.new("Folder")
			local atlas, seen = Core.atlas, Core.camera
			local stage = shown.host.load("roblox/client/Stage").new(camera, folder)
			Core.atlas, Core.camera = atlas, seen
			local Breaks = shown.host.load("roblox/client/Breaks")
			local FRAME = 1 / 60
			local pace = { clock = 0, time = 0, seconds = FRAME, sliced = true }
			stage.pace = pace
			local renderer, delta, sees, input = Vars.renderer, Time.delta, DrawList.sees, Core.input
			Core.input = setmetatable({
				getKeyboard = function(): any
					return { justPressed = { size = 0 }, justReleased = { size = 0 }, axes = { size = 0 } }
				end,
			}, { __index = input })
			local unit: any = nil
			for _, other in Groups.unit do
				unit = other
			end
			local x, waits = 240, 0
			-- Where every part is, and what moved since an earlier time, of what the unit owns and of the rest.
			local function places(): { [any]: any }
				local out = {}
				for _, part in folder:FindFirstChild("Sprites"):GetChildren() do
					out[part] = part.CFrame
				end
				return out
			end
			-- So many as have another place, are new or are gone.
			local function changes(before: { [any]: any }): number
				local count = 0
				local now = places()
				for part, at in now do
					count += if before[part] ~= at then 1 else 0
				end
				for part in before do
					count += if now[part] == nil then 1 else 0
				end
				return count
			end
			local function owns(): number
				local sprites, count = stage.view.sprites, 0
				for n = 1, sprites.ownedCount do
					count += if sprites.entities[sprites.ownedBy[n]] == unit then 1 else 0
				end
				return count
			end
			-- One of the game's frames, that waits wherever it can. meanwhile runs as often as it does.
			local function frame(meanwhile: (() -> ())?)
				pace.clock = pace.time
				local thread = coroutine.create(function()
					stage:game()
				end)
				Breaks.resume(thread, -1)
				while coroutine.status(thread) ~= "dead" do
					assert.truthy(Breaks.waits(thread))
					waits += 1
					if meanwhile ~= nil then
						meanwhile()
					end
					Breaks.resume(thread, -1)
				end
			end
			local function screen()
				pace.time += FRAME
				stage:between(FRAME, pace.time)
			end
			local ok, why = pcall(function()
				DrawList.sees = function(): boolean
					Breaks.slice()
					return true
				end
				Threads.setSlice(Breaks.slice)
				Time.delta = 1
				renderer.update = function()
					busyworld.look(x, 200, 4)
					renderer:draw()
				end
				unit:set(240, 200)
				-- Until its floor is baked, it is drawn in each.
				for _ = 1, 200 do
					frame()
					screen()
				end
				if not stage.rests then
					frame()
				end
				for _ = 1, 20 do
					screen()
				end
				assert.truthy(owns() > 2)

				-- Everything is elsewhere, and is drawn.
				unit.x += 3
				x += 2
				for _, other in Groups.unit do
					if other ~= unit then
						other.x += 40
						other.y += 40
					end
				end
				local before = places()
				local wasX = Space.toWorld(camera.CFrame.X, camera.CFrame.Z)
				waits = 0
				local frames, most = 0, 0
				frame(function()
					frames += 1
					-- Nothing of the new picture is there.
					if frames == 1 then
						assert.equal(changes(before), 0)
					end
					screen()
					local nowX = Space.toWorld(camera.CFrame.X, camera.CFrame.Z)
					most = math.max(most, nowX - wasX)
				end)
				assert.truthy(waits >= 5, `it waited {waits} times`)
				-- The camera went on, evenly and not too far, and is not where the game has it before its time.
				assert.truthy(most > 0 and most <= 2 + 1e-2, tostring(most))

				-- Once it is there, all of it is where the glides have it, and in the end where the game does.
				for _ = 1, 40 do
					screen()
				end
				local glided = places()
				local entities = stage.view.sprites
				for n = 1, entities.entityCount do
					local entity = entities.entities[n]
					assert.near(entities.entityX[n], entity.x, 0.1)
					assert.near(entities.entityY[n], entity.y, 0.1)
				end
				-- A stage without slices shows the same.
				stage.view.sprites:destroy()
				stage.pace = nil
				stage.last.renderer = nil
				stage:game()
				if stage.rests then
					stage:game()
				end
				local function sorted(all: { [any]: any }): { string }
					local out = {}
					for _, at in all do
						if at.Y > 0 and at.UpVector.Y > -0.5 then
							table.insert(out, string.format("%.1f %.1f", at.X, at.Z))
						end
					end
					table.sort(out)
					return out
				end
				local gliding, whole = sorted(glided), sorted(places())
				assert.equal(#gliding, #whole)
				assert.equal(gliding, whole)

				-- A menu that comes shows nothing of the world, whatever the screen's frames do.
				stage.pace = pace
				local state = Vars.state:getState()
				Vars.state:set(require("../../src/core/core/GameState").State.menu)
				frame(screen)
				screen()
				assert.equal(#folder:FindFirstChild("Sprites"):GetChildren(), 0)
				assert.equal({ stage.glides.count, stage:sees() == nil }, { 0, true } :: any)
				Vars.state:set(state)
			end)
			renderer.update, Time.delta, DrawList.sees, Core.input = nil, delta, sees, input
			Threads.setSlice(nil)
			if not ok then
				error(why, 0)
			end
		end)
	end,

	["a picture is worked out in slices only if it doesn't fit into one and nobody waits for it"] = function()
		with(false, nil, function(shown)
			local camera: any = { ViewportSize = roblox.Vector2.new(WIDTH, HEIGHT) }
			local atlas, seen = Core.atlas, Core.camera
			local stage = shown.host.load("roblox/client/Stage").new(camera, roblox.Instance.new("Folder"))
			Core.atlas, Core.camera = atlas, seen
			local Breaks = shown.host.load("roblox/client/Breaks")
			local View = shown.host.load("roblox/client/render/WorldView")
			local pace: any = { clock = 0, time = 0, seconds = 1 / 60, sliced = true }
			stage.pace = pace
			local renderer, delta, show, later = Vars.renderer, Time.delta, View.show, View.LATER
			-- Whether the world was shown in the game's last frame, and in slices.
			local slices: boolean? = nil
			View.show = function(self: any, list: any, width: number, margin: number?, how: any): any
				slices = how ~= nil
				return show(self, list, width, margin, how)
			end
			-- One of the game's frames that shows the world, in slices of so many seconds.
			local function frame(seconds: number): boolean?
				slices = nil
				for _ = 1, 4 do
					pace.time += 1 / 60
					pace.clock = pace.time
					-- It is drawn, whatever was there before.
					stage.last.renderer = nil
					local thread = coroutine.create(function()
						stage:game()
					end)
					repeat
						Breaks.resume(thread, os.clock() + seconds)
					until coroutine.status(thread) == "dead"
					if slices ~= nil then
						return slices
					end
				end
				return nil
			end
			local ok, why = pcall(function()
				Time.delta = 1
				renderer.update = function()
					busyworld.look(240, 200, 4)
					renderer:draw()
				end
				frame(100)
				-- It takes some time, and a slice may have less or more than that.
				stage.took = 5
				assert.equal(frame(1), true)
				stage.took = 5
				assert.equal(frame(100), false)
				-- What the player pressed comes at once, and so does everything as somebody compares.
				stage.took = 5
				pace.hurries = "heard"
				assert.equal(frame(1), false)
				stage.took, pace.hurries = 5, nil
				View.LATER = false
				assert.equal(frame(1), false)
				View.LATER = true
				stage.took = 5
				assert.equal(frame(1), true)
				-- It learns what one takes, without what it waits.
				for _ = 1, 40 do
					frame(1)
				end
				assert.truthy(stage.took > 0 and stage.took < 1, tostring(stage.took))
			end)
			View.show, View.LATER, renderer.update, Time.delta = show, later, nil, delta
			if not ok then
				error(why, 0)
			end
		end)
	end,

	["a core that lands is seen at the zoom that it was drawn for, until it is drawn for the next"] = function()
		with(false, nil, function(shown)
			local camera: any = { ViewportSize = roblox.Vector2.new(WIDTH, HEIGHT) }
			local folder = roblox.Instance.new("Folder")
			local atlas, seen, assets = Core.atlas, Core.camera, Core.assets
			local stage = shown.host.load("roblox/client/Stage").new(camera, folder)
			Core.atlas, Core.camera = atlas, seen
			local clouds = Texture.new("clouds.png", 256, 256)
			clouds:setWrap(Texture.TextureWrap["repeat"])
			-- Four of the screen's frames to one of the game's.
			local FRAME = 1 / 60
			local pace = { clock = 0, time = 0, seconds = FRAME, sliced = true }
			stage.pace = pace
			local renderer, delta, rules = Vars.renderer, Time.delta, Vars.state.rules
			local core = Vars.player.team:core()
			-- How much of the world the camera sees from top to bottom, and how high the clouds are.
			local function sees(): number
				return 2 * camera.CFrame.Y * math.tan(math.rad(camera.FieldOfView) / 2) / Space.STUDS_PER_UNIT
			end
			local function covers(): number
				local most = 0
				for _, part in folder:FindFirstChild("Sprites"):GetChildren() do
					if part:FindFirstChildOfClass("Texture") ~= nil and up(part) then
						most = math.max(most, part.Size.Z / Space.STUDS_PER_UNIT)
					end
				end
				return most
			end
			local ok, why = pcall(function()
				Time.delta = 4
				stage.assets.assets = setmetatable({}, {
					__index = function(_all: any, name: any): any
						return { image = `rbxassetid://{name}`, width = 32, height = 32 }
					end,
				})
				Core.assets = setmetatable({
					get = function(): any
						return clouds
					end,
				}, { __index = assets })
				rules.cloudColor:set(0.5, 0.3, 0.8, 0.5)
				core.cloudSeed = 0.3
				renderer.launchAnimator, renderer.launching, renderer.landTime =
					core, false, core:launchDuration() * 0.8
				renderer.update = function()
					renderer.landTime -= Time.delta
					renderer.camerascale = core:zoomLaunch()
					busyworld.look(core.x, core.y, renderer.camerascale)
					renderer:draw()
				end
				local last = math.huge
				for _ = 1, 10 do
					pace.clock = pace.time
					stage:game()
					local drawn = Core.camera.height
					assert.truthy(drawn < last * 0.98, "it comes nearer")
					last = drawn
					for _ = 1, 4 do
						pace.time += FRAME
						stage:between(FRAME, pace.time)
						assert.near(sees(), drawn, drawn * 1e-3)
						assert.near(covers(), sees(), drawn * 1e-3)
					end
				end
			end)
			renderer.update, renderer.launchAnimator, renderer.landTime = nil, nil, 0
			rules.cloudColor:set(0, 0, 0, 0)
			Time.delta, Core.assets = delta, assets
			if not ok then
				error(why, 0)
			end
		end)
	end,

	["a click means what the player saw, though the game's camera is elsewhere by then"] = function()
		with(false, nil, function(shown)
			local camera: any = { ViewportSize = roblox.Vector2.new(WIDTH, HEIGHT) }
			local atlas, seen = Core.atlas, Core.camera
			local stage = shown.host.load("roblox/client/Stage").new(camera, roblox.Instance.new("Folder"))
			Core.atlas, Core.camera = atlas, seen
			busyworld.look(240, 200, 4)
			local cam = Core.camera
			-- Nothing is shown yet, and without a pace the two are the same.
			assert.equal(stage:sees(), nil)
			local width, height = cam.width, cam.height
			local middle = cam:unproject(WIDTH / 2, HEIGHT / 2)
			local there = { middle.x, middle.y }
			local inside: { number } = {}
			stage:through({ x = 260, y = 190, height = height / 2 }, function()
				local at = Core.camera:unproject(WIDTH / 2, HEIGHT / 2)
				inside = { at.x - there[1], at.y - there[2] }
				-- A drag moves the camera: the game's goes as far.
				cam.position:add(5, 6)
			end)
			assert.near(inside[1], 20, 1e-3)
			assert.near(inside[2], -10, 1e-3)
			assert.equal({ cam.position.x, cam.position.y, cam.width, cam.height }, { 245, 206, width, height })
			-- What fails puts the camera back too.
			assert.equal(
				pcall(stage.through, stage, { x = 0, y = 0, height = 10 }, function()
					error("no")
				end),
				false
			)
			assert.equal({ cam.position.x, cam.position.y, cam.width, cam.height }, { 245, 206, width, height })
		end)
	end,

	["the stage hears what the server says that things look like, and shows a skin's images and a name's color"] = function()
		with(false, nil, function(shown)
			local camera: any = { ViewportSize = roblox.Vector2.new(WIDTH, HEIGHT) }
			local folder = roblox.Instance.new("Folder")
			local atlas, seen = Core.atlas, Core.camera
			local stage = shown.host.load("roblox/client/Stage").new(camera, folder)
			Core.atlas, Core.camera = atlas, seen
			local function image(id: number): any
				return { image = `rbxassetid://{id}`, width = 32, height = 32 }
			end
			stage.assets:add({ dagger = image(1), ["dagger@gold"] = image(2), ["titanium-wall"] = image(3) })
			stage.assets:add({ ["titanium-wall@gold"] = image(4) })
			stage.assets:addNames({ royal = roblox.Color3.fromRGB(255, 128, 0) })
			local renderer, before, outline = Vars.renderer, Vars.netClient, Fonts.outline
			renderer.update = function()
				busyworld.look(56 * 8, 30 * 8, 4)
				renderer:draw()
			end
			Fonts.outline = gamefonts.font("outline", gamefonts.world())
			-- How many parts show each image.
			local function count(): { [string]: number }
				stage:game()
				local out = {}
				for _, part in folder:FindFirstChild("Sprites"):GetChildren() do
					local decal = part:FindFirstChildOfClass("Decal")
					local gui = part:FindFirstChildOfClass("SurfaceGui")
					local label = if gui ~= nil then gui:FindFirstChildOfClass("ImageLabel") else nil
					local shows = if decal ~= nil then decal.Texture elseif label ~= nil then label.Image else ""
					if shows ~= "" and up(part) then
						out[shows] = (out[shows] or 0) + 1
					end
				end
				return out
			end
			local ok, why = pcall(function()
				Vars.netClient = NetClient.new()
				local unit
				for _, other in Groups.unit do
					unit = if other.type.name == "dagger" and other.team == Team.sharded then other else unit
				end
				unit:set(52 * 8, 30 * 8)
				local plain = count()
				local daggers, walls = plain["rbxassetid://1"], plain["rbxassetid://3"]
				assert.truthy(daggers >= 1 and walls > 10)
				assert.equal(plain["rbxassetid://2"], nil)
				NetClient.clientPacketReliable(Appearance.TYPE, `U {unit.id}\tgold\t\nB 60 30\tgold\t`)
				local dressed = count()
				assert.equal(dressed["rbxassetid://2"], 1)
				assert.equal(dressed["rbxassetid://4"], 1)
				assert.equal(dressed["rbxassetid://1"] or 0, daggers - 1)
				assert.equal(dressed["rbxassetid://3"], walls - 1)
				-- Its image is cut where the sprite's own is.
				local options, region = stage.view.sprites.options, Core.atlas:find("dagger")
				local gold = options.skinned(region.texture, "gold")
				assert.equal(gold.name, "dagger@gold")
				assert.equal(options.skinned(region.texture, "gold"), gold)
				local own = Texture.new("titanium-wall", 8, 8)
				own.uWrap = Texture.TextureWrap["repeat"]
				assert.equal(options.skinned(own, "gold").uWrap, own.uWrap)
				assert.truthy(region.v > 0)
				assert.equal({ options.cropped(gold) }, { region.u, region.v, region.u2, region.v2 })
				-- A skin that has no image here.
				NetClient.clientPacketReliable(Appearance.TYPE, `U {unit.id}\tnone\t\nB 60 30\t\t`)
				assert.equal(count(), plain)
				-- It comes with a pack.
				stage.assets:add({ ["dagger@none"] = image(5) })
				assert.equal(count()["rbxassetid://5"], 1)
				-- Another client is heard too.
				Vars.netClient = NetClient.new()
				count()
				NetClient.clientPacketReliable(Appearance.TYPE, `U {unit.id}\tgold\t`)
				assert.equal(count()["rbxassetid://2"], 1)
				assert.equal(options.nameColor("royal"), 0x0080ff)
				assert.equal(options.nameColor("none"), nil)
			end)
			Vars.netClient, Fonts.outline = before, outline
			if not ok then
				error(why, 0)
			end
		end)
	end,

	["the menu's background is in the interface, cut to the screen, with the shadows that were drawn as it was made"] = function()
		with(false, nil, function(shown)
			local world = shown.host
			local content = world.contents
			local camera: any = { ViewportSize = roblox.Vector2.new(WIDTH, HEIGHT) }
			local atlas, seen = Core.atlas, Core.camera
			local stage = world.load("roblox/client/Stage").new(camera, roblox.Instance.new("Folder"))
			Core.atlas, Core.camera = atlas, seen
			local player = roblox.Instance.new("Folder")
			local screen = world.load("roblox/client/Screen").new(stage.assets, player, stage.images)
			Vars.renderer.update = function() end
			local state = Vars.state:getState()
			Vars.state:set(require("../../src/core/core/GameState").State.menu)
			-- Between two frames, as UI.init does.
			local menu = MenuRenderer.new()
			local function frame()
				stage:game()
				screen:frame(function()
					Draw.proj(0, 0, WIDTH, HEIGHT)
					menu:render()
				end)
			end
			local gui = player:FindFirstChild("Rodustry")
			local function visible(): number
				local count = 0
				for _, object in gui:GetChildren() do
					count += if object.Visible then 1 else 0
				end
				return count
			end
			frame()
			-- A few frames bake what is on the screen of the floor and of the walls, thousands of sprites.
			for _ = 1, 10 do
				frame()
			end
			-- The boxes of the images there are, on the screen, but for those of the whole menu (the shadows, the dark).
			local function boxes(): { { number } }
				local all = {}
				for _, object in gui:GetChildren() do
					local at, size = object.Position, object.Size
					if object:IsA("ImageLabel") and object.Visible and size.X.Offset < menu.width * 8 * 4 - 1 then
						local left, top = at.X.Scale * WIDTH + at.X.Offset, at.Y.Scale * HEIGHT + at.Y.Offset
						table.insert(all, { left, top, left + size.X.Offset, top + size.Y.Offset })
					end
				end
				return all
			end
			-- Of the 800 by 400 units it has, 320 by 180 around the middle are on the screen, at 4 pixels each.
			local made = #gui:GetChildren()
			local within = 0
			for _, step in { menu.cacheFloor, menu.cacheWall } do
				local list = step.list
				for i = 0, list.count - 1 do
					local x, y, w, h = list:rect(i)
					within += if math.abs(x - 400) < 160 + w / 2 and math.abs(y - 200) < 90 + h / 2 then 1 else 0
				end
			end
			assert.truthy(within > 700)
			assert.truthy(made < 20, `{made} for {within}`)
			local shown_ = boxes()
			for _, box in shown_ do
				assert.truthy(box[1] < WIDTH and box[3] > 0 and box[2] < HEIGHT and box[4] > 0, "one is off the screen")
			end
			for x = 8, WIDTH - 8, 16 do
				for y = 8, HEIGHT - 8, 16 do
					local covered = 0
					for _, box in shown_ do
						covered += if box[1] <= x and x <= box[3] and box[2] <= y and y <= box[4] then 1 else 0
					end
					-- The floor's and the walls'.
					assert.truthy(covered >= 2, `{covered} at {x} {y}`)
				end
			end
			local image = stage.images:find(menu.shadows:getTexture())
			local tiles, dark = Vars.world.tiles, 0
			for x = 0, menu.width - 1 do
				for y = 0, menu.height - 1 do
					local wall = tiles:get(x, y):block() ~= Blocks.air
					assert.equal(select(4, pixels.at(image, x, menu.height - 1 - y)), if wall then 255 else 0)
					dark += if wall then 1 else 0
				end
			end
			assert.truthy(dark > 0)
			local shadow = nil
			for _, object in gui:GetChildren() do
				if object:IsA("ImageLabel") and content[image] ~= nil and object.ImageContent == content[image] then
					shadow = object
				end
			end
			assert.near(shadow.Size.X.Offset, menu.width * 8 * 4, 1)
			local before = visible()
			menu.flyers = 0
			frame()
			local still = visible()
			assert.truthy(still <= before)
			frame()
			assert.equal(visible(), still)
			assert.truthy(#gui:GetChildren() <= made + 5, "nothing that is kept is made again")
			-- A larger window sees more of it.
			Core.graphics = setmetatable({
				getWidth = function(): number
					return WIDTH * 2
				end,
			}, { __index = Core.graphics })
			for _ = 1, 10 do
				frame()
			end
			assert.truthy(visible() > still)
			Vars.state:set(state)
		end)
	end,

	["a sprite on a page with others shows its own part of it, and nothing of what is around that"] = function()
		with(false, nil, function(shown)
			shown.assets.assets = setmetatable({}, {
				__index = function(_self: any, name: any): any
					local texture = Core.atlas:find(name).texture
					-- The floor's sprites are read, and this page has no pixels.
					if texture.page == "environment" then
						return nil
					end
					local width, height = texture.width, texture.height
					return { image = `rbxassetid://{name}`, width = width, height = height, left = 100, top = 50 }
				end,
			})
			shown.frame(240, 200)
			local cut = 0
			for _, decal in shown.folder:GetDescendants() do
				-- One that shows an image made as the game runs has no Texture, and Lune knows none of what wasn't set.
				local has, texture = pcall(function(): string
					return decal.Texture
				end)
				local name = if has and decal.ClassName == "Decal"
					then string.match(texture, "^rbxassetid://(.+)$")
					else nil
				local region = if name ~= nil then Core.atlas:find(name) else nil
				if region == nil or region.texture.name ~= name then
					continue
				end
				local wide, tall = region.texture.width, region.texture.height
				-- In the pixels of a page of 1024 a side.
				local from, part = decal.UVOffset * 1024, decal.UVScale * 1024
				local left, right = math.min(from.X, from.X + part.X) - 100, math.max(from.X, from.X + part.X) - 100
				local top, bottom = math.min(from.Y, from.Y + part.Y) - 50, math.max(from.Y, from.Y + part.Y) - 50
				assert.truthy(left >= region.u * wide - 0.01 and right <= region.u2 * wide + 0.01, name)
				assert.truthy(top >= region.v * tall - 0.01 and bottom <= region.v2 * tall + 0.01, name)
				cut += if region.width < wide or region.height < tall then 1 else 0
			end
			assert.truthy(cut > 0, "none of the sprites had clear edges")

			-- An image of its own is shown whole, which is cheaper, and one on a page isn't.
			local region = Core.atlas:find("duo")
			local cropped = shown.view.cropped(shown.assets)
			assert.equal({ cropped(region.texture) }, {})
			shown.assets.assets = { duo = { image = "rbxassetid://1", width = 32, height = 32 } }
			assert.equal({ cropped(region.texture) }, { region.u, region.v, region.u2, region.v2 })
			assert.equal({ cropped(Core.atlas:find("router").texture) }, { 0, 0, 1, 1 })
		end)
	end,

	["images that come later take the place of plain rectangles, and a menu shows nothing"] = function()
		with(false, nil, function(shown)
			shown.frame(240, 200)
			local before = #shown.parts()
			for _, part in shown.parts() do
				assert.equal(textureOf(part), "", "nothing has an image yet")
			end
			shown.assets:add({ conveyor = { image = "rbxassetid://5", width = 32, height = 32 } })
			shown.assets:add({ ["mechanical-drill"] = { image = "rbxassetid://6", width = 64, height = 64 } })
			shown.frame(240, 200)
			assert.equal(#shown.parts(), before)
			local drills = 0
			for _, part in shown.parts() do
				drills += if textureOf(part) == "rbxassetid://6" then 1 else 0
			end
			assert.truthy(drills >= 10, tostring(drills))
			shown.view:hide(shown.busy.list)
			assert.equal(#shown.parts(), 0)
			assert.equal(floors(shown), 0)
			shown.frame(240, 200)
			assert.equal(#shown.parts(), before)
		end)
	end,

	["the parts that a zoom out takes are made before a world is shown, by the most buildings that a screen shows"] = function()
		with(true, nil, function(shown)
			local view = shown.view
			local backend = view.backend
			local most, waits = 0, 0
			function backend.fill(own: any, stock: number, wait: (() -> ())?)
				most = stock
				return getmetatable(own).fill(own, stock, wait)
			end
			shown.wait = function()
				waits += 1
			end
			-- busyworld's renderer has no camera of a player's.
			local renderer, scale = Vars.renderer, 1e-3
			Vars.renderer = setmetatable({
				minScale = function(): number
					return scale
				end,
			}, { __index = renderer })
			shown.frame(240, 200)
			local all, count = most, Groups.build:size()
			assert.truthy(all >= count * 3 and all <= count * 5, `{all} for {count}`)
			assert.truthy(backend.images >= all and waits >= all // 50, tostring(waits))
			most = 0
			shown.frame(240, 200)
			assert.equal(most, 0, "once for a world")
			-- A screen that shows less of them needs fewer.
			view:hide(shown.busy.list)
			assert.equal({ backend.images, backend.stock }, { 0, 0 })
			scale = 20
			shown.frame(240, 200)
			assert.truthy(most > 0 and most < all, `{most} of {all}`)
			Vars.renderer = renderer
		end)
	end,

	["walls that stand for some seconds are an image where a host says so, and one that breaks is seen to in that frame"] = function()
		with(true, nil, function(shown)
			local WorldView = shown.host.load("roblox/client/render/WorldView")
			local view = shown.view
			-- From here on a frame is a quarter of a second.
			local clock = os.clock()
			-- The walls of one of the front's chunks that parts show. Sprites are 32 units wide here, and in the chunk above it they reach
			-- farther than an image does.
			local function walls(): number
				local count = 0
				for _, part in shown.parts() do
					local _, y = Space.toWorld(part.CFrame.X, part.CFrame.Z)
					local seen = up(part) and y < 236 and string.find(textureOf(part), "-wall", 1, true) ~= nil
					count += if seen then 1 else 0
				end
				return count
			end
			local function frames(count: number)
				for _ = 1, count do
					shown.frame(480, 180)
					clock += 0.25
				end
			end
			frames(40)
			local all = walls()
			assert.truthy(all >= 30, tostring(all))
			assert.equal(view.plates, nil, "not where nobody asked for it")
			local floor = floors(shown)

			WorldView.PLATES = true
			frames(1)
			view.plates.now = function(): number
				return clock
			end
			frames(40)
			assert.equal(walls(), 0)
			local images = floors(shown) - floor
			assert.truthy(images >= 1, tostring(images))
			shown.frame(480, 180)
			assert.equal(shown.moved, 0, "it stands still")

			local tile = Vars.world:tile(60, 20)
			assert.equal(tile:block(), Blocks.titaniumWall)
			tile:setBlock(Blocks.air)
			shown.frame(480, 180)
			assert.equal(walls(), all - 1, "the others are parts again")
			assert.equal(floors(shown) - floor, images - 1)
			frames(40)
			assert.equal({ walls(), floors(shown) - floor }, { 0, images })

			WorldView.PLATES = false
			frames(1)
			assert.equal({ walls(), floors(shown) }, { all - 1, floor }, "and all of them where it no longer does")
		end)
	end,

	["belts in a line are one part where a host says so, and are seen where they were"] = function()
		with(true, nil, function(shown)
			local WorldView = shown.host.load("roblox/client/render/WorldView")
			shown.service.stays = true
			-- As the stage has it.
			shown.busy.list.board = Board.new()
			-- The tiles of the belt that goes up beside the drills that parts show, and how many parts that takes.
			local function belts(): ({ [number]: boolean }, number)
				local tiles, count = {}, 0
				for _, part in shown.parts() do
					local x, y = Space.toWorld(part.CFrame.X, part.CFrame.Z)
					if not up(part) or math.abs(x - 128) > 1 then
						continue
					end
					local long = part.Size.X / Space.STUDS_PER_UNIT / 8
					local decal = part:FindFirstChildOfClass("Decal")
					local lined = decal ~= nil and math.abs(decal.UVScale.X * 16 - long) < 1e-3
					if lined or string.find(textureOf(part), "conveyor", 1, true) ~= nil then
						count += 1
						-- It is turned: its length is up.
						for n = 0, (if lined then math.round(long) else 1) - 1 do
							tiles[math.round((y - (if lined then long - 1 else 0) * 4) / 8) + n] = true
						end
					end
				end
				return tiles, count
			end
			for _ = 1, 60 do
				shown.frame(240, 260)
			end
			local before, many = belts()
			assert.truthy(many > 10, tostring(many))
			shown.view:hide(shown.busy.list)

			WorldView.LINES = true
			shown.view = WorldView.new(shown.assets, shown.folder)
			shown.folder:FindFirstChild("Sprites"):Destroy()
			for _ = 1, 60 do
				shown.frame(240, 260)
			end
			local after, few = belts()
			assert.equal(after, before)
			assert.truthy(few < many / 3, `{few} parts, {many} before`)
		end)
	end,

	["what left the screen is made what comes into it, and a menu holds nothing of the world"] = function()
		with(true, nil, function(shown)
			local view, list = shown.view, shown.busy.list
			view.sprites.keep = 2
			shown.frame(240, 200)
			-- Away from all of it, until its sprites wait to be others.
			for _ = 1, 4 do
				shown.frame(-4000, -4000)
			end
			local waiting = view.backend.waiting
			assert.truthy(waiting > 20, tostring(waiting))
			local there = {}
			for _, part in shown.parts() do
				there[part] = true
			end
			shown.frame(240, 200)
			local again = 0
			for _, part in shown.parts() do
				again += if there[part] and up(part) then 1 else 0
			end
			assert.truthy(again > 20, tostring(again))

			shown.frame(-4000, -4000)
			-- As if a unit had drawn: the list and the sprites take turns with the tables of them.
			list.entities[1], view.sprites.entities[1] = { x = 1, y = 1 }, { x = 1, y = 1 }
			view:hide(list)
			assert.equal({ #shown.parts(), view.backend.waiting, #view.backend.parts }, { 0, 0, 0 })
			assert.equal({ #view.sprites.entities, #list.entities, #view.sprites.moved }, { 0, 0, 0 })
		end)
	end,
}

return keep({ Core, Vars }, tests)
