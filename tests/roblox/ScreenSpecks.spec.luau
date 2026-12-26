--!strict
-- Rodustry: original file (GPL-3.0).
-- A crowd on the small map as one dot for each square with units in it (src/view/Specks, roblox/client/render/ScreenDots): each unit has a dot of its
-- team's color no more than two pixels off, and each dot a unit, however they move, die, come, change sides and hide in the fog, and wherever
-- the camera goes. Where there are few, or the map is looked at closely, the picture is that of a dot for each.
local assert = require("../assert")
local host = require("./host")
local keep = require("../keep")
local roblox: any = require("@lune/roblox")
local Assets = require("../../roblox/client/render/Assets")
local Color: any = require("../../src/core/arc/graphics/Color")
local Core: any = require("../../src/core/arc/Core")
local Element: any = require("../../src/core/arc/scene/Element")
local Groups: any = require("../../src/core/gen/Groups")
local MinimapRenderer: any = require("../../src/core/graphics/MinimapRenderer")
local Panes: any = require("../../src/view/Panes")
local Rand: any = require("../../src/core/arc/math/Rand")
local Scene: any = require("../../src/core/arc/scene/Scene")
local Seq: any = require("../../src/core/arc/struct/Seq")
local Texture: any = require("../../src/core/arc/graphics/Texture")
local TextureAtlas: any = require("../../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegion: any = require("../../src/core/arc/graphics/g2d/TextureRegion")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local scenes = require("../scenes") :: any
local guis = require("./guis")

local WIDE, TALL = 500, 400
-- The map on the screen, from the bottom left, and the world in tiles, of which the map shows 128 by 128 around the camera.
local LEFT, BOTTOM, SIDE = 200, 100, 140
local TILES, SHOWN = 200, 128 * 8
-- From how many units on there are Specks, and how far off a dot may be, in pixels.
local MANY, OFF = 40, 2

type Dot = { x: number, y: number, color: string, level: number }
type Side = { parent: any, specks: boolean, picture: any, screen: any, frame: () -> () }

local function side(world: any, assets: any, map: any, specks: boolean): Side
	local parent = roblox.Instance.new("Folder")
	local screen = world.load("roblox/client/Screen").new(assets, parent)
	local scene = Scene.new()
	scene.panes = screen.panes
	local picture = Element.new()
	picture.name = "minimap/position"
	picture:setBounds(LEFT, BOTTOM, SIDE, SIDE)
	function picture.draw(self: any)
		if self:clipBegin() then
			map:drawEntities(self.x, self.y, SIDE, SIDE, false)
			self:clipEnd()
		end
	end
	scene:add(picture)
	return {
		parent = parent,
		specks = specks,
		picture = picture,
		screen = screen,
		frame = function()
			Core.scene = scene
			Panes.SPECKS = if specks then MANY else nil
			screen.panes.eased = specks
			screen.panes:next(1 / 30, 2)
			screen.panes:hurry(picture, 0)
			screen:frame(function()
				scene:act()
				scene:draw()
			end)
		end,
	}
end

local function hex(color: any): string
	return string.format("%.0f %.0f %.0f", color.r * 255, color.g * 255, color.b * 255)
end

-- What is on a screen, from the bottom left.
local function shown(self: Side): { Dot }
	local out: { Dot } = {}
	local function gather(from: any, x: number, y: number)
		for _, object in from:GetChildren() do
			if not object.Visible then
				continue
			end
			local at, size = object.Position, object.Size
			if object.Name == "Layer" then
				gather(object, x + at.X.Offset, y - at.Y.Offset)
			elseif object.ClassName == "ImageLabel" and object.Image ~= "" then
				-- Not the fog.
				local color = object.ImageColor3
				table.insert(out, {
					x = x + at.X.Offset + size.X.Offset / 2,
					y = y - at.Y.Offset - size.Y.Offset / 2,
					color = string.format("%.0f %.0f %.0f", color.R * 255, color.G * 255, color.B * 255),
					level = object.ZIndex,
				})
			end
		end
	end
	gather(guis.of(self.parent), 0, 0)
	return out
end

type Play = {
	units: any,
	unit: (x: number, y: number, team: number) -> any,
	teams: { any },
	map: any,
	rules: any,
	exact: Side,
	rough: Side,
	-- Holds what the rough one shows to the units, in how many dots.
	hold: (where: string) -> number,
	-- Holds it to a dot for each.
	same: (where: string) -> (),
}

local function playing(test: (play: Play) -> ()): () -> ()
	return function()
		scenes.hosted(function()
			scenes.screen.width, scenes.screen.height = WIDE, TALL
			local world = host.new()
			world.services.AssetService = {}
			world.services.TextService = {}
			local assets, icons = Assets.new(), {}
			for i, name in { "dagger", "mace" } do
				assets:add({ [name] = { image = `rbxassetid://{i}`, width = 32, height = 32 } })
				icons[i] = TextureRegion.new(Texture.new(name, 32, 32))
			end
			Core.atlas = TextureAtlas.blankAtlas()
			local none = {
				eachRunning = function() end,
				list = function(): any
					return { items = {}, size = 0 }
				end,
			}
			local rules = { fog = false, objectives = none, dynamicColor = Color.new(0, 0, 0, 0) }
			Vars.state = { rules = rules, markers = { mapMarkers = {} } }
			Vars.control = { indicators = none }
			local clouds = Texture.new("fog", TILES, TILES)
			local function cloud(): any
				return clouds
			end
			Vars.renderer = { showPings = false, fog = { getStaticTexture = cloud, getDynamicTexture = cloud } }
			local function tiles(): number
				return TILES
			end
			local function units8(): number
				return TILES * 8
			end
			Vars.world = { width = tiles, height = tiles, unitWidth = units8, unitHeight = units8 }
			Core.camera = { position = { x = TILES * 4, y = TILES * 4 } }
			local teams = {
				{ id = 1, color = Color.new(1, 0.2, 0.4) },
				{ id = 2, color = Color.new(0.2, 0.6, 1) },
				{ id = 255, color = Color.new(0.4, 1, 0.2) },
			}
			Vars.player = { team = teams[2] }
			local map = MinimapRenderer.new()
			local units = Seq.new()
			local group = Groups.unit
			Groups.unit = setmetatable({ array = units }, {
				__iter = function(self: any): any
					return Seq.__iter(self.array)
				end,
			})
			local exact, rough = side(world, assets, map, false), side(world, assets, map, true)

			local function hold(where: string): number
				rough.frame()
				local dots = shown(rough)
				local at = Core.camera.position
				local scale = SIDE / SHOWN
				local taken: { [Dot]: boolean } = {}
				local places = {}
				for _, unit in units do
					local x = LEFT + (unit.x + 4 - at.x + SHOWN / 2) * scale
					local y = BOTTOM + (unit.y + 4 - at.y + SHOWN / 2) * scale
					if x <= LEFT or x >= LEFT + SIDE or y <= BOTTOM or y >= BOTTOM + SIDE then
						continue
					elseif unit.hidden and rules.fog and unit.team ~= Vars.player.team then
						continue
					end
					places[unit] = true
					local found = false
					for _, dot in dots do
						if
							dot.color == hex(unit.team.color)
							and math.abs(dot.x - x) <= OFF
							and math.abs(dot.y - y) <= OFF
						then
							found, taken[dot] = true, true
							assert.equal(dot.level, if unit.team == Vars.player.team then 2 else 1, where)
						end
					end
					assert.truthy(found, `{where}: a unit at {x}, {y} has no dot`)
				end
				for _, dot in dots do
					assert.truthy(taken[dot], `{where}: nobody is at the dot at {dot.x}, {dot.y}`)
				end
				return #dots
			end
			local function same(where: string)
				exact.frame()
				rough.frame()
				local function lines(from: Side): { string }
					local out = {}
					for i, dot in shown(from) do
						out[i] = `{dot.x} {dot.y} {dot.color}`
					end
					table.sort(out)
					return out
				end
				assert.equal(lines(rough), lines(exact), where)
			end

			local ok, err = pcall(
				test,
				{
					units = units,
					unit = function(x: number, y: number, team: number): any
						local unit: any = {
							x = x,
							y = y,
							rotation = (x * 7 + y * 3) % 360,
							hitSize = 8,
							team = teams[team],
							type = { drawMinimap = true },
							region = icons[1 + team % 2],
							hidden = false,
						}
						function unit.icon(self: any): any
							return self.region
						end
						function unit.inFogTo(self: any, viewer: any): boolean
							return rules.fog and self.hidden and self.team ~= viewer
						end
						return unit
					end,
					teams = teams,
					map = map,
					rules = rules,
					exact = exact,
					rough = rough,
					hold = hold,
					same = same,
				} :: Play
			)
			Groups.unit = group
			if not ok then
				error(err, 0)
			end
		end)
	end
end

-- A crowd in the middle of the map, whose units lie on each other.
local function crowd(play: Play, count: number, rand: any)
	for _ = 1, count do
		play.units:add(
			play.unit(700 + rand:random(200), 750 + rand:random(100), 1 + math.floor(rand:random(2.999) :: number))
		)
	end
end

return keep({ Core, Groups, Panes, Time, Vars }, {
	["each unit of a crowd has a dot of its team near it, and each dot a unit, whatever changes"] = playing(
		function(play: Play)
			local units, rand = play.units, Rand.new(7)
			crowd(play, 160, rand)
			play.same("the first time there is one for each")
			local first = play.hold("then there is one for each square")
			assert.truthy(first < 130, `{first} dots of 160 units`)
			for step = 1, 80 do
				for i = units.size, 1, -1 do
					local unit = units:get(i - 1)
					local chance = rand:random(1)
					if chance < 0.5 then
						unit.x += rand:random(16) - 8
						unit.y += rand:random(16) - 8
					elseif chance < 0.52 then
						units:removeInt(i - 1)
					elseif chance < 0.54 then
						unit.team = play.teams[1 + step % 3]
					elseif chance < 0.55 then
						-- Out of what the map shows, and out of the world.
						unit.x = if step % 2 == 0 then -30 else 1590
					elseif chance < 0.56 then
						unit.hidden = not unit.hidden
					end
				end
				if units.size < 120 then
					crowd(play, 20, rand)
				end
				play.rules.fog = step % 20 > 14
				if step % 3 == 0 then
					local at = Core.camera.position
					at.x = math.clamp(at.x + rand:random(60) - 30, 640, 960)
					at.y = math.clamp(at.y + rand:random(60) - 30, 640, 960)
				end
				play.hold(`step {step}`)
			end
		end
	),

	["a dot for each again once there are few, and up close"] = playing(function(play: Play)
		local rand = Rand.new(3)
		crowd(play, MANY - 1, rand)
		play.same("few")
		play.same("few, again")
		crowd(play, 1, rand)
		play.same("many, the first time")
		assert.truthy(play.hold("many") < MANY, "the crowd has no dots of its own")
		-- No going back and forth: it stays so until a quarter of them is gone.
		play.units:truncate(MANY * 0.75)
		play.hold("fewer")
		play.units:removeInt(0)
		play.hold("one less than three quarters")
		play.same("few once more")
		crowd(play, MANY, rand)
		play.rough.frame()
		play.hold("many once more")
		play.map:setZoom(1)
		play.same("up close")
		play.map:setZoom(4)
		play.rough.frame()
		play.hold("from afar")
		-- The switch, while the game runs.
		play.rough.specks = false
		play.exact.frame()
		Panes.SPECKS = nil
	end),

	["a camera that moves has the dots moved as one, and who stands costs nothing"] = playing(function(play: Play)
		crowd(play, 200, Rand.new(11))
		play.rough.frame()
		play.hold("still")
		local function labels(): { [any]: string }
			local out = {}
			for _, object in play.rough.parent:GetDescendants() do
				if object.ClassName == "ImageLabel" and object.Visible then
					out[object] = `{object.Position} {object.Rotation} {object.ImageColor3}`
				end
			end
			return out
		end
		local before = labels()
		for i = 1, 5 do
			Core.camera.position.x += i * 3
			Core.camera.position.y -= i * 2
			play.hold(`moved {i}`)
		end
		for object, line in labels() do
			assert.equal(line, before[object], "a label was moved")
		end
	end),

	["nobody is held on to who is gone"] = playing(function(play: Play)
		crowd(play, 200, Rand.new(5))
		play.rough.frame()
		play.hold("many")
		play.hold("many, in the other list")
		play.units:truncate(MANY)
		play.hold("few")
		play.units:clear()
		play.rough.frame()
		play.rough.frame()
		play.rough.frame()
		assert.equal(#shown(play.rough), 0)
		for _, pane in play.rough.screen.panes.panes do
			for _, list in { pane.list, pane.spare } do
				assert.equal(#list.crowd.units + #list.units.units, 0)
			end
		end
	end),
})
