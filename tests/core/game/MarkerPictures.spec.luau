--!strict
-- Rodustry: original file (GPL-3.0).
-- Markers that show a logic display's buffer or a canvas's texture, against Java by markerpictures.json
-- (tools/extract/VectorsViewMarkers.java, which says what is in it), and CommandModeObjective on the units selected.
local AIController = require("../../../src/core/entities/units/AIController") :: any
local assert = require("../../assert")
local bullets = require("../../bullets")
local CanvasBlock = require("../../../src/core/world/blocks/logic/CanvasBlock") :: any
local CommandAI = require("../../../src/core/ai/types/CommandAI") :: any
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../drawn")
local DrawList = require("../../../src/view/DrawList")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType") :: any
local fs = require("@lune/fs")
local Groups: any = require("../../../src/core/gen/Groups")
local json = require("../../../tools/json")
local keep = require("../../keep")
local LogicDisplay = require("../../../src/core/world/blocks/logic/LogicDisplay") :: any
local LongSeq = require("../../../src/core/arc/struct/LongSeq")
local MapObjectives = require("../../../src/core/game/MapObjectives") :: any
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local Texture = require("../../../src/core/arc/graphics/Texture")
local Vars: any = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local null = "null"
local vectors: any = json.decode(fs.readFile("data/upstream/vectors/markerpictures.json"), { null = null })

-- VectorsViewMarkers' buildings, from 0.
local NAMES = { "logic-display", "canvas", "router", "tile-logic-display", "tile-logic-display" }
local SPOTS = { { 5, 5 }, { 10, 5 }, { 15, 5 }, { 20, 5 }, { 21, 5 } }

local function tileAt(i: number): any
	return Vars.world:tile(SPOTS[i + 1][1], SPOTS[i + 1][2])
end

local function at(i: number): any
	return tileAt(i).build
end

