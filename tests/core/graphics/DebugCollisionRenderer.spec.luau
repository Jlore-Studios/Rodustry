--!strict
-- Rodustry: original file (GPL-3.0).
-- DebugCollisionRenderer against Java's by collisions.json (tools/extract/VectorsRenderers.java): two worlds of walls and
-- units, eight frames each, some with the tiles to avoid.
local assert = require("../../assert")
local Core: any = require("../../../src/core/arc/Core")
local DebugCollisionRenderer = require("../../../src/core/graphics/DebugCollisionRenderer")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local Fill = require("../../../src/core/arc/graphics/g2d/Fill")
local GameState = require("../../../src/core/core/GameState")
local Groups: any = require("../../../src/core/gen/Groups")
local Num = require("../../../src/core/java/Num")
local Puddle: any = require("../../../src/core/entities/Puddle")
local Sprites = require("../../../src/view/Sprites")
local Team: any = require("../../../src/core/game/Team")
local Vars: any = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local drawn = require("../../drawn")
local frames = require("../../frames")
local json = require("../../../tools/json")
local keep = require("../../keep")

local f32 = Num.f32

local worlds: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/collisions.json"))

-- VectorsRenderers.Avoid.
local function avoid(): buffer
	local size = Vars.world:width() * Vars.world:height()
	local all = buffer.create(size * 4)
	for i = 0, size - 1 do
		local value = if i % 7 == 0 then i + 1 elseif i % 11 == 0 then -2147483648 else 0
		buffer.writei32(all, i * 4, value)
	end
	return all
end

local function run(list: any, w: any, name: string, failures: { string })
	local world = Vars.world
	Groups.clear()
	local tiles = world:resize(w.width, w.height)
	world:beginMapLoad()
	tiles:fill()
	for _, tile in tiles do
		tile:setFloor(Vars.content:block("stone"):asFloor())
	end
	world:endMapLoad()
	for _, entry in w.puts do
		world:tile(entry[2], entry[3]):setBlock(Vars.content:block(entry[4]), Team.get(entry[5]), entry[6])
	end
	for _, entry in w.units do
		local unit = Vars.content:unit(entry[1]):create(Team.get(entry[2]))
		unit:set(f32(entry[3]), f32(entry[4]))
		unit.elevation = entry[5]
		unit:add()
	end
	-- Something that is drawn and collides with nothing.
	local puddle = Puddle.create()
	puddle.tile = world:tile(9, 9)
	puddle.liquid = Vars.content:liquid("water")
	puddle:set(76, 76)
	puddle:add()
	for f, now in w.frames do
		local camera = Core.camera
		camera.position:set(f32(now.camera[1]), f32(now.camera[2]))
		camera:resize(f32(now.camera[3]), f32(now.camera[4]))
		camera:update()
		Vars.debugDrawAvoidance = now.avoidance
		Vars.avoidance = {
			getAvoidance = function(): buffer?
				return if now.none then nil else avoid()
			end,
		}
		local frame = frames.new(list)
		list:begin()
		Draw.reset()
		Draw.z(0)
		Draw.proj(camera)
		DebugCollisionRenderer.draw()
		-- How it leaves the batch.
		Fill.rect(10, 20, 30, 40)
		list:finish()
		table.insert(failures, frames.difference(`{name}, frame {f}`, frames.events(frame), now.drawn))
	end
end

return keep({ Core, Vars }, {
	["what collides is drawn as Java draws it"] = function()
		Vars.init()
		Vars.headless = true
		Vars.content:createBaseContent()
		Vars.content:init()
		Vars.state = GameState.new()
		local list = drawn.setupRenderer()
		Core.atlas = Sprites.atlas()
		Vars.world = World.new()
		-- A unit too many goes in the next frame, which never comes.
		Core.app = { post = function() end }
		Vars.player = { team = Team.sharded }
		-- As a game has them: a type that is loaded is seen from as far as its sprite reaches.
		for _, name in { "dagger", "flare", "fortress", "crawler", "mono", "atrax" } do
			Vars.content:unit(name):load()
		end
		local failures: { string } = {}
		local ok, err = xpcall(function()
			for i, w in worlds do
				run(list, w, `world {i - 1}`, failures)
			end
		end, debug.traceback)
		Groups.clear()
		drawn.teardownRenderer()
		assert.equal(ok, true, tostring(err))
		assert.equal(failures, {})
	end,
})
