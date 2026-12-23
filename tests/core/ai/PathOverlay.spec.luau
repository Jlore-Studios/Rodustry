--!strict
-- Rodustry: original file (GPL-3.0).
-- What ControlPathfinder.showDebug draws, against Java's by pathoverlay.json (tools/extract/VectorsRenderers.java):
-- clusters with their portals and connections, and flow fields with the weight under the mouse.
local assert = require("../../assert")
local ControlPathfinder: any = require("../../../src/core/ai/ControlPathfinder")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local EventType: any = require("../../../src/core/game/EventType")
local Fill = require("../../../src/core/arc/graphics/g2d/Fill")
local Fonts: any = require("../../../src/core/ui/Fonts")
local GameState: any = require("../../../src/core/core/GameState")
local IntMap = require("../../../src/core/arc/struct/IntMap")
local IntSeq = require("../../../src/core/arc/struct/IntSeq")
local Lines: any = require("../../../src/core/arc/graphics/g2d/Lines")
local LongSeq = require("../../../src/core/arc/struct/LongSeq")
local Num = require("../../../src/core/java/Num")
local Pathfinder: any = require("../../../src/core/ai/Pathfinder")
local Sprites = require("../../../src/view/Sprites")
local Team: any = require("../../../src/core/game/Team")
local Vars: any = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")
local drawn = require("../../drawn")
local frames = require("../../frames")
local gamefonts = require("../../gamefonts")
local json = require("../../../tools/json")
local keep = require("../../keep")
local listeners = require("../../../tools/listeners")

local f32 = Num.f32

local vectors: any = json.decode(require("@lune/fs").readFile("data/upstream/vectors/pathoverlay.json"))

local function ints(values: { number }): buffer
	local all = buffer.create(#values * 4)
	for i, value in values do
		buffer.writei32(all, (i - 1) * 4, value)
	end
	return all
end

local function clusterOf(sides: { any }): any
	local cluster: any = { portals = {}, portalConnections = {} }
	for d = 1, 4 do
		local side = sides[d]
		if type(side) == "table" then
			local portals = IntSeq.new()
			for _, pos in side[1] do
				portals:add(pos)
			end
			cluster.portals[d] = portals
			if type(side[2]) == "table" then
				local all: any = {}
				for i, list in side[2] do
					if type(list) == "table" then
						local connections = LongSeq.new()
						for _, edge in list do
							connections:add(ControlPathfinder.IntraEdge.get(edge[1], edge[2], f32(edge[3])))
						end
						all[i] = connections
					end
				end
				cluster.portalConnections[d] = all
			end
		end
	end
	return cluster
end

return keep({ Core, Vars, Fonts, ControlPathfinder, Pathfinder }, {
	["the debug overlay is drawn as Java draws it"] = function()
		Vars.init()
		Vars.headless = true
		Vars.content:createBaseContent()
		Vars.content:init()
		Vars.state = GameState.new()
		local list = drawn.setupRenderer()
		Core.atlas = Sprites.atlas()
		local scl = Draw.sclField
		Draw.sclField = 1 / Core.atlas:find("scale_marker").width
		Fonts.outline = gamefonts.font("outline", gamefonts.world())
		local mouse: any
		Core.input = {
			mouseWorldX = function(): number
				return f32(mouse[1])
			end,
			mouseWorldY = function(): number
				return f32(mouse[2])
			end,
		}
		local path: any
		local _, registered = listeners.capture(function()
			Vars.world = World.new()
			Vars.world:resize(vectors.width, vectors.height)
			-- Its listener is one of those it adds the first time one is made.
			ControlPathfinder.initialized = false
			ControlPathfinder.showDebug = true
			path = ControlPathfinder.new()
			ControlPathfinder.showDebug = false
		end)
		local draws: any
		for _, entry in registered do
			if entry.class == EventType.Trigger.draw then
				assert.equal(draws, nil)
				draws = entry.listener
			end
		end
		Vars.controlPath = path
		Pathfinder.wwidth = vectors.width
		Vars.pathfinder = setmetatable({ tiles = ints(vectors.packed) }, Pathfinder)

		local failures: { string } = {}
		local ok, err = xpcall(function()
			for f, want in vectors.frames do
				table.clear(path.clusters)
				if want.made then
					local costs: any = {}
					if want.holds then
						costs[1] = {}
						for _, entry in want.clusters do
							costs[1][entry[1] + 1] = clusterOf(entry[2])
						end
					end
					path.clusters[want.of + 1] = costs
				end
				path.fieldList:clear()
				for _, entry in want.fields do
					local fields = IntMap.new()
					for _, part in entry[2] do
						fields:put(part[1], ints(part[2]))
					end
					path.fieldList:add({ cost = ControlPathfinder.costTypes:get(entry[1]), fields = fields })
				end
				Vars.player = { team = Team.get(want.team) }
				mouse = want.mouse

				local frame = frames.new(list)
				list:begin()
				Draw.reset()
				Draw.z(3)
				Core.camera.position:set(160, 120)
				Core.camera:resize(320, 240)
				Core.camera:update()
				Draw.proj(Core.camera)
				draws(EventType.Trigger.draw)
				-- How it leaves the batch.
				Fill.rect(10, 20, 30, 40)
				Lines.line(1, 2, 3, 4)
				list:finish()
				table.insert(failures, frames.difference(`frame {f}`, frames.events(frame), want.drawn))
			end
		end, debug.traceback)
		Draw.sclField = scl
		drawn.teardownRenderer()
		assert.equal(ok, true, tostring(err))
		assert.equal(failures, {})
	end,
})
