--!strict
-- Rodustry: original file (GPL-3.0).
-- The map over the whole screen (MinimapFragment): the world isn't drawn behind it (roblox/client/Behind), its units are labels that go with it as it is
-- dragged (roblox/client/render/ScreenDots), and it is shown 15 times a second as it stands. These are counts, the same on every machine.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FogRenderer = require("../../src/core/graphics/FogRenderer") :: any
local ingame = require("./ingame")
local keep = require("../keep")
local Panes = require("../../src/view/Panes") :: any
local Renderer = require("../../src/core/core/Renderer") :: any
local Team = require("../../src/core/game/Team") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local UI = require("../../src/core/core/UI") :: any
local Vars = require("../../src/core/Vars") :: any

-- Counts how often a method is called.
local function calls(owner: any, name: string): () -> number
	local many, run = 0, owner[name]
	owner[name] = function(...: any): ...any
		many += 1
		return run(...)
	end
	return function(): number
		local count = many
		many = 0
		return count
	end
end

-- How many units are on the map, where the frame is that their labels are in, and where each of those is.
local function labels(): (number, any, { [any]: any })
	local dots = Core.scene.panes.of[Vars.ui.minimapfrag.elem].view.dots
	local many, places = 0, {}
	for unit, dot in dots.of do
		many += 1
		places[unit] = dot.sprite.object.Position
	end
	return many, dots.backend.gui.Position, places
end

-- What is on the map but its texts, as the screen has them: where each is, how large and in which color.
local function shapes(): { { number | string } }
	local out = {}
	local function gather(from: any, x: number, y: number)
		for _, object in from:GetChildren() do
			local kind = object.ClassName
			if (kind ~= "Frame" and kind ~= "ImageLabel") or not object.Visible then
				continue
			end
			local at, size = object.Position, object.Size
			if object.Name == "Layer" then
				gather(object, x + at.X.Offset, y + at.Y.Offset)
			else
				-- A frame where there is no image, as here.
				local color = if kind == "Frame" then object.BackgroundColor3 else object.ImageColor3
				local left, top = x + at.X.Offset, y + at.Y.Offset
				local middleX, middleY = left + size.X.Offset / 2, top + size.Y.Offset / 2
				-- A turned sprite whose middle is beyond the edge is left out though some of it is seen, and a unit's label isn't.
				if
					middleX > 1
					and middleX < Core.graphics:getWidth() - 1
					and middleY < -1
					and middleY > 1 - Core.graphics:getHeight()
				then
					table.insert(out, {
						left,
						top,
						size.X.Offset,
						size.Y.Offset,
						object.Rotation % 360,
						`{math.round(color.R * 255)} {math.round(color.G * 255)} {math.round(color.B * 255)}`,
					})
				end
			end
		end
	end
	gather(Core.scene.panes.of[Vars.ui.minimapfrag.elem].view.backend.gui, 0, 0)
	return out
end

-- Whether each of some has one among the others that is the same to within a pixel and a degree.
local function alike(some: { { any } }, others: { { any } }): boolean
	local left = table.clone(others)
	for _, one in some do
		local found = nil
		for i, other in left do
			local same = one[6] == other[6]
			for n = 1, 4 do
				same = same and math.abs(one[n] - other[n]) <= 1
			end
			if same and math.abs((one[5] - other[5] + 180) % 360 - 180) <= 2 then
				found = i
				break
			end
		end
		if found == nil then
			return false
		end
		table.remove(left, found)
	end
	return #left == 0
end

