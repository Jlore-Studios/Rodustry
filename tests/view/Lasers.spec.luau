--!strict
-- Rodustry: original file (GPL-3.0).
-- The lasers of power nodes that are kept (src/view/Lasers.luau) against the same nodes that draw themselves in every picture: the same
-- sprites and lights, whatever becomes of the nodes and their links, but for a color that may be a few of 255 off.
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local DrawList: any = require("../../src/view/DrawList")
local Fonts: any = require("../../src/core/ui/Fonts")
local Lasers: any = require("../../src/view/Lasers")
local LightRenderer: any = require("../../src/core/graphics/LightRenderer")
local Lod: any = require("../../src/core/graphics/Lod")
local Rand: any = require("../../src/core/arc/math/Rand")
local Renderer: any = require("../../src/core/core/Renderer")
local SpriteFrame = require("../../roblox/client/render/SpriteFrame")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local busyworld = require("../roblox/busyworld")
local keep = require("../keep")
local recording = require("../roblox/backend")

local X, Y = 360, 280
local TX, TY = X // 8, Y // 8
-- What a color may be off, in 1: less than STEP of Lasers, and as far as it goes in one picture.
local OFF = 10.5 / 255

type Rig = { list: any, backend: any, sprites: any, lights: { string } }

local function rig(kept: boolean): Rig
	local list, backend = DrawList.new(), recording()
	if kept then
		list.lasers = Lasers.new()
	end
	return { list = list, backend = backend, sprites = SpriteFrame.new(backend, {}), lights = {} }
end

-- What a light draws, as a text.
local function drawnBy(light: () -> ()): string
	local vert, out = Draw.vert, {}
	Draw.vert = function(_texture: any, vertices: { number })
		table.insert(out, table.concat(vertices, " "))
	end
	light()
	Draw.vert = vert
	return table.concat(out, "\n")
end

local function draw(one: Rig, builds: { any })
	local list, lights, was = one.list, Vars.renderer.lights, Core.batch
	Core.batch = list
	lights.lights:clear()
	list:begin()
	list:setSort(true)
	for _, build in builds do
		build:draw()
	end
	Draw.reset()
	Draw.flush()
	list:setSort(false)
	table.clear(one.lights)
	for _, light in lights.lights do
		table.insert(one.lights, drawnBy(light))
	end
	list:finish()
	one.sprites:show(list, X - 200, Y - 200, X + 200, Y + 200, 4)
	Core.batch = was
end

local function seen(one: Rig): { any }
	local out = one.backend.visible()
	for _, s in out do
		local look = s.look
		s.name = `{look.kind} {look.image} {look.u} {look.v} {math.round(s.x * 8)} {math.round(s.y * 8)} {math.round(
			s.width * 8
		)} {math.round(s.height * 8)} {math.round(s.rotation * 4) % 1440} {math.round(s.a * 250)}`
	end
	table.sort(out, function(a, b): boolean
		return a.name < b.name
	end)
	return out
end

-- What differs, or nil, and the most that a color is off.
local function differ(plain: Rig, kept: Rig): (string?, number)
	local all, others, most = seen(plain), seen(kept), 0
	if #all ~= #others then
		return `{#others} sprites, not {#all}`, 0
	end
	for i, a in all do
		local b = others[i]
		if a.name ~= b.name then
			return `{b.name}, not {a.name}`, 0
		end
		most = math.max(most, math.abs(a.r - b.r), math.abs(a.g - b.g), math.abs(a.b - b.b))
	end
	if table.concat(plain.lights, "\n") ~= table.concat(kept.lights, "\n") then
		return `{#kept.lights} lights, or others than the {#plain.lights}`, 0
	end
	return if most > OFF then `a color is {most * 255} off` else nil, most
end

type Game = {
	plain: Rig,
	kept: Rig,
	builds: { any },
	satisfaction: number,
	-- The next picture: how both have it.
	picture: (what: string) -> number,
	put: (name: string, x: number, y: number, team: any?) -> any,
	link: (a: any, b: any) -> (),
}

local function within(body: (game: Game) -> ()): () -> ()
	return function()
		local busy = busyworld.new(0, 900, 400)
		local time, graphics, lights = Time.time, Core.graphics, Vars.renderer.lights
		local ok, why = pcall(function()
			busyworld.look(X, Y, 1)
			Draw.sclField = 1 / 4
			Draw.reset()
			local rules = Vars.state.rules
			rules.lighting = false
			Vars.renderer.drawLight = true
			Vars.renderer.lights = LightRenderer.new()
			local frame = 1
			Core.graphics = setmetatable({
				getFrameId = function(): number
					return frame
				end,
			}, { __index = graphics })
			local game: Game
			game = {
				plain = rig(false),
				kept = rig(true),
				builds = {},
				satisfaction = 1,
				picture = function(what: string): number
					frame += 2
					Time.time += 2
					draw(game.plain, game.builds)
					draw(game.kept, game.builds)
					local differs, off = differ(game.plain, game.kept)
					assert.equal(differs, nil, what)
					return off
				end,
				put = function(name: string, x: number, y: number, team: any?): any
					local tile = Vars.world:tile(TX + x, TY + y)
					tile:setBlock(Vars.content:block(name), team or Team.sharded, 0)
					local build = tile.build
					-- Its network has as much power as the case says.
					build.power.graph = setmetatable({
						getSatisfaction = function(): number
							return game.satisfaction
						end,
					}, { __index = build.power.graph })
					if build.block.laserRange ~= nil then
						table.insert(game.builds, build)
					end
					return build
				end,
				link = function(a: any, b: any)
					a.power.links:add(b:pos())
					b.power.links:add(a:pos())
				end,
			}
			body(game)
		end)
		Time.time, Core.graphics, Vars.renderer.lights = time, graphics, lights
		busy.close()
		assert.truthy(ok, why)
	end
