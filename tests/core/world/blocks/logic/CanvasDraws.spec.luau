--!strict
-- Rodustry: original file (GPL-3.0).
-- What canvases draw, beside each other and apart, and what their plans do in a schematic, pixels included, against
-- upstream's by canvases.json (tools/extract/VectorsView.java).
local assert = require("../../../../assert")
local BuildPlan = require("../../../../../src/core/entities/units/BuildPlan")
local Core = require("../../../../../src/core/arc/Core")
local Draw = require("../../../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../../../drawn")
local Groups: any = require("../../../../../src/core/gen/Groups")
local images = require("../../../../images")
local InputHandler: any = require("../../../../../src/core/input/InputHandler")
local json = require("../../../../../tools/json")
local keep = require("../../../../keep")
local Pixmap = require("../../../../../src/core/arc/graphics/Pixmap")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Sprites = require("../../../../../src/view/Sprites")
local Team = require("../../../../../src/core/game/Team")
local Vars = require("../../../../../src/core/Vars")
local World = require("../../../../../src/core/core/World")

return keep({ Core, Vars }, {
	["canvases and their plans draw as Java's do"] = function()
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		local list = drawn.setupRenderer()
		Core.atlas = Sprites.atlas()
		local world = World.new()
		Vars.world = world
		local stone = Vars.content:block("stone")
		for w, case in json.decode(require("@lune/fs").readFile("data/upstream/vectors/canvases.json")) do
			Groups.clear()
			local tiles = world:resize(20, 20)
			world:beginMapLoad()
			tiles:fill()
			for _, tile in tiles do
				tile:setFloor(stone)
			end
			world:endMapLoad()
			local block = Vars.content:block(case.block)
			block:loadIcon()
			block:load()
			block.previewTexture = nil
			local plans = Seq.new()
			for i, put in case.puts do
				local data = images.fromHex(put[3])
				world:tile(put[1], put[2]):setBlock(block, Team.sharded, 0)
				local build = world:build(put[1], put[2])
				build:configureAny(data)
				local pixmap = block:makePixmap(data, Pixmap.new(block.canvasSize, block.canvasSize))
				assert.equal(buffer.tostring(build:packPixmap(pixmap)), buffer.tostring(images.fromHex(put[4])))
				local plan = BuildPlan.new(put[1], put[2], 0, block, if case.plans[i][1] then data else nil)
				plan.worldContext = case.plans[i][2]
				plans:add(plan)
			end

			Vars.renderer.drawDisplays = case.displays
			list:begin()
			Draw.reset()
			Draw.z(30)
			for _, plan in plans do
				world:build(plan.x, plan.y):draw()
			end
			list:finish()
			assert.equal(drawn.difference(list, case.buildings), nil, `world {w}`)

			local query = InputHandler.QueryEachable.new(nil, { plans })
			list:begin()
			for _, plan in plans do
				block:drawPlanRegion(plan, query)
			end
			list:finish()
			assert.equal(drawn.difference(list, case.planned), nil, `world {w}'s plans`)
		end
		Groups.clear()
		Draw.reset()
		Draw.z(0)
		drawn.teardownRenderer()
	end,

	["a canvas's texture changes only when its pixels do, and goes with it"] = function()
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		local block = Vars.content:block("canvas")
		local build: any = block:newBuilding():create(block, Team.sharded)
		Vars.headless = true
		build:updateTexture()
		assert.equal(build.texture, nil, "a server has none")
		Vars.headless = false
		build:updateTexture()
		local texture, image = build.texture, build.texture.image
		assert.equal(texture.width, 12)
		build:updateTexture()
		assert.truthy(texture.image == image)
		build:setPixel(14, 3)
		assert.equal(build:getPixel(14), 3)
		build:updateTexture()
		assert.truthy(build.texture == texture and texture.image ~= image)
		assert.equal(texture.image:getRaw(2, 1), block.palette[4])
		assert.equal(build.invalidated, false)
	end,
})
