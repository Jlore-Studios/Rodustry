--!strict
-- Rodustry: original file (GPL-3.0).
-- MapObjectives' markers and MapMarkers (src/core/game/) against Java (data/upstream/vectors/game-markers.json, by
-- tools/extract/VectorsGame.java): every constructor, what each world processor control does to each marker, their
-- JSON, what they draw, and the lists of the markers shown.
local assert = require("../../assert")
local calls = require("../../calls")
local drawn = require("../../drawn")
local gameobjects = require("../../gameobjects")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw") :: any
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local Class = require("../../../src/core/java/Class")
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local JavaEnum = require("../../../src/core/java/JavaEnum")
local Json = require("../../../src/core/arc/util/serialization/Json")
local MapMarkers = require("../../../src/core/game/MapMarkers")
local MapObjectives = require("../../../src/core/game/MapObjectives") :: any
local Texture = require("../../../src/core/arc/graphics/Texture")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars") :: any

local vectors = gameobjects.load("markers")
local null = gameobjects.null

-- The control's constant, as LMarkerControl has it: a marker reads its name.
local controls: { [string]: JavaEnum.Value } = {}
local function control(name: string): JavaEnum.Value
	local value = controls[name] or JavaEnum.value(name, 0)
	controls[name] = value
	return value
end

-- Runs fn as VectorsGame ran: a client with an atlas, whose draw list and recorded lights it gets.
local function withClient(fn: (list: any, lights: { any }) -> ())
	local state, content, headless, renderer = Vars.state, Vars.content, Vars.headless, Vars.renderer
	local batch, camera, atlas, bundle, globalTime = Core.batch, Core.camera, Core.atlas, Core.bundle, Time.globalTime
	Vars.init()
	Vars.content:createBaseContent()
	Vars.headless = false
	local list = drawn.setup()
	Core.bundle = gameobjects.bundle()
	local wide = Core.atlas:find("wide").texture
	wide:setWrap(Texture.TextureWrap["repeat"], Texture.TextureWrap.mirroredRepeat)
	local lights: { any } = {}
	Vars.renderer = {
		lights = {
			add = function(_self: any, x: number, y: number, radius: number, color: any, opacity: number)
				table.insert(lights, { "add", x, y, radius, color:cpy(), opacity } :: { any })
			end,
			line = function(_self: any, x: number, y: number, x2: number, y2: number, s: number, c: any, alpha: number)
				table.insert(lights, { "line", x, y, x2, y2, s, c:cpy(), alpha } :: { any })
			end,
		},
	}
	-- A map with no locales of its own.
	Vars.state.mapLocales = {
		containsProperty = function(): boolean
			return false
		end,
	}
	local ok, err = pcall(fn, list, lights)
	Vars.state, Vars.content, Vars.headless, Vars.renderer = state, content, headless, renderer
	Core.batch, Core.camera, Core.atlas, Core.bundle, Time.globalTime = batch, camera, atlas, bundle, globalTime
	if not ok then
		error(err, 0)
	end
end

local function sameState(wrong: { string }, at: string, state: any, marker: any)
	for _, difference in gameobjects.differences(state, marker) do
		table.insert(wrong, `{at}: {difference}`)
	end
end

local JSON_CLASS: { [any]: any } = {}
local function classOf(class: any): any
	JSON_CLASS[class] = JSON_CLASS[class] or Class.forName(`mindustry.game.MapObjectives${class.simpleName}`)
	return JSON_CLASS[class]
end

