--!strict
-- Rodustry: original file (GPL-3.0).
-- FogRenderer against Java's by fogrenderer.json (tools/extract/VectorsRenderers.java): four worlds, ten frames each, as
-- the player's team, the static fog's rule, the colors, what was seen and the world's size change. One renderer draws
-- them all, as the game's does.
local assert = require("../../assert")
local BlockIndexer = require("../../../src/core/ai/BlockIndexer")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local Fill: any = require("../../../src/core/arc/graphics/g2d/Fill")
local FogControl: any = require("../../../src/core/game/FogControl")
local FogRenderer = require("../../../src/core/graphics/FogRenderer")
local GameState = require("../../../src/core/core/GameState")
local Groups: any = require("../../../src/core/gen/Groups")
local Num = require("../../../src/core/java/Num")
local Team = require("../../../src/core/game/Team")
local Tiles = require("../../../src/core/world/Tiles")
local Vars: any = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local drawn = require("../../drawn")
local frames = require("../../frames")
local json = require("../../../tools/json")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")

local Bits = require("../../../src/core/arc/struct/Bits")

local f32 = Num.f32

local worlds: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/fogrenderer.json"))

local function run(fog: any, w: any, name: string): { string }
	local rules = Vars.state.rules
	local failures: { string } = {}
	Vars.player = nil
	rules.fog = false
	local tiles = Vars.world:resize(w.width, w.height)
	Vars.world:beginMapLoad()
	tiles:fill()
	for _, tile in tiles do
		tile:setFloor(Vars.content:block("stone"):asFloor())
	end
	Vars.world:endMapLoad()
	for _, entry in w.puts do
		Vars.world:tile(entry[2], entry[3]):setBlock(Vars.content:block(entry[4]), Team.get(entry[5]), entry[6])
	end
	for _, entry in w.units do
		local unit = Vars.content:unit(entry[1]):create(Team.get(entry[2]))
		unit:set(f32(entry[3]), f32(entry[4]))
		unit.team:data().units:add(unit)
	end

	local seed = 0
	-- VectorsRenderers.discovered.
	Vars.fogControl = {
		getDiscovered = function(_self: any, of: any): any
			if of == Team.derelict then
				return nil
			end
			local bits = Bits.new(w.width * w.height)
			for i = 0, w.width * w.height - 1 do
				if (i * 7 + seed + of.id * 3) % 11 < 3 then
					bits:set(i)
				end
			end
			return bits
		end,
	}
	Vars.player = { team = Team.sharded }

	local list = drawn.setupRenderer()
	local frame = frames.new(list)
	for f, want in w.frames do
		local where = `{name}, frame {f}`
		seed, Vars.player.team = f - 1, Team.get(want.team)
		rules.staticFog = want.static
		rules.dynamicColor:set(0.1, 0.2, 0.3, 1).a = if want.alpha == "NaN" then 0 / 0 else want.alpha
		rules.staticColor:set(0.3, 0, 0.1, 0.5)
		local camera = Core.camera
		camera.position:set(f32(want.camera[1]), f32(want.camera[2]))
		camera:resize(f32(want.camera[3]), f32(want.camera[4]))
		camera:update()
		for i = 1, #want.events, 3 do
			fog:handleEvent(FogControl.FogEvent.get(want.events[i], want.events[i + 1], want.events[i + 2], want.team))
		end
		if f == #w.frames then
			Vars.world.tiles = Tiles.new(w.width + 3, w.height + 2)
		end
		list:begin()
		Draw.reset()
		Draw.z(0)
		Draw.color(0.5, 0.25, 1, 0.5)
		Draw.proj(camera)
		fog:drawFog()
		list:finish()
		frame.buffers = { [fog:getStaticTexture()] = "static", [fog:getDynamicTexture()] = "dynamic" }
		table.insert(failures, frames.difference(where, frames.events(frame), want.drawn))
		assert.equal(
			{ fog:getStaticTexture():getMagFilter().name, fog:getDynamicTexture():getMagFilter().name },
			want.filters,
			where
		)
	end
	for _, data in Vars.state.teams:getActive() do
		data.units:clear()
	end
	drawn.teardownRenderer()
	Groups.clear()
	return failures
end

-- Calls play with a renderer of the fog, in a game with content and no world yet.
local function playing(play: (fog: any) -> ())
	Vars.init()
	Vars.headless = true
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.state = GameState.new()
	local fog: any
	local _, registered = listeners.capture(function()
		Vars.indexer = BlockIndexer.new()
		Vars.world = World.new()
		fog = FogRenderer.new()
	end)
	listeners.add(registered)
	local ok, err = pcall(play, fog)
	listeners.remove(registered)
	assert.equal(ok, true, tostring(err))
end

return keep({ Core, Vars, Fill }, {
	["fog is drawn as Java draws it"] = function()
		local failures: { string } = {}
		playing(function(fog)
			for i, w in worlds do
				table.move(run(fog, w, `world {i}`), 1, 1000, #failures + 1, failures)
			end
		end)
		assert.equal(failures, {})
	end,

	-- A client doesn't draw the world in every frame (roblox/client/Stage), so what a team saw can wait as its player goes over to another.
	["what one team saw isn't drawn on the map of the next"] = function()
		playing(function(fog)
			Vars.world:resize(20, 20):fill()
			Vars.fogControl = {
				getDiscovered = function(): any
					return Bits.new(400)
				end,
			}
			Vars.player = { team = Team.sharded }
			local rules = Vars.state.rules
			rules.fog, rules.staticFog = true, true
			local list = drawn.setupRenderer()
			local seen: { number } = {}
			local poly = Fill.poly
			function Fill.poly(x: number, ...)
				table.insert(seen, x)
				poly(x, ...)
			end
			local function draw(): { number }
				table.clear(seen)
				list:begin()
				fog:drawFog()
				list:finish()
				return table.clone(seen)
			end
			draw()
			fog:handleEvent(FogControl.FogEvent.get(5, 5, 3, Team.sharded.id))
			assert.equal(draw(), { 5.5 })
			fog:handleEvent(FogControl.FogEvent.get(6, 5, 3, Team.sharded.id))
			fog:rest()
			Vars.player.team = Team.crux
			fog:handleEvent(FogControl.FogEvent.get(7, 5, 3, Team.crux.id))
			assert.equal(draw(), { 7.5 })
			assert.equal(draw(), {})
			drawn.teardownRenderer()
		end)
	end,
})
