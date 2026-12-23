--!strict
-- Rodustry: original file (GPL-3.0).
-- World's filter context against Java's: small maps loaded through it with every kind of filter. What the load's events
-- see, how far the filters drew from Mathf.rand, and every tile after it. tools/extract/VectorsWorldMaps.java writes data/upstream/vectors/world-filters.json.
local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local keep = require("../../keep")

local Core: any = require("../../../src/core/arc/Core")
local EventType: any = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local Logic: any = require("../../../src/core/core/Logic")
local Long = require("../../../src/core/java/Long")
local Mathf: any = require("../../../src/core/arc/math/Mathf")
local Rules: any = require("../../../src/core/game/Rules")
local Team: any = require("../../../src/core/game/Team")
local Vars: any = require("../../../src/core/Vars")

local NULL = table.freeze({})
local java: any = json.decode(fs.readFile("data/upstream/vectors/world-filters.json"), { null = NULL })

return keep({ Core, Vars }, {
	["maps with filters load as Java's do"] = function()
		Vars.headless = true
		Vars.init()
		Vars.content:createBaseContent()
		Vars.initWorld()
		Vars.content:init()
		local logic = Logic.new()
		local told: { string } = {}
		local context: any
		Events.on(EventType.WorldLoadBeginEvent, function()
			table.insert(told, `begin {context.isGenerating()}`)
		end)
		Events.on(EventType.WorldLoadEndEvent, function()
			table.insert(told, `end {context.isGenerating()} {Long.toDecimal(Mathf.rand.seed0hi, Mathf.rand.seed0lo)}`)
		end)
		Events.on(EventType.WorldLoadEvent, function()
			table.insert(told, `load {context.isGenerating()}`)
		end)

		assert.truthy(#java >= 36, "Java's maps")
		for number, case in java do
			local label = `map {number}, {if case.filters == NULL then "the default filters" else case.filters}`
			Vars.state.rules = Rules.new()
			logic:reset()
			Mathf.rand:setSeed(case.seed)
			table.clear(told)
			context = Vars.world:filterContext({
				filters = function()
					return Vars.maps:readFilters(if case.filters == NULL then nil else case.filters)
				end,
			})
			assert.equal(context.isMap(), case.isMap, label)
			local w = case.w
			context.begin()
			context.resize(w, case.h)
			for i = 0, w * case.h - 1 do
				context.create(i % w, i // w, case["in"][i * 3 + 1], case["in"][i * 3 + 2], case["in"][i * 3 + 3])
			end
			if #case.spawns > 0 then
				local shard, spawn = Vars.content:block("core-shard"), Vars.content:block("spawn")
				context.tile(case.spawns[1]):setBlock(shard, Team.sharded, 0)
				context.tile(case.spawns[2]):setBlock(shard, Team.sharded, 0)
				context.tile(case.spawns[3]):setOverlay(spawn)
				context.tile(case.spawns[4]):setOverlay(spawn)
			end
			context.finish()

			assert.equal(table.concat(told, ", "), table.concat(case.told, ", "), label)
			local at = 0
			for _, tile in Vars.world.tiles do
				for what, value in { tile:floorID(), tile:overlayID(), tile:blockID(), tile.data } do
					at += 1
					if value ~= case.out[at] then
						local name = ({ "floor", "overlay", "block", "data" })[what]
						error(`{label}: {name} at {tile.x}, {tile.y} is {value}, and Java's {case.out[at]}`, 0)
					end
				end
			end
			assert.equal(at, #case.out, label)
		end
	end,
})
