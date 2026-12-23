--!strict
-- Rodustry: original file (GPL-3.0).
-- The objectives' dialog and its canvas against data/upstream/vectors/editor-objectives.json
-- (tools/extract/VectorsEditorObjectives.java): the scene's whole tree and drawing after every step of each case.
local fs = require("@lune/fs")
local assert = require("../../assert")
local dialogs = require("../../editordialogs")
local json = require("../../../tools/json")
local screens = require("../../screens")
local Blocks: any = require("../../../src/core/content/Blocks")
local Class: any = require("../../../src/core/java/Class")
local InputEvent = require("../../../src/core/arc/scene/event/InputEvent")
local Items: any = require("../../../src/core/content/Items")
local JsonIO: any = require("../../../src/core/io/JsonIO")
local MapObjectives: any = require("../../../src/core/game/MapObjectives")
local MapObjectivesCanvas: any = require("../../../src/core/editor/MapObjectivesCanvas")
local MapObjectivesDialog: any = require("../../../src/core/editor/MapObjectivesDialog")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local UnitTypes: any = require("../../../src/core/content/UnitTypes")
local Vars = require("../../../src/core/Vars")

local vectors = dialogs.shared(json.decode(fs.readFile("data/upstream/vectors/editor-objectives.json")))
local tell = dialogs.tell
local EventType = InputEvent.InputEventType
local Connector = MapObjectivesCanvas.Connector

local function where(objectives: any): string
	local s = {}
	for _, o in objectives do
		table.insert(s, `{Class.of(o):getSimpleName()}@{o.editorX},{o.editorY}<`)
		for _, parent in o.parents do
			table.insert(s, `{objectives:indexOf(parent)},`)
		end
		table.insert(s, " ")
	end
	return table.concat(s)
end

local function at(o: any, x: number, y: number): any
	o.editorX, o.editorY = x, y
	return o
end

local function play(name: string, lists: (number) -> any, typed: { string }, mobile: boolean?)
	local dialog: any
	dialogs.acting(vectors, name, typed, function()
		(Vars :: any).mobile = mobile == true
		dialog = MapObjectivesDialog.new()
	end, {
		held = function() end,
		over = function(v)
			screens.pointer(dialogs.nth(Connector, v), EventType.enter)
		end,
		out = function(v)
			screens.pointer(dialogs.nth(Connector, v), EventType.exit)
		end,
		tell = function()
			local objectives = dialog.canvas.objectives
			tell(string.sub(`{JsonIO.write(MapObjectives.new(objectives))} {where(objectives)}`, 1, -2))
		end,
		show = function(v)
			dialog:showObjectives(lists(v), function(out)
				tell(string.sub(`out {where(out)}`, 1, -2))
			end)
		end,
		team = function(v)
			MapObjectivesDialog.showTeamSelect(v > 0, function(team)
				tell(if team == nil then "null" else team:toString())
			end)
		end,
	})
end

local function markers(): { any }
	local made = {}
	for _, type in MapObjectives.allMarkerTypes do
		table.insert(made, type.new())
	end
	return made
end

local TYPED = { "12", "abc", "-3", "0.5", "", "1e2", "300", "7", "-", "b c", ".25" }