return keep({ Core, FogRenderer, Panes, Renderer, Time, UI, Vars }, {
	["the world isn't drawn behind the map over the whole screen, and is there again as it goes"] = ingame(
		function(shown: clients.Shown)
			local map, draws, fogs = Vars.ui.minimapfrag, calls(Renderer, "draw"), calls(FogRenderer, "drawFog")
			local world = shown.player.world
			local WorldView = world.load("roblox/client/render/WorldView")
			local show, pictures, backend = WorldView.show, 0, nil :: any
			WorldView.show = function(self: any, ...: any): any
				pictures += 1
				backend = self.backend
				return show(self, ...)
			end
			shown.frame(60)
			pictures = 0
			shown.frame(64)
			assert.equal({ pictures, backend.seen } :: any, { 32, true } :: any)
			-- The camera is away from the frame after the one that has the map's black, and never before.
			map:toggle()
			local function black(): boolean
				local held = Core.scene.panes.of[map.elem]
				return held ~= nil and held.view ~= nil and held.view.backend.seen
			end
			local frames = 0
			while backend.seen do
				local was = black()
				shown.frame(1)
				frames += 1
				assert.truthy(backend.seen or was, "nothing is on the screen")
				assert.truthy(frames <= 3, "the world is still drawn")
			end
			local pane = Core.scene.panes.of[map.elem].view.backend
			pictures = 0
			local ground = 0
			for _, object in pane.gui:GetDescendants() do
				if object.ClassName ~= "Frame" or object.Name == "Layer" then
					continue
				end
				local size, color = object.Size, object.BackgroundColor3
				if
					size.X.Offset >= Core.graphics:getWidth()
					and size.Y.Offset >= Core.graphics:getHeight()
					and color.R + color.G + color.B == 0
					and (object.BackgroundTransparency or 0) == 0
				then
					ground += 1
				end
			end
			assert.equal(ground, 1)
			local tick = Vars.state.tick
			shown.frame(240)
			assert.equal(pictures, 0)
			assert.near(Vars.state.tick - tick, 240, 0.1)
			-- The fog on the map is as new as ever, without the world.
			Vars.state.rules.fog = true
			fogs()
			shown.frame(120)
			assert.equal({ pictures, backend.seen } :: any, { 0, false } :: any)
			local drawn = fogs()
			assert.truthy(drawn >= 8 and drawn <= 9, `the fog was drawn {drawn} times`)
			Vars.state.rules.fog = false
			map:toggle()
			draws()
			shown.frame(1)
			assert.equal({ draws(), pictures, backend.seen } :: any, { 1, 1, true } :: any)
			shown.frame(30)
			pictures = 0
			shown.frame(64)
			assert.equal(pictures, 32)
			WorldView.show = show
		end
	),

	["the units on the map go with it as one as it is dragged, and it is shown 15 times a second"] = ingame(
		function(shown: clients.Shown)
			local map, world = Vars.ui.minimapfrag, Vars.world
			for i = 1, 40 do
				local unit = Vars.content:unit("dagger"):create(if i % 2 == 0 then Team.crux else Team.sharded)
				unit:set(world:unitWidth() * (0.3 + 0.01 * i), world:unitHeight() * (0.3 + 0.01 * (i * 7 % 40)))
				unit.id = 90000 + i
				unit:add()
				unit.rotation = i * 9
			end
			map:toggle()
			shown.frame(10)
			local many, at, before = labels()
			assert.truthy(many >= 40, `{many} units`)
			local entities = calls(Vars.renderer.minimap, "drawEntities")
			shown.frame(60)
			-- The small one, below it, is drawn too, if seldom.
			local drawn = entities()
			assert.truthy(drawn >= 14 and drawn <= 20, `drawn {drawn} times`)

			map.panx += 30 / map.zoom
			map.pany -= 20 / map.zoom
			shown.frame(8)
			local _, now, after = labels()
			assert.equal(now.X.Offset - at.X.Offset, 30)
			assert.equal(now.Y.Offset - at.Y.Offset, 20)
			local moved = 0
			for unit, place in before do
				moved += if after[unit] ~= place then 1 else 0
			end
			assert.truthy(moved <= 2, `{moved} labels moved`)

			-- It looks the same as with a sprite for each.
			for _, zoom in { 1, 1.7, 3 } do
				map.zoom = zoom
				shown.frame(8)
				local kept = shapes()
				Panes.DOTS = false
				shown.frame(8)
				local apart = shapes()
				Panes.DOTS = true
				assert.truthy(#apart >= if zoom == 1 then 40 else 10, `{#apart} shapes`)
				assert.truthy(alike(apart, kept), `at {zoom} they are elsewhere: {#kept} and {#apart}`)
			end

			-- As it is zoomed each has another place and another size, and those beyond the screen's edge have none.
			map.zoom = 10
			shown.frame(8)
			assert.truthy(labels() < many)
			map.zoom = 1
			shown.frame(8)
			assert.equal(labels(), many)
		end
	),
})