end

local function isKept(build: any): boolean
	return build.lasers ~= nil and build.lasers.pictures ~= nil
end

return keep({ Core, Vars, DrawList, Draw, Fonts, Lod, Renderer, Time }, {
	["whatever becomes of nodes and links, their lasers and lights are where upstream has them, at once"] = within(
		function(game)
			local a, b, c = game.put("power-node", 0, 0), game.put("power-node", 5, 0), game.put("power-node", 0, 4)
			local battery = game.put("battery", -4, 1)
			local rules = Vars.state.rules
			game.link(a, b)
			game.link(a, battery)
			local function change(what: string, act: () -> ())
				for n = 1, 3 do
					game.picture(`{n} before {what}`)
				end
				for _, build in game.builds do
					assert.truthy(isKept(build), `kept before {what}`)
				end
				act()
				for n = 1, 3 do
					game.picture(`{what}, picture {n}`)
				end
			end
			change("another link", function()
				game.link(c, a)
			end)
			assert.equal(#seen(game.plain), 3, "lasers are seen, without their ends at this zoom")
			change("one link less, and another", function()
				c.power.links:clear()
				a.power.links:removeValue(c:pos())
				game.link(c, b)
			end)
			change("a building that is gone", function()
				battery.tile:setBlock(Vars.content:block("air"))
			end)
			change("a larger one in its place", function()
				battery = game.put("battery-large", -4, 1)
				-- One way only, so that the node still names the place once it is gone.
				a.power.links:add(battery:pos())
			end)
			change("one of another team", function()
				battery.team = Team.crux
			end)
			change("its own again", function()
				battery.team = Team.sharded
			end)
			change("a node of another team", function()
				a.team = Team.crux
			end)
			change("a node of nobody's", function()
				a.team = Team.derelict
			end)
			change("the same team again", function()
				a.team = Team.sharded
			end)
			change("a wall as large in its place", function()
				battery.tile:setBlock(Vars.content:block("scrap-wall-huge"), Team.sharded, 0)
			end)
			change("and a battery", function()
				battery = game.put("battery-large", -4, 1)
			end)
			change("light", function()
				rules.lighting = true
				rules.ambientLight.a = 0.6
			end)
			assert.truthy(#game.plain.lights >= 2, "lights are seen")
			change("another link under light", function()
				game.link(c, a)
			end)
			change("darkness off", function()
				rules.lighting = false
			end)
			change("lasers half clear", function()
				Renderer.laserOpacity = 0.5
			end)
			change("the zoom", function()
				Lod.alpha1 = 0.5
			end)
			change("the zoom, for larger ones", function()
				Lod.alpha2 = 0.7
			end)
			change("no lasers", function()
				Renderer.laserOpacity = 0
			end)
			change("lasers again", function()
				Renderer.laserOpacity = 1
			end)
			change("other sprites", function()
				Draw.sclField = 1 / 2
			end)
			change("a node that was carried away and set down", function()
				b.x += 8
			end)
			change("no power", function()
				-- Each looks at its color in every other picture.
				game.satisfaction = 0.97
			end)
		end
	),

	["a color goes with the power, and few pictures tell of it"] = within(function(game)
		local nodes = {}
		for i = 0, 5 do
			nodes[i + 1] = game.put("power-node", i * 4 - 10, 0)
			if i > 0 then
				game.link(nodes[i], nodes[i + 1])
			end
		end
		local rand = Rand.new(4)
		for _ = 1, 4 do
			game.picture("still")
		end
		local told, pictures = 0, 60
		local tones = {}
		for _ = 1, pictures do
			-- a network whose power drains and comes back
			game.satisfaction = math.clamp(game.satisfaction + rand:range(0.01), 0, 1)
			game.picture("power that changes")
			for _, node in game.builds do
				for _, picture in node.lasers.pictures do
					if tones[picture] ~= nil and tones[picture] ~= picture.tone then
						told += 1
					end
					tones[picture] = picture.tone
				end
			end
		end
		assert.truthy(told > 10 and told < pictures * 5 / 2, `{told} of {pictures * 5} times`)
		-- All at once it is gone: two pictures later at the latest it shows.
		game.satisfaction = 0
		draw(game.kept, game.builds)
		Core.graphics = setmetatable({
			getFrameId = function(): number
				return 1e6
			end,
		}, { __index = Core.graphics })
		draw(game.plain, game.builds)
		draw(game.kept, game.builds)
		assert.equal((differ(game.plain, game.kept)), nil)
	end),

	["what a node keeps holds no other building"] = within(function(game)
		local a, b = game.put("power-node", 0, 0), game.put("power-node", 5, 0)
		game.link(a, b)
		for _ = 1, 4 do
			game.picture("still")
		end
		for _, value in a.lasers.stamp do
			assert.equal(type(value), "number")
		end
		assert.truthy(isKept(a))
	end),
})
