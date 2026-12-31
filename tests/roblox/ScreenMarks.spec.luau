--!strict
-- Rodustry: original file (GPL-3.0).
-- The places under attack on a map as one step of its list (src/view/Marks, roblox/client/render/ScreenMarks) beside the same drawn side by side, as
-- upstream does: two screens with the same map on them. What is on the screen has to be the same after each change, and Roblox is told of what changed alone.
local assert = require("../assert")
local clients = require("./clients")
local guis = require("./guis")
local host = require("./host")
local ingame = require("./ingame")
local keep = require("../keep")
local roblox: any = require("@lune/roblox")
local scenes = require("../scenes") :: any
local Assets = require("../../roblox/client/render/Assets")
local AttackIndicators = require("../../src/core/game/AttackIndicators") :: any
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core = require("../../src/core/arc/Core") :: any
local Element = require("../../src/core/arc/scene/Element") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local MinimapRenderer = require("../../src/core/graphics/MinimapRenderer") :: any
local Panes = require("../../src/view/Panes") :: any
local Rand = require("../../src/core/arc/math/Rand") :: any
local Scene = require("../../src/core/arc/scene/Scene") :: any
local Texture = require("../../src/core/arc/graphics/Texture") :: any
local TextureAtlas = require("../../src/core/arc/graphics/g2d/TextureAtlas") :: any
local TextureRegion = require("../../src/core/arc/graphics/g2d/TextureRegion") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any

local WIDE, TALL = 400, 300
-- The map's place on the screen, from the bottom left, and the world in tiles.
local LEFT, BOTTOM, SIDE, TILES = 200, 100, 140, 32

-- Off, this spec fails: each side is drawn by itself then.
local MARKS = Panes.MARKS
-- How many pixels a mark on the small map may be off. So near its edge one of the two may be off the map.
local OFF = 1

-- What is on a screen: the pixels of each color, by "x y" from the top left.
local function painted(parent: any): { [string]: string }
	local out: { [string]: string } = {}
	local function gather(from: any, left: number, top: number)
		local seen = {}
		for i, object in from:GetChildren() do
			if object.Visible then
				table.insert(seen, { object = object, level = object.ZIndex, i = i })
			end
		end
		table.sort(seen, function(a, b)
			return if a.level ~= b.level then a.level < b.level else a.i < b.i
		end)
		for _, one in seen do
			local object = one.object
			local at, size = object.Position, object.Size
			if object.Name == "Layer" then
				gather(object, left + at.X.Offset, top + at.Y.Offset)
				continue
			end
			local x1, y1 = left + at.X.Offset, top + at.Y.Offset
			local color = object.BackgroundColor3:ToHex()
			for x = x1, x1 + size.X.Offset - 1 do
				for y = y1, y1 + size.Y.Offset - 1 do
					out[`{x} {y}`] = color
				end
			end
		end
	end
	gather(guis.of(parent), 0, 0)
	return out
end

type Side = { parent: any, frame: () -> number, told: { [string]: number }, screen: any }

local function side(assets: any, map: any, step: boolean, whole: { is: boolean }): Side
	local world = host.new()
	world.services.AssetService = {}
	world.services.TextService = {}
	local parent = roblox.Instance.new("Folder")
	local screen = world.load("roblox/client/Screen").new(assets, parent)
	local Backend = world.load("roblox/client/render/ScreenBackend")
	local told: { [string]: number } = { moved = 0, levels = 0, colors = 0, made = 0 }
	local move, setColor, create = Backend.move, Backend.setColor, Backend.create
	function Backend.move(self: any, sprites: any, placements: any, count: number): any
		told.moved += count
		for i = 1, count do
			if sprites[i].level ~= placements[(i - 1) * 4 + 3] then
				told.levels += 1
			end
		end
		return move(self, sprites, placements, count)
	end
	function Backend.setColor(...: any): any
		told.colors += 1
		return setColor(...)
	end
	function Backend.create(...: any): any
		told.made += 1
		return create(...)
	end
	local scene = Scene.new()
	scene.panes = screen.panes
	local picture = Element.new()
	picture.name = "minimap/position"
	picture:setBounds(LEFT, BOTTOM, SIDE, SIDE)
	function picture.draw(self: any)
		if self:clipBegin() then
			map:drawEntities(self.x, self.y, SIDE, SIDE, whole.is)
			self:clipEnd()
		end
	end
	scene:add(picture)
	return {
		parent = parent,
		told = told,
		screen = screen,
		frame = function(): number
			Core.scene = scene
			Panes.MARKS = step and MARKS
			screen.panes:next(1 / 30, 2)
			screen.panes:hurry(picture, 0)
			screen:frame(function()
				scene:act()
				scene:draw()
			end)
			return #screen.panes.changed
		end,
	}
