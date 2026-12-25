--!strict
-- Rodustry: original file (GPL-3.0).
-- The units of the small map as one step of its list (src/view/Dots, roblox/client/render/ScreenDots) beside the same units drawn one by
-- one: two screens with the same map on them, whose units move, turn, die, come, change their team, their icon and their order. What is on
-- the screen has to be the same after each change, and what lies over what.
local assert = require("../assert")
local collected = require("../collected")
local host = require("./host")
local pixels = require("./pixels")
local keep = require("../keep")
local roblox: any = require("@lune/roblox")
local Assets = require("../../roblox/client/render/Assets")
local Color: any = require("../../src/core/arc/graphics/Color")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local Element: any = require("../../src/core/arc/scene/Element")
local Groups: any = require("../../src/core/gen/Groups")
local MinimapRenderer: any = require("../../src/core/graphics/MinimapRenderer")
local Panes: any = require("../../src/view/Panes")
local Rand: any = require("../../src/core/arc/math/Rand")
local Scene: any = require("../../src/core/arc/scene/Scene")
local Texture: any = require("../../src/core/arc/graphics/Texture")
local TextureAtlas: any = require("../../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegion: any = require("../../src/core/arc/graphics/g2d/TextureRegion")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local scenes = require("../scenes") :: any

local WIDE, TALL = 400, 300
-- The map's picture on the screen, from the bottom left.
local LEFT, BOTTOM, SIDE = 200, 100, 140
-- The world, in tiles. All of it is on the map.
local TILES = 32

local function read(object: any, name: string, other: any): any
	local ok, value = pcall(function(): any
		return object[name]
	end)
	return if ok and value ~= nil then value else other
end

type Shown = { line: string, turn: number, size: number, image: string }

-- What is on a screen, from the back to the front.
local function painted(parent: any): { Shown }
	local out: { Shown } = {}
	local function gather(from: any)
		local seen = {}
		for i, object in from:GetChildren() do
			if read(object, "Visible", true) then
				table.insert(seen, { object = object, level = read(object, "ZIndex", 1), i = i })
			end
		end
		table.sort(seen, function(a, b)
			return if a.level ~= b.level then a.level < b.level else a.i < b.i
		end)
		for _, one in seen do
			local object = one.object
			if object.Name == "Layer" then
				gather(object)
				continue
			end
			local color, clear = read(object, "ImageColor3", ""), read(object, "ImageTransparency", 0)
			local at, of = read(object, "ImageRectOffset", ""), read(object, "ImageRectSize", "")
			table.insert(out, {
				line = `{read(object, "Image", "")} {object.Position} {object.Size} {color} {clear} {at} {of}`,
				turn = read(object, "Rotation", 0),
				size = math.max(object.Size.X.Offset, object.Size.Y.Offset),
				image = read(object, "Image", ""),
			})
		end
	end
	gather(parent:FindFirstChild("Rodustry"))
	return out
end

type Side = {
	parent: any,
	dots: boolean,
	-- Plays a frame. Returns how many panes were shown anew.
	frame: () -> number,
	screen: any,
}

local function side(world: any, assets: any, map: any, marked: { on: boolean }, dots: boolean, images: any?): Side
	local parent = roblox.Instance.new("Folder")
	local screen = world.load("roblox/client/Screen").new(assets, parent, images)
	local scene = Scene.new()
	scene.panes = screen.panes
	local picture = Element.new()
	picture.name = "minimap/position"
	picture:setBounds(LEFT, BOTTOM, SIDE, SIDE)
	local under = TextureRegion.new(Texture.new("under", 32, 32))
	local over = TextureRegion.new(Texture.new("over", 32, 32))
	function picture.draw(self: any)
		if self:clipBegin() then
			if images == nil then
				Draw.rect(under, self.x + SIDE / 2, self.y + SIDE / 2, SIDE, SIDE)
			end
			map:drawEntities(self.x, self.y, SIDE, SIDE, false)
			if marked.on then
				Draw.rect(over, self.x + SIDE / 2, self.y + SIDE / 2, 20, 20)
			end
			self:clipEnd()
		end
	end
	scene:add(picture)
	local self: Side
	self = {
		parent = parent,
		dots = dots,
		screen = screen,
		frame = function(): number
			Core.scene = scene
			Panes.DOTS = self.dots
			screen.panes:next(1 / 30, 2)
			screen.panes:hurry(picture, 0)
			screen:frame(function()
				scene:act()
				scene:draw()
			end)
			return #screen.panes.changed
		end,
	}
	return self
end

local ICONS = { "dagger", "mace", "flare" }

type Play = {
	units: { any },
	unit: (x: number, y: number, rotation: number) -> any,
	icons: { any },
	teams: { any },
	map: any,
	marked: { on: boolean },
	rules: any,
	apart: Side,
	step: Side,
	-- Plays a frame of both and compares them. Returns how many panes the one with the step showed anew.
	compare: (where: string) -> number,
}

local function playing(test: (play: Play) -> ()): () -> ()
	return function()
		scenes.hosted(function()
			scenes.screen.width, scenes.screen.height = WIDE, TALL
			local world = host.new()
			world.services.AssetService = {}
			world.services.TextService = {}
			local assets = Assets.new()
			local icons = {}
			for i, name in { "under", "over", table.unpack(ICONS) } do
				-- The first unit's and the third's are of a size.
				local tall = if i == 4 then 40 else 32
				assets:add({ [name] = { image = `rbxassetid://{i}`, width = 32, height = tall } })
				if i > 2 then
					table.insert(icons, TextureRegion.new(Texture.new(name, 32, tall)))
				end
			end
			Core.atlas = TextureAtlas.blankAtlas()
			local none = {
				eachRunning = function() end,
				list = function(): any
					return { items = {}, size = 0 }
				end,
			}
			local rules = { fog = false, objectives = none, dynamicColor = Color.new(0, 0, 0, 0.5) }
			Vars.state = { rules = rules, markers = { mapMarkers = {} } }
			Vars.control = { indicators = none }
			local clouds = Texture.new("fog", TILES, TILES)
			local function cloud(): any
				return clouds
			end
			Vars.renderer = { showPings = false, fog = { getStaticTexture = cloud, getDynamicTexture = cloud } }
			local size = {
				width = function(): number
					return TILES
				end,
				height = function(): number
					return TILES
				end,
				unitWidth = function(): number
					return TILES * 8
				end,
				unitHeight = function(): number
					return TILES * 8
				end,
			}
			Vars.world = size
			Core.camera = { position = { x = TILES * 4, y = TILES * 4 } }
			local teams = { { color = Color.new(1, 0.2, 0.3) }, { color = Color.new(0.1, 0.9, 0.5) } }
			Vars.player = { team = teams[2] }
			local map = MinimapRenderer.new()
			map.zoom = 1
			local units: { any } = {}
			local group = Groups.unit
			Groups.unit = units
			local marked = { on = true }
			local apart, step = side(world, assets, map, marked, false), side(world, assets, map, marked, true)

			local function compare(where: string): number
				-- What the map shows of the world, whose middle the camera is in.
				local wide = TILES * 8 * map.zoom
				local seen = { wide = wide, left = TILES * 4 - wide / 2 }
				apart.frame()
				local shown = step.frame()
				local one, other = painted(apart.parent), painted(step.parent)
				local lines, others = {}, {}
				for i, sprite in one do
					lines[i] = sprite.line
				end
				for i, sprite in other do
					others[i] = sprite.line
				end
				-- Drawn one by one, those that don't lie on each other are on one level, and so in no order.
				table.sort(lines)
				local sorted = table.clone(others)
				table.sort(sorted)
				assert.equal(sorted, lines, where)
				if not step.dots then
					return shown
				end
				-- What is before them in the list is behind them all, and what is after them before them all.
				assert.equal(other[1].image, "rbxassetid://1", where)
				local last = #other
				if marked.on then
					assert.equal(other[last].image, "rbxassetid://2", where)
					last -= 1
				end
				if rules.fog then
					last -= 1
				end
				-- Between, each of them is over the one before it, and turned as its unit to within a quarter of a pixel at its edge.
				local n = 1
				for _, unit in units do
					-- A unit's place is half a tile from its tile's corner.
					local scale = SIDE / seen.wide
					local x = LEFT + (unit.x + 4 - seen.left) * scale
					local y = BOTTOM + (unit.y + 4 - seen.left) * scale
					local turn = (unit.rotation - 90) % 360
					local reach = if turn == 0 then 12 * scale else 0
					local tall = reach * unit.region.height / unit.region.width
					-- And the units that the map asks for at all, by their size (MinimapRenderer.updateUnitArray).
					local half = unit.hitSize / 2
					local asked = unit.x + half > seen.left
						and unit.x - half < seen.left + seen.wide
						and unit.y + half > seen.left
						and unit.y - half < seen.left + seen.wide
					local inside = asked
						and x > LEFT - reach
						and x < LEFT + SIDE + reach
						and y > BOTTOM - tall
						and y < BOTTOM + SIDE + tall
					if not unit.type.drawMinimap or not inside or (rules.fog and unit.hidden) then
						continue
					end
					n += 1
					local sprite = other[n]
					assert.truthy(sprite ~= nil and n <= last, `{where}: a unit has no label`)
					assert.equal(sprite.image, `rbxassetid://{2 + (table.find(icons, unit.region) :: number)}`, where)
					local off = math.abs((-sprite.turn - turn + 180) % 360 - 180)
					assert.truthy(off * sprite.size <= 0.25 * 360 / math.pi + 1e-3, `{where}: {off} degrees off`)
				end
				assert.equal(n, last, `{where}: labels of no unit`)
				return shown
			end

			local ok, err = pcall(
				test,
				{
					units = units,
					unit = function(x: number, y: number, rotation: number): any
						local unit: any = {
							x = x,
							y = y,
							rotation = rotation,
							hitSize = 24,
							team = teams[1],
							type = { drawMinimap = true },
							region = icons[1],
							hidden = false,
						}
						function unit.icon(self: any): any
							return self.region
						end
						function unit.inFogTo(self: any): boolean
							return rules.fog and self.hidden
						end
						return unit
					end,
					icons = icons,
					teams = teams,
					map = map,
					marked = marked,
					rules = rules,
					apart = apart,
					step = step,
					compare = compare,
				} :: Play
			)
			Groups.unit = group
			if not ok then
				error(err, 0)
			end
		end)
	end
end

-- The color that each unit's label has on a screen, with "white" before it if its image is a white one, by its place across.
local function marks(parent: any, world: any, service: any): { string }
	local white: { [string]: boolean } = {}
	for image in service.images do
		local content, all = world.contents[image], true
		for at = 0, buffer.len(image.data) - 4, 4 do
			all = all and bit32.band(buffer.readu32(image.data, at), 0xffffff) == 0xffffff
		end
		if content ~= nil then
			white[content.Uri] = all
		end
	end
	local out = {}
	local function gather(from: any)
		for _, object in from:GetChildren() do
			if object.Name == "Layer" then
				gather(object)
			elseif object.ClassName == "ImageLabel" and read(object, "Visible", true) then
				local content, color = read(object, "ImageContent", nil), object.ImageColor3
				local uri = if content ~= nil and content.Uri ~= nil then content.Uri else read(object, "Image", "")
				local tint = string.format("%.0f %.0f %.0f", color.R * 255, color.G * 255, color.B * 255)
				table.insert(out, {
					x = object.Position.X.Offset,
					line = `{if white[uri] then "white" else "its own"} {tint}`,
				})
			end
		end
	end
	gather(parent:FindFirstChild("Rodustry"))
	table.sort(out, function(a: any, b: any)
		return a.x < b.x
	end)
	local lines = {}
	for i, one in out do
		lines[i] = one.line
	end
	return lines
end

return keep({ Core, Groups, Panes, Time, Vars }, {
	["a unit is its team's color all over, once its white image is there, though it stands still"] = playing(
		function(play: Play)
			local world, waiting = host.new(), {}
			local service = pixels.service()
			world.services.AssetService, world.services.TextService = service, {}
			local create = service.CreateEditableImageAsync
			-- Dark, as units are.
			service.CreateEditableImageAsync = function(self: any, content: any): any
				local image = create(self, content)
				buffer.fill(image.data, 0, 0x40)
				return image
			end
			world.task = {
				wait = function() end,
				-- Reading an image takes some frames.
				spawn = function(run: any, ...: any)
					table.insert(waiting, { run, ... })
				end,
			}
			local assets = Assets.new()
			for i, name in ICONS do
				assets:add({ [name] = { image = `rbxassetid://{i}`, width = 32, height = 32 } })
			end
			local images = world.load("roblox/client/render/Images").new(function()
				return nil
			end, function(): (number, number)
				return WIDE, TALL
			end, world.load("roblox/client/render/Sources").new(assets))
			play.units[1], play.units[2] = play.unit(60, 100, 90), play.unit(120, 100, 200)
			play.units[2].region = play.icons[3]
			play.units[1].team = { color = Color.new(1, 0.2, 0.4) }
			play.units[2].team = { color = Color.new(0.2, 0.6, 1) }
			-- One by one as on the large map, and as one step.
			for _, dots in { false, true } do
				table.clear(waiting)
				local screen = side(world, assets, play.map, { on = false }, dots, images)
				screen.frame()
				local where = if dots then "as a step" else "one by one"
				assert.equal(
					marks(screen.parent, world, service),
					{ "its own 255 51 102", "its own 51 153 255" },
					where
				)
				repeat
					for _, one in table.clone(waiting) do
						table.remove(waiting, 1)
						one[1](table.unpack(one, 2))
					end
				until #waiting == 0
				screen.frame()
				assert.equal(marks(screen.parent, world, service), { "white 255 51 102", "white 51 153 255" }, where)
			end
		end
	),

	["each change of a unit shows, by itself, and nothing is shown when there is none"] = playing(function(play: Play)
		local units = play.units
		for i = 1, 6 do
			units[i] = play.unit(60 + i * 12, 100 + i * 3, i * 50)
		end
		assert.equal(play.compare("at first"), 1)
		local one = units[3]
		local changes: { { any } } = {
			{ "it moves across", "x", 150 },
			{ "it moves up", "y", 60 },
			{ "it turns", "rotation", 200 },
			{ "it stands upright", "rotation", 90 },
			{ "it lies half beyond the map's left edge", "x", -8 },
			{ "and beyond its lower one", "y", -6 },
			{ "it turns there", "rotation", 30 },
			{ "it is back, upright", "rotation", 90 },
			{ "on the map", "x", 128 },
			{ "all of it", "y", 128 },
			{ "it has another team", "team", play.teams[2] },
			{ "it has another icon", "region", play.icons[2] },
			{ "and another", "region", play.icons[3] },
			{ "and its first", "region", play.icons[1] },
			{ "it isn't to be on the map", "type", { drawMinimap = false } },
			{ "it is", "type", { drawMinimap = true } },
		}
		for _, change in changes do
			one[change[2]] = change[3]
			assert.equal(play.compare(change[1]), 1, change[1])
			assert.equal(play.compare(`after {change[1]}`), 0, change[1])
		end
		play.teams[1].color:set(0.3, 0.3, 1)
		assert.equal(play.compare("a team has another color"), 1)
		-- Two that lie on each other.
		units[1].x, units[1].y = units[2].x, units[2].y
		play.compare("on each other")
		units[1], units[2] = units[2], units[1]
		assert.equal(play.compare("the other way around"), 1)
		play.rules.fog, units[4].hidden = true, true
		assert.equal(play.compare("in the fog"), 1)
		play.rules.fog = false
		assert.equal(play.compare("no fog"), 1)
		play.map.zoom = 0.7
		assert.equal(play.compare("closer"), 1)
		play.map.zoom = 1
		assert.equal(play.compare("further out"), 1)
		table.remove(units, 2)
		assert.equal(play.compare("one is dead"), 1)
		play.marked.on = false
		assert.equal(play.compare("nothing over them"), 1)
		table.clear(units)
		assert.equal(play.compare("all are gone"), 1)
		units[1] = play.unit(100, 100, 45)
		assert.equal(play.compare("a new one"), 1)
	end),

	["whatever happens to them, it is the same picture"] = playing(function(play: Play)
		local units, rand = play.units, Rand.new(7)
		local function born(): any
			local upright = rand:chance(0.2)
			return play.unit(
				rand:random(-20, TILES * 8 + 20),
				rand:random(-20, TILES * 8 + 20),
				if upright then 90 else rand:random(0, 360)
			)
		end
		for i = 1, 30 do
			units[i] = born()
		end
		for step = 1, 120 do
			for _, unit in units do
				if rand:chance(0.7) then
					unit.x += rand:random(-4, 4)
					unit.y += rand:random(-4, 4)
				end
				if rand:chance(0.3) then
					unit.rotation = if rand:chance(0.3) then 90 else unit.rotation + rand:random(-3, 3)
				end
				if rand:chance(0.03) then
					unit.team = play.teams[rand:randomInt(1, 2)]
				end
				if rand:chance(0.03) then
					unit.region = play.icons[rand:randomInt(1, 3)]
				end
			end
			if rand:chance(0.3) then
				table.remove(units, rand:randomInt(1, #units))
			end
			while rand:chance(0.3) or #units < 20 do
				table.insert(units, rand:randomInt(1, #units + 1), born())
			end
			if rand:chance(0.2) then
				local a, b = rand:randomInt(1, #units), rand:randomInt(1, #units)
				units[a], units[b] = units[b], units[a]
			end
			if rand:chance(0.1) then
				play.marked.on = not play.marked.on
			end
			-- The switch, while it runs.
			if rand:chance(0.1) then
				play.step.dots = not play.step.dots
			end
			play.compare(`step {step}`)
		end
	end),

	["a unit that is gone is let go of, and its label is another's"] = playing(function(play: Play)
		local units = play.units
		local held = setmetatable({}, { __mode = "k" }) :: any
		for i = 1, 10 do
			units[i] = play.unit(20 * i, 20 * i, 10)
			held[units[i]] = true
		end
		play.compare("ten")
		local function labels(): number
			return #play.step.parent:FindFirstChild("Rodustry"):GetDescendants()
		end
		-- Those of the ones that go are free once the next ones are there.
		for i = 1, 10 do
			units[i] = play.unit(20 * i, 20 * i, 10)
		end
		play.compare("ten others")
		local before = labels()
		for round = 1, 5 do
			for i = 1, 10 do
				units[i] = play.unit(20 * i, 20 * i + round, 10)
			end
			play.compare(`others {round}`)
		end
		assert.equal(labels(), before)
		for _, unit in units do
			held[unit] = true
		end
		table.clear(units)
		-- A pane has two lists.
		play.compare("none")
		play.compare("none, again")
		collected()
		assert.equal(next(held), nil)
	end),
})