local function show(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local out = {}
	for i, item in value do
		out[i] = show(item)
	end
	return `[{table.concat(out, ", ")}]`
end

local function same(got: any, want: any): boolean
	if type(want) == "table" and type(got) == "table" then
		if #got ~= #want then
			return false
		end
		for i, value in want do
			if not same(got[i], value) then
				return false
			end
		end
		return true
	elseif type(want) == "number" and type(got) == "number" then
		return drawn.near(got, want)
	end
	return got == want
end

-- Runs body with Java's atlas and assets, and gives back what others share.
local function client(body: (list: any, lead: any) -> ()): () -> ()
	return bullets.headless(function()
		local list = drawn.setup()
		local function add(name: string)
			Core.atlas:addRegion(name, Texture.new(name, 32, 32), 0, 0, 32, 32)
		end
		for _, name in { "tile-logic-display-back", "logic-display", "canvas" } do
			add(name)
		end
		for i = 0, 46 do
			add(`tile-logic-display-{i}`)
		end
		for _, name in NAMES do
			Vars.content:block(name):load()
		end
		local lead = Vars.content:item("lead")
		lead.fullIcon = Core.atlas:find("half")
		local asset, assets = Texture.new("asset", 20, 10), Core.assets
		Core.assets = {
			isLoaded = function(_: any, name: string): boolean
				return name == "asset"
			end,
			get = function(): any
				return asset
			end,
		}
		Vars.player = nil
		Vars.renderer = { drawDisplays = true }

		local ok, problem = pcall(body, list, lead)
		lead.fullIcon, Core.assets = nil, assets
		if not ok then
			error(problem, 0)
		end
	end)
end

return keep({ Core, Vars }, {
	["a marker shows a display's or a canvas's picture as Java's does"] = client(function(list, lead)
		for n, steps in vectors.scenes do
			Groups.clear()
			Events.fire(EventType.ResetEvent.new())
			bullets.emptyWorld(40, 40)
			Vars.headless = false
			local pictures: { [any]: number } = {}
			local latest: { [number]: any } = {}
			local function note()
				for i = 0, #NAMES - 1 do
					local b = at(i)
					local texture
					if b ~= nil and LogicDisplay.instanceOf(b.block) then
						texture = if b.buffer ~= nil then b.buffer:getTexture() else nil
					elseif b ~= nil and CanvasBlock.instanceOf(b.block) then
						texture = b.texture
					end
					if texture ~= nil and latest[i] ~= texture then
						latest[i] = texture
						pictures[texture] = i
					end
				end
			end
			local function nameOf(texture: any): string
				local i = pictures[texture]
				if i == nil then
					return texture.name
				end
				return if latest[i] == texture then `picture {i}` else "former"
			end
			local function region(r: any): any
				return if r == nil then null else { nameOf(r.texture), r.u, r.v, r.u2, r.v2, r.width, r.height }
			end
			local sprite: any, quad: any
			local want: { [string]: any } = {}
			for k, step in steps do
				local did, label = step["do"], `scene {n}, step {k}, {show(step["do"])}`
				local op, i = did[1], did[2]
				list:begin()
				if op == "new" then
					sprite = MapObjectives.TextureMarker.new("white", did[2], did[3], did[4], did[5])
					quad = MapObjectives.QuadMarker.new()
				elseif op == "place" then
					Vars.headless = true
					tileAt(i):setBlock(Vars.content:block(NAMES[i + 1]), Team.sharded, 0)
					Vars.headless = false
					if did[3] then
						at(i):add()
					end
				elseif op == "remove" then
					Vars.headless = true
					tileAt(i):setAir()
					Vars.headless = false
				elseif op == "set" then
					local which = did[3]
					local texture = if which < #NAMES
						then at(which)
						else ({ "wide", "nothing", "asset", lead } :: { any })[which - #NAMES + 1];
					(if i then quad else sprite):setTexture(texture)
				elseif op == "commands" then
					local commands = LongSeq.new()
					for hi, lo in string.gmatch(did[3], "(%x%x%x%x%x%x%x%x)(%x%x%x%x%x%x%x%x)") do
						commands:add(tonumber(hi, 16) :: number, tonumber(lo, 16) :: number)
					end
					at(i):drawLongSeq(commands)
				elseif op == "add" then
					at(i):add()
				elseif op == "pixel" then
					at(i):setPixel(did[3], did[4])
				elseif op == "update" then
					at(i):updateTile()
				end

				local draws: { any } = {}
				if op == "draw" then
					sprite:draw(did[2])
					quad:draw(did[2])
					Draw.reset()
					note()
					-- What a display has left to draw into its buffer is among it.
					for d = 0, list.count - 1 do
						local kind = list:kind(d)
						if kind ~= DrawList.SPRITE and kind ~= DrawList.QUAD then
							continue
						end
						local row: { any } = { nameOf(list:source(d)), list:layer(d) }
						for corner = 0, 3 do
							for _, value in { list:corner(d, corner) } do
								table.insert(row, value)
							end
							table.insert(row, list:mixColor(d))
						end
						table.insert(draws, row)
					end
				end
				list:finish()

				note()
				local corners, builds = {}, {}
				for c = 0, 3 do
					table.insert(corners, quad.vertices[c * 6 + 4])
					table.insert(corners, quad.vertices[c * 6 + 5])
				end
				for b = 0, #NAMES - 1 do
					local build = at(b)
					if build == nil then
						builds[b + 1] = null
					elseif LogicDisplay.instanceOf(build.block) then
						builds[b + 1] =
							{ build.buffer ~= nil, build.commands.size, build.rootDisplay == build } :: { any }
					elseif CanvasBlock.instanceOf(build.block) then
						builds[b + 1] = { build.texture ~= nil, build.invalidated }
					else
						builds[b + 1] = {}
					end
				end
				local function value(marker: any): any
					local v = marker.texture.value
					return if type(v) == "string" then v else null
				end
				local got: { [string]: any } = {
					sprite = region(sprite.fetchedRegion),
					quad = region(quad.fetchedRegion),
					corners = corners,
					values = { value(sprite), value(quad) },
					builds = builds,
				}
				for _, name in { "sprite", "quad", "corners", "values", "builds" } do
					if step[name] ~= nil then
						want[name] = step[name]
					end
					if not same(got[name], want[name]) then
						error(`{label}: {name}: got {show(got[name])}, Java {show(want[name])}`)
					end
				end
				if not same(draws, step.draws) then
					error(`{label}: draws: got {show(draws)}, Java {show(step.draws)}`)
				end
			end
		end
	end),

	["a unit that is told to go somewhere completes the command objective, and a server's always is"] = bullets.headless(
		function()
			bullets.emptyWorld(40, 40)
			local objective = MapObjectives.CommandModeObjective.new()
			local input = { selectedUnits = Seq.new() }
			Vars.control = { input = input }
			for i, case in vectors.commands do
				input.selectedUnits:clear()
				for _, u in case[1] do
					local unit = Vars.content:unit(u[1]):create(Team.sharded)
					if u[2] == 1 then
						unit:setController(AIController.new())
					elseif u[2] == 2 then
						unit:setController(CommandAI.new())
					end
					if u[3] then
						unit:command():commandPosition(Vec2.new(50, 60))
					end
					input.selectedUnits:add(unit)
				end
				Vars.headless = false
				assert.equal(objective:update(), case[2], `case {i}`)
				Vars.headless = true
				assert.equal(objective:update(), case[3], `case {i}, on a server`)
			end
		end
	),
})
