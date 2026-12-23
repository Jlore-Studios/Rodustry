--!strict
-- Rodustry: original file (GPL-3.0).
-- What the blocks of world/blocks/logic draw, and their cursors, against upstream's own (tools/extract/VectorsSystems.java,
-- logicdraws.json): scenes of a processor, its links, the units that it controls, switches and messages. Java's renderer
-- pixelates there, which leaves out text: a headless game has no fonts.
local assert = require("../../../../assert")
local Block: any = require("../../../../../src/core/world/Block")
local bullets = require("../../../../bullets")
local Core: any = require("../../../../../src/core/arc/Core")
local Draw = require("../../../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../../../drawn")
local fs = require("@lune/fs")
local Groups: any = require("../../../../../src/core/gen/Groups")
local json = require("../../../../../tools/json")
local keep = require("../../../../keep")
local Lines = require("../../../../../src/core/arc/graphics/g2d/Lines")
local LogicAI = require("../../../../../src/core/ai/types/LogicAI")
local Num = require("../../../../../src/core/java/Num")
local Point2 = require("../../../../../src/core/arc/math/geom/Point2")
local Team = require("../../../../../src/core/game/Team")
local Texture = require("../../../../../src/core/arc/graphics/Texture")
local Vars: any = require("../../../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/logicdraws.json"))

-- VectorsSystems.SWITCH_REGIONS.
local SWITCH_REGIONS = {
	{ "switch", 32, 32 },
	{ "switch-on", 30, 28 },
	{ "world-switch", 34, 32 },
	{ "world-switch-on", 26, 28 },
	{ "world-switch-team", 16, 18 },
}

local function float(bits: string): number
	return Num.intBitsToFloat(Num.int32(tonumber(bits, 16) :: number))
end

-- Runs body with the drawing of Java's scenes set up, and a list of the names that drawPlaceText was given.
local function drawing(body: (list: any, texts: { any }) -> ()): () -> ()
	return bullets.headless(function()
		local list = drawn.setup()
		for _, r: any in SWITCH_REGIONS do
			Core.atlas:addRegion(r[1], Texture.new(r[1], r[2], r[3]), 0, 0, r[2], r[3])
		end
		Vars.content:block("switch"):load()
		Vars.content:block("world-switch"):load()
		Vars.renderer = { pixelate = true }
		local texts: { any } = {}
		local drawPlaceText = Block.drawPlaceText
		Block.drawPlaceText = function(block: any, text: string, x: number, y: number, valid: any): number
			table.insert(texts, { text, x, y, valid })
			return drawPlaceText(block, text, x, y, valid)
		end
		local ok, err = pcall(body, list, texts)
		Block.drawPlaceText = drawPlaceText
		Draw.reset()
		if not ok then
			error(err, 0)
		end
	end)
end

local did: { [string]: (...any) -> () } = {
	rule = function(name: string, value: boolean)
		Vars.state.rules[name] = value
	end,
	place = function(name: string, x: number, y: number, team: number)
		Vars.world:tile(x, y):setBlock(Vars.content:block(name), Team.all[team + 1], 0)
	end,
	link = function(x: number, y: number)
		local processor = Vars.world:build(22, 22)
		processor.block.configurations:get(Block.INTEGER)(processor, Point2.pack(x, y))
	end,
	team = function(x: number, y: number, team: number)
		Vars.world:build(x, y).team = Team.all[team + 1]
	end,
	disable = function(x: number, y: number)
		Vars.world:build(x, y).enabled = false
	end,
	remove = function(x: number, y: number)
		Vars.world:tile(x, y):setAir()
	end,
	unit = function(x: string, y: string, rotation: string, size: string, bx: number?, by: number?)
		local unit = Vars.content:unit("flare"):create(Team.sharded)
		unit:set(float(x), float(y))
		unit.rotation = float(rotation)
		unit.hitSize = float(size)
		if bx ~= nil then
			local ai = LogicAI.new()
			ai.controller = Vars.world:build(bx, by)
			unit:setController(ai)
		end
		Groups.unit:add(unit)
	end,
	player = function(team: number)
		Vars.player = { team = Team.all[team + 1] }
	end,
}

local function sceneOf(n: number)
	bullets.emptyWorld(40, 40)
	Groups.clear()
	for _, step in vectors.scenes[n].did do
		did[step[1]](table.unpack(step, 2))
	end
	Draw.reset()
end

return keep({ Core, Vars }, {
	["scenes draw what Java's draw, and have its cursors"] = drawing(function(list, texts)
		local counts: { [string]: number } = {}
		for n, scene in vectors.scenes do
			sceneOf(n)
			for i, call in scene.calls do
				local method, x, y, want = call[1], call[2], call[3], call[4]
				local at = `scene {n}, call {i}: {method} at {x}, {y}`
				local build = Vars.world:build(x, y)
				counts[method] = (counts[method] or 0) + 1
				if method == "getCursor" then
					assert.equal(build:getCursor().name, want, at)
					continue
				end
				list:begin()
				table.clear(texts)
				if method == "drawPlace" then
					Vars.world:build(22, 22).block:drawPlace(x, y, 0, true)
				else
					build[method](build)
				end
				Draw.rect("plain", 1, 2)
				Lines.line(3, 4, 5, 6)
				local difference = drawn.difference(list, want)
				assert.truthy(difference == nil, `{at}: {difference}`)
				if method == "drawConfigure" and x == 22 and y == 22 then
					local names = {}
					for _, link in build.links do
						local other = Vars.world:build(link.x, link.y)
						if build:validLink(other) then
							table.insert(names, { link.name, other:tileX(), other:tileY(), true } :: { any })
						end
					end
					assert.equal(texts, names, at)
				end
			end
		end
		for _, method in { "drawPlace", "drawSelect", "drawConfigure", "draw", "getCursor" } do
			assert.truthy((counts[method] or 0) > 0, method)
		end
	end),

	["the text on the map waits for fonts"] = drawing(function()
		sceneOf(4)
		Vars.state.rules.editor = true
		local processor = Vars.world:build(22, 22)
		assert.equal(processor.block.name, "world-processor")
		processor:drawSelect()
		Vars.renderer.pixelate = false
		processor:drawSelect() -- without a tag
		processor.tag = "door"
		assert.errors(function()
			processor:drawSelect()
		end, "not yet ported (fonts)")
		Vars.renderer.pixelate = true
		processor:drawSelect()
		processor.tag = nil
		processor.iconTag = 63000
		assert.errors(function()
			processor:drawSelect()
		end, "not yet ported (fonts)")
		processor.iconTag = 0
		did.place("message", 2, 2, 1)
		local message = Vars.world:build(2, 2)
		Vars.renderer.pixelate = false
		assert.errors(function()
			message:drawSelect()
		end, "not yet ported (fonts)")
		Vars.renderer.pixelate = true
		message:drawSelect()
	end),
})