return {
	["the marker types and their names are Java's, in its order"] = function()
		local types = {}
		for _, class in MapObjectives.allMarkerTypes do
			table.insert(types, class.simpleName)
		end
		assert.equal(types, vectors.types)
		assert.equal(MapObjectives.allMarkerTypeNames:toArray(), vectors.names)
		local known = {}
		for _, entry in MapObjectives.markerNameToType:entries() do
			table.insert(known, { entry.key, entry.value.simpleName })
		end
		assert.equal(known, vectors.nameToType)
	end,

	["every marker is made as Java's is"] = function()
		withClient(function()
			local wrong = {}
			for i, case in vectors.made do
				local marker = gameobjects.make(MapObjectives[case.type], case.args)
				sameState(wrong, `{i}, {case.type}`, case.state, marker)
				assert.equal(gameobjects.extra(case.state, marker), {}, case.type)
				assert.equal(marker:typeName(), case.typeName)
			end
			assert.none(wrong, "markers")
		end)
	end,

	["a marker's places are floats, as Java's parameters are"] = function()
		local third = 1 / 3
		local rounded = calls.float(1051372203)
		local LineMarker, TextMarker = MapObjectives.LineMarker, MapObjectives.TextMarker
		local line = LineMarker.new(third, third, third, third, third)
		for _, value in { line.pos.x, line.pos.y, line.endPos.x, line.endPos.y, line.stroke } do
			assert.equal(value, rounded)
		end
		assert.equal(TextMarker.new("", 0, 0, third).fontSize, rounded)
		local shape = MapObjectives.ShapeMarker.new(0, 0, third, third)
		assert.equal({ shape.radius, shape.rotation }, { rounded, rounded })
		local shapeText = MapObjectives.ShapeTextMarker.new("", 0, 0, third, third, third)
		assert.equal({ shapeText.radius, shapeText.rotation, shapeText.textHeight }, { rounded, rounded, rounded })
		local point = MapObjectives.PointMarker.new(0, 0, third, third, Color.white)
		assert.equal({ point.radius, point.stroke }, { rounded, rounded })
		assert.equal(MapObjectives.LightMarker.new(0, 0, third, Color.white).radius, rounded)
		local texture = MapObjectives.TextureMarker.new("white", 0, 0, third, third)
		assert.equal({ texture.width, texture.height }, { rounded, rounded })
	end,

	["every control does to every marker what Java's does, and its JSON is Java's"] = function()
		withClient(function()
			local wrong = {}
			for index, run in vectors.controlled do
				local class = MapObjectives[run.type]
				local marker = class.new()
				Vars.state.markers:add(index - 1, marker)
				-- Every field as it should be, so one that changes when Java's doesn't is seen.
				local state: { [string]: any } = table.clone(run.start)
				for number, step in run.steps do
					local at = `{run.type}, step {number}`
					if step.control then
						at ..= ` ({step.control})`
						marker:control(
							control(step.control),
							calls.double(step.p[1]),
							calls.double(step.p[2]),
							calls.double(step.p[3])
						)
					elseif step.texture then
						marker:setTexture(step.texture)
					elseif step.text then
						marker:setText(step.text, step.fetch)
					else
						local text = Json.new():toJson(marker, classOf(class))
						if text ~= step.json then
							table.insert(wrong, `{at}: JSON: got {text}, Java {step.json}`)
						end
						sameState(wrong, `{at}, read back`, step.back, Json.new():fromJson(classOf(class), step.json))
						continue
					end
					for name, value in step.changed do
						state[name] = value
					end
					sameState(wrong, at, state, marker)
					if #wrong > 20 then
						break
					end
				end
			end
			assert.none(wrong, "controls")
		end)
	end,

	["markers draw what Java's do, and light what Java's do"] = function()
		withClient(function(list, lights)
			local wrong = {}
			for i, case in vectors.drawn do
				local at = `{i}, {case.type}`
				local marker = MapObjectives[case.type].new()
				for _, step in case.controls do
					marker:control(
						control(step[1]),
						calls.double(step[2]),
						calls.double(step[3]),
						calls.double(step[4])
					)
				end
				marker:control(control("fontSize"), 0, 0, 0)
				if case.texture ~= null then
					marker:setTexture(case.texture)
				end
				if case.scaled then
					Draw.xscl, Draw.yscl = 1.5, -2
				end
				Time.globalTime = calls.float(case.time)
				local scale = calls.float(case.scale)
				list:begin()
				marker:draw(scale)
				local difference = drawn.difference(list, case.drawn)
				if difference ~= nil then
					table.insert(wrong, `{at}: {difference}`)
				end
				list:begin()
				table.clear(lights)
				marker:drawLight(scale)
				difference = drawn.difference(list, if case.lit == null then case.drawn else case.lit)
				if difference ~= nil then
					table.insert(wrong, `{at}, its light: {difference}`)
				end
				assert.equal(#lights, #case.lights, `{at}: lights`)
				for k, light in case.lights do
					for n, value in light do
						local got = lights[k][n]
						local same = if type(value) == "string"
							then got == value
							else gameobjects.matches(
								if type(value) == "table" then "Color" else "float",
								got,
								value
							)
						if not same then
							table.insert(wrong, `{at}, light {k}: entry {n}: got {calls.show(got)}`)
						end
					end
				end
				Draw.xscl, Draw.yscl = 1, 1
				Draw.reset()
			end
			assert.none(wrong, "drawings")
		end)
	end,

	["a quad's coordinates stay inside a texture that doesn't repeat"] = function()
		withClient(function()
			local wrong, quad, last = {}, nil :: any, nil :: any
			for i, case in vectors.uv do
				if case[1] ~= last then
					last = case[1]
					quad = MapObjectives.QuadMarker.new()
					quad:setTexture(last)
				end
				quad:control(control("uvi"), case[2], calls.double(case[3]), calls.double(case[4]))
				if not gameobjects.matches("float[]", quad.vertices, case[5]) then
					table.insert(wrong, `{i}, {last}, corner {case[2]}`)
				end
			end
			assert.none(wrong, "coordinates")
		end)
	end,

	["JSON from before reads as Java's does"] = function()
		withClient(function()
			local wrong = {}
			for i, case in vectors.old do
				local json = Json.new()
				json:setIgnoreUnknownFields(true)
				local marker = json:fromJson(classOf(MapObjectives[case.type]), case.json)
				sameState(wrong, `{i}, {case.type}, {case.json}`, case.state, marker)
				for _, texture in { "wide", "half" } do
					marker:setTexture(texture)
					sameState(wrong, `{i}, {case.type}, {case.json}, then {texture}`, case[texture], marker)
				end
			end
			assert.none(wrong, "old JSON")
		end)
	end,

	["the lists of markers follow every add, removal and control"] = function()
		withClient(function()
			local all = MapMarkers.new()
			Vars.state.markers = all
			local made: { any } = {}
			for i, step in vectors.lists do
				local op, id = step.op[1], step.op[2]
				if op == "clear" then
					all:clear()
				elseif op == "nothing" then
					all:add(id, nil)
				elseif op == "add" then
					local marker = MapObjectives.PointMarker.new()
					marker.world, marker.minimap, marker.light = step.op[3], step.op[4], step.op[5]
					table.insert(made, marker)
					all:add(id, marker)
				elseif op == "remove" then
					all:remove(id)
				elseif all:has(id) then
					all:get(id):control(control(step.op[3]), calls.double(step.op[4]), 0, 0)
				end
				local at = `step {i} ({op})`
				for n, list in { all.worldMarkers, all.mapMarkers, all.lightMarkers } do
					local row = {}
					for _, marker in list do
						table.insert(row, (table.find(made, marker) :: number) - 1)
					end
					assert.equal(row, step.lists[n], `{at}: list {n}`)
				end
				for k = -2, 9 do
					local marker, want = all:get(k), step.places[k + 3]
					assert.equal(all:has(k), want ~= null, `{at}: marker {k}`)
					if marker ~= nil then
						assert.equal({ marker.world, marker.minimap, marker.light }, want, `{at}: marker {k}`)
					end
				end
				assert.equal(all:size(), step.size, at)
			end
			local shown = 0
			for _, marker in all do
				assert.truthy(marker.world ~= -1)
				shown += 1
			end
			assert.equal(shown, all.worldMarkers.size)
		end)
	end,

	["a texture is a region's name, content or a building"] = function()
		withClient(function()
			local world = Vars.world
			local lead = Vars.content:item("lead")
			local marker = MapObjectives.TextureMarker.new(lead, 1, 2)
			local TextureMarker = classOf(MapObjectives.TextureMarker)
			local text = Json.new():toJson(marker, TextureMarker)
			assert.truthy(string.find(text, "texture:{content:lead}", 1, true), text)
			local region = Core.atlas:find("plain")
			lead.fullIcon = region
			marker:setTexture(lead)
			assert.truthy(marker.fetchedRegion.texture == region.texture)
			lead.fullIcon = nil

			local built = {}
			Vars.world = {
				build = function(_self: any, position: number): any
					return if position == 65538 then built else nil
				end,
			}
			local ok, back = pcall(function(): any
				return Json.new():fromJson(TextureMarker, "{texture:{building:65538}}")
			end)
			Vars.world = world
			assert.truthy(ok, tostring(back))
			assert.truthy(back.texture.value == built)
			-- Nothing a marker can show: the error region.
			back:setTexture(built)
			assert.truthy(back.fetchedRegion.texture == Core.atlas:find("error").texture)
		end)
	end,

	["text is the map's, the bundle's or its own"] = function()
		withClient(function()
			local fetchText = MapObjectives.ObjectiveMarker.fetchText
			assert.equal(fetchText(nil), "")
			assert.equal(fetchText("words"), "words")
			assert.equal(fetchText("@key"), "???key???")
			Vars.state.mapLocales = {
				containsProperty = function(_self: any, key: string): boolean
					return key == "key"
				end,
				getProperty = function(_self: any, key: string): string
					return "map's " .. key
				end,
			}
			assert.equal(fetchText("@key"), "map's key")
		end)
	end,

	["what isn't ported errors by name"] = function()
		withClient(function()
			assert.errors(function()
				MapObjectives.TextMarker.new("words", 0, 0):draw(1)
			end, "not yet ported (WorldLabel)")
			assert.errors(function()
				MapObjectives.ShapeTextMarker.new("words", 0, 0):draw(1)
			end, "not yet ported (WorldLabel)")
			assert.errors(function()
				MapObjectives.ObjectiveMarker.fetchText("an icon, :lead:")
			end, "not yet ported (UI.formatIcons)")
			assert.errors(function()
				MapObjectives.TextureMarker.new(Vars.content:item("lead"), 0, 0):draw(1)
			end, "not yet ported (UnlockableContent.fullIcon)")
			Vars.renderer = nil
			assert.errors(function()
				MapObjectives.LightMarker.new(0, 0, Color.white):drawLight(1)
			end, "not yet ported (renderer.lights)")
		end)
	end,

	["markers read back into the lists they were in"] = function()
		-- JsonIO.spec holds the bytes to Java's.
		withClient(function()
			local markers = MapMarkers.new()
			for id = 1, 3 do
				local class = if id == 2 then MapObjectives.LightMarker else MapObjectives.PointMarker
				markers:add(id, class.new(id * 8, id * 16, Color.white))
			end
			local out = ByteArrayOutputStream.new()
			markers:write(DataOutputStream.new(out))
			local before = {}
			for id = 1, 3 do
				local m = markers:get(id)
				before[id] = { m.world >= 0, m.minimap >= 0, m.light >= 0 }
			end

			local other = MapMarkers.new()
			other:add(9, MapObjectives.PointMarker.new(1, 1))
			other:read(DataInputStream.new(ByteArrayInputStream.new(out:toByteArray())))
			assert.equal(other:size(), 3, "what it held is gone")
			for id = 1, 3 do
				local m = other:get(id)
				assert.equal({ m.pos.x, m.pos.y }, { id * 8, id * 16 }, `marker {id}`)
				assert.equal({ m.world >= 0, m.minimap >= 0, m.light >= 0 }, before[id], `marker {id}'s lists`)
				for field, list in
					{ world = other.worldMarkers, minimap = other.mapMarkers, light = other.lightMarkers }
				do
					if m[field] >= 0 then
						assert.truthy(rawequal(list:get(m[field]), m), `marker {id}'s place in {field}`)
					end
				end
			end
			for field, list in { world = other.worldMarkers, minimap = other.mapMarkers, light = other.lightMarkers } do
				local n = 0
				for id = 1, 3 do
					n += if other:get(id)[field] >= 0 then 1 else 0
				end
				assert.equal(list.size, n, field)
			end
		end)
	end,

	["a text is looked up at its first drawing, unless it was set"] = function()
		withClient(function()
			for _, name in { "TextMarker", "ShapeTextMarker" } do
				local marker = MapObjectives[name].new("@key", 0, 0)
				pcall(marker.draw, marker, 1)
				assert.equal(marker.fetchedText, "???key???", name)
				marker:setText("@other", false)
				pcall(marker.draw, marker, 1)
				assert.equal(marker.fetchedText, "@other", name)
				marker:setText("@other", true)
				assert.equal(marker.fetchedText, "???other???", name)
			end
		end)
	end,

	["on a server a texture is kept but not looked up"] = function()
		withClient(function()
			Vars.headless = true
			for _, name in { "TextureMarker", "QuadMarker" } do
				local marker = MapObjectives[name].new()
				marker:setTexture("plain")
				assert.equal(marker.texture.value, "plain")
				assert.equal(marker.fetchedRegion, nil)
			end
			local quad = MapObjectives.QuadMarker.new()
			quad:control(control("uvi"), 0, 0.5, 0.5)
			assert.equal(quad.vertices[4], 0)
		end)
	end,
}