end

type Play = {
	attacks: any,
	map: any,
	whole: { is: boolean },
	apart: Side,
	step: Side,
	-- Plays a frame of both, and compares them.
	compare: (where: string) -> (),
}

local function playing(test: (play: Play) -> ()): () -> ()
	return function()
		scenes.hosted(function()
			scenes.screen.width, scenes.screen.height = WIDE, TALL
			Core.atlas = TextureAtlas.blankAtlas()
			-- Its own has pixels, which this host has no service for.
			Core.atlas.whiteField = TextureRegion.new(Texture.new("white", 1, 1))
			local nothing = { eachRunning = function() end }
			Vars.state = { rules = { fog = false, objectives = nothing }, markers = { mapMarkers = {} } }
			local attacks = AttackIndicators.new()
			Vars.control = { indicators = attacks }
			Vars.renderer = { showPings = false }
			Vars.mobile = true
			Vars.player = { team = {} }
			Vars.world = {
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
				build = function(): any
					return nil
				end,
			}
			Core.camera = { position = { x = TILES * 4, y = TILES * 4 } }
			Time.globalTime = 0
			local units = Groups.unit
			Groups.unit = setmetatable({}, { __index = { copy = function() end } })
			local assets = Assets.new()
			local map = MinimapRenderer.new()
			map.zoom = 1
			function map.drawSpawns() end
			local whole = { is = false }
			local apart, step = side(assets, map, false, whole), side(assets, map, true, whole)
			local ok, err = pcall(
				test,
				{
					attacks = attacks,
					map = map,
					whole = whole,
					apart = apart,
					step = step,
					compare = function(where: string)
						apart.frame()
						step.frame()
						local one, other = painted(apart.parent), painted(step.parent)
						local function near(there: { [string]: string }, at: string): string?
							if there[at] ~= nil or whole.is then
								return there[at]
							end
							-- A mark on the small map is on whole pixels.
							local x, y = string.match(at, "(%S+) (%S+)")
							local column, row = tonumber(x) :: number - LEFT, -(tonumber(y) :: number) - BOTTOM - 1
							if math.min(column, row) <= OFF or math.max(column, row) >= SIDE - 1 - OFF then
								return ""
							end
							for dx = -OFF, OFF do
								for dy = -OFF, OFF do
									local color = there[`{(tonumber(x) :: number) + dx} {(tonumber(y) :: number) + dy}`]
									if color ~= nil then
										return color
									end
								end
							end
							return nil
						end
						for at, color in one do
							local seen = near(other, at)
							assert.truthy(seen ~= nil, `{where}: nothing at {at}`)
							if seen == "" then
								continue
							end
							-- Two that lie on each other: of either.
							local a, b = Color.valueOf(color), Color.valueOf(seen)
							local far = math.abs(a.r - b.r) + math.abs(a.g - b.g) + math.abs(a.b - b.b)
							assert.truthy(far <= 0.6, `{where}: {seen} for {color} at {at}`)
						end
						for at in other do
							assert.truthy(near(one, at) ~= nil, `{where}: something at {at}`)
						end
					end,
				} :: Play
			)
			Groups.unit = units
			if not ok then
				error(err, 0)
			end
		end)
	end
end

-- So many ticks go by. stands: the marks don't pulse meanwhile.
local function pass(play: Play, ticks: number, stands: boolean?)
	Time.delta = ticks
	if not stands then
		Time.globalTime += ticks
	end
	play.attacks:update()
end