return {
	["objectives are laid out, moved, connected and copied as in Java"] = function()
		local O = MapObjectives
		play("canvas", function(n)
			if n == 0 then
				return Seq.new()
			elseif n == 1 then
				local a, b = at(O.ItemObjective.new(Items.lead, 5), 0, 2), at(O.TimerObjective.new("abc", 60), 6, 2)
				local d = at(O.FlagObjective.new(), 0, 5)
				d.parents:add(a)
				return Seq.with(a, b, d)
			elseif n == 2 then
				local a, b = O.ItemObjective.new(Items.lead, 5), O.ResearchObjective.new(nil)
				local d = at(O.BuildCountObjective.new(nil, 2), 4, 4)
				b.parents:add(a)
				d.parents:add(a, b)
				return Seq.with(a, b, d)
			end
			local made = Seq.new()
			for i = 0, n - 1 do
				made:add(O.DestroyUnitsObjective.new(i))
			end
			return made
		end, {
			"",
			"[abc",
			"abc",
			"[{class:Timer,text:abc,duration:90,parents:[],editorPos:196612},{class:Item,item:lead,amount:12,parents:[0],editorPos:655364}]",
			"{class:Flag,flag:abc}",
			"{class:nothing}",
		})
	end,

	["without a mouse, a button puts an objective where Java's does"] = function()
		play("mobile", function()
			return Seq.new()
		end, {}, true)
	end,

	["the fields of every objective and marker are edited as in Java"] = function()
		play("fields", function(n)
			local o = MapObjectives.allObjectiveTypes:get(n % 13).new()
			if n >= 13 then
				o.markers = { markers()[n - 13 + 1] }
			end
			return Seq.with(at(o, 0, 2))
		end, TYPED)
	end,

	["the fields' buttons open and change what Java's do"] = function()
		local O = MapObjectives
		play("buttons", function(n)
			local o: any
			if n == 0 then
				o = O.ResearchObjective.new(Items.lead)
			elseif n == 1 then
				o = O.BuildCountObjective.new(Blocks.router, 3)
			elseif n == 2 then
				local positions = { Point2.new(1, 2), Point2.new(3, 4), Point2.new(-5, 6) }
				o = O.DestroyBlocksObjective.new(Blocks.router, Team.crux, positions)
			elseif n == 3 then
				o = O.UnitCountObjective.new(UnitTypes.dagger, 3)
			elseif n == 4 then
				o = O.CoreItemObjective.new(Items.lead, 3)
			else
				o = O.FlagObjective.new()
			end
			if n == 5 then
				o.flagsAdded = { "a", "b", "c" }
			elseif n == 6 then
				o.markers = markers()
			elseif n == 7 then
				o.markers = { O.TextMarker.new("abc", 80, 160) }
			end
			return Seq.with(at(o, 0, 2))
		end, TYPED)
	end,

	["what's chosen from closes with nothing chosen as Java's does"] = function()
		local O = MapObjectives
		play("select", function(n)
			local o: any = if n == 1
				then O.DestroyBlocksObjective.new(Blocks.router, Team.crux, { Point2.new(1, 2) })
				else O.FlagObjective.new()
			if n == 2 then
				o.markers = { O.TextMarker.new("abc", 80, 160) }
			elseif n == 3 then
				local quad = O.QuadMarker.new()
				for i = 0, 23 do
					if i % 6 ~= 2 and i % 6 ~= 5 then
						quad.vertices[i + 1] = i * 1.5 + 1
					end
				end
				o.markers = { quad }
			end
			return Seq.with(at(o, 0, 2))
		end, TYPED)
	end,

	["lists are moved, shortened and written in, and what a map lacks is there, as in Java"] = function()
		local O = MapObjectives
		play("lists", function(n)
			if n == 1 then
				return Seq.with(at(O.FlagObjective.new(), -999, 2), at(O.TimerObjective.new("abc", 60), 9, 5))
			elseif n == 2 then
				return Seq.with(at(O.TimerObjective.new("abc", 60), 9, 5), at(O.FlagObjective.new(), 0, -999))
			elseif n == 3 then
				local research, count = O.ResearchObjective.new(), O.BuildCountObjective.new(nil, 2)
				research.content, count.block = nil, nil
				return Seq.with(at(research, 0, 2), at(count, 0, 5))
			end
			local o = O.FlagObjective.new()
			if n == 0 then
				o.flagsAdded = { "a", "b", "c", "x" }
			else
				o.markers = {}
				for i = 1, 4 do
					o.markers[i] = O.PointMarker.new(i, 0)
				end
			end
			return Seq.with(at(o, 4, 3))
		end, TYPED)
	end,

	["each field is annotated as in Java"] = function()
		local seen = 0
		for _, types in { MapObjectives.allObjectiveTypes, MapObjectives.allMarkerTypes } do
			for _, type in types do
				local class = Class.ofModule(type)
				local fields = {}
				for _, meta in JsonIO.json:getFields(class):values() do
					local of = { meta.field.name }
					for _, anno in MapObjectivesDialog.getAnnotations(meta.field) do
						table.insert(of, anno)
						if anno == "Alignment" then
							table.insert(of, `true {MapObjectivesDialog.isVertical(meta.field)}`)
						end
					end
					table.insert(fields, table.concat(of, " "))
				end
				local name = class:getSimpleName()
				assert.equal(table.concat(fields, ", "), table.concat(vectors.annotations[name], ", "), name)
				seen += 1
			end
		end
		assert.equal(seen, 21)
	end,
}