return keep({ Core, Groups, MinimapRenderer, Panes, Time, Vars }, {
	["the marks of places under attack are where they are with each of their sides drawn, on the map to the pixel"] = playing(
		function(play)
			local rand = Rand.new(7)
			-- Apart from each other, for those in one place are one mark on the small map.
			local places = {}
			for x = 0, TILES - 1, 3 do
				for y = 0, TILES - 1, 3 do
					table.insert(places, { x = x, y = y })
				end
			end
			for _, whole in { false, true } do
				play.whole.is = whole
				for i = 1, 120 do
					if i % 3 == 1 then
						local place = places[rand:randomInt(#places - 1) + 1]
						play.attacks:add(place.x, place.y)
					end
					if i % 40 == 0 and not whole then
						Core.camera.position.x += 3.3
						play.map.zoom = if play.map.zoom == 1 then 0.6 else 1
					end
					pass(play, 1 + i % 4)
					play.compare(`{if whole then "the map" else "the small map"}, {i}`)
				end
			end
			play.attacks:clear()
			play.compare("none")
			assert.equal(next(painted(play.step.parent)), nil)
		end
	),

	["Roblox is told of what changed on them alone, and never of an order"] = playing(function(play)
		for i = 0, 60 do
			play.attacks:add(i % 10 * 3, i // 10 * 3)
			if i % 6 == 5 then
				pass(play, 4)
				play.compare(`{i} came`)
			end
		end
		local told = play.step.told
		play.compare("they stand")
		told.moved, told.levels, told.colors, told.made = 0, 0, 0, 0
		play.compare("nothing went by")
		assert.equal(told, { moved = 0, levels = 0, colors = 0, made = 0 })
		-- A quarter of a minute goes by, and the first of them end, one after another.
		pass(play, 850, true)
		play.compare("they are old")
		told.moved, told.levels, told.made = 0, 0, 0
		local before = play.apart.told
		before.moved, before.levels = 0, 0
		for i = 1, 20 do
			pass(play, 4, true)
			play.compare(`they end, {i}`)
		end
		assert.equal(next(painted(play.step.parent)), nil)
		assert.equal({ told.moved, told.levels, told.made }, { 0, 0, 0 })
		assert.truthy(before.moved > 300, `{before.moved} of those drawn by themselves have the place of another one`)
	end),

	["many marks in one place are one"] = playing(function(play)
		play.map.zoom = 4
		for x = 10, 19 do
			for y = 10, 19 do
				play.attacks:add(x, y)
			end
		end
		pass(play, 1)
		play.step.frame()
		-- A tile is a pixel or so there, and two of them one mark each way.
		local made = play.step.told.made
		assert.truthy(made >= 4 * 4 and made <= 36 * 4, `{made} sides`)
	end),

	["a large fight has a mark for each few pixels of the small map, each one object, and pulses without a word to them"] = playing(
		function(play)
			play.map.zoom = 4
			-- 400 places, of which each fourth comes again and again, in a front of half the map.
			local at = 0
			local function hits(count: number)
				for _ = 1, count do
					play.attacks:add(4 + at % 25, 8 + at // 25 % 16)
					at += 1
				end
			end
			hits(400)
			for _ = 1, 40 do
				pass(play, 2)
				play.step.frame()
				play.apart.frame()
			end
			local told, before = play.step.told, play.apart.told
			-- One for each width that a mark has as it pulses.
			assert.truthy(told.made <= 160 * 2, `{told.made} objects for {before.made}`)
			assert.truthy(before.made >= 1600, `{before.made}`)
			told.moved, told.colors, before.moved, before.colors = 0, 0, 0, 0
			for _ = 1, 40 do
				hits(10)
				pass(play, 2)
				play.step.frame()
				play.apart.frame()
			end
			assert.equal(told.moved, 0)
			assert.truthy(told.colors <= 40 * 12, `{told.colors} colors for {before.colors}`)
			assert.truthy(before.moved > 40 * 400, `{before.moved}`)
		end
	),

	["a camera that is pushed about by a pixel of the small map has it drawn no more often than one that stands"] = ingame(
		function(shown: clients.Shown)
			local drawn = 0
			local draw = MinimapRenderer.drawEntities
			MinimapRenderer.drawEntities = function(...: any)
				drawn += 1
				draw(...)
			end
			-- Where the camera is when the interface looks, however the game follows the player.
			-- In the middle of the world, for at its edge the small map stands. And near, so that a step is seen.
			local x, y, away = Vars.world:unitWidth() / 2, Vars.world:unitHeight() / 2, 0
			Vars.renderer.minimap.zoom = 1
			local next = Panes.next
			Panes.next = function(...: any)
				Core.camera.position.x, Core.camera.position.y = x + away, y
				next(...)
			end
			-- In a second, with the camera by so much more to the right in each frame.
			local function draws(by: number, shakes: boolean): number
				shown.frame(180)
				drawn = 0
				for i = 1, 60 do
					away += if shakes and i % 2 == 0 then -by else by
					shown.frame(1)
				end
				return drawn
			end
			local stands, shaken, moved = draws(0, false), draws(1.5, true), draws(0.8, false)
			local told = `{stands} standing, {shaken} shaken, {moved} moved`
			assert.truthy(stands <= 8, told)
			assert.truthy(shaken <= 8, told)
			assert.truthy(moved >= 12, told)
		end
	),
})
