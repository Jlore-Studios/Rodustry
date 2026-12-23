--!strict
-- Rodustry: original file (GPL-3.0).
-- The objectives' dialog and its canvas against data/upstream/vectors/editor-objectives.json
-- (tools/extract/VectorsEditorObjectives.java): the scene's whole tree and drawing after every step of each case.
local fs = require("@lune/fs")
local assert = require("../../assert")
local dialogs = require("../../editordialogs")
local json = require("../../../tools/json")
local scenes = require("../../scenes")
local screens = require("../../screens")
local BlockIndexer: any = require("../../../src/core/ai/BlockIndexer")
local Blocks: any = require("../../../src/core/content/Blocks")
local Button = require("../../../src/core/arc/scene/ui/Button")
local CheckBox = require("../../../src/core/arc/scene/ui/CheckBox")
local ClickListener = require("../../../src/core/arc/scene/event/ClickListener")
local Class: any = require("../../../src/core/java/Class")
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core")
local Image = require("../../../src/core/arc/scene/ui/Image")
local ImageButton = require("../../../src/core/arc/scene/ui/ImageButton")
local InputEvent = require("../../../src/core/arc/scene/event/InputEvent")
local Items: any = require("../../../src/core/content/Items")
local JsonIO: any = require("../../../src/core/io/JsonIO")
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local MapObjectives: any = require("../../../src/core/game/MapObjectives")
local MapObjectivesCanvas: any = require("../../../src/core/editor/MapObjectivesCanvas")
local MapObjectivesDialog: any = require("../../../src/core/editor/MapObjectivesDialog")
local Obj = require("../../../src/core/java/Obj")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local TextButton = require("../../../src/core/arc/scene/ui/TextButton")
local TextField = require("../../../src/core/arc/scene/ui/TextField")
local Time = require("../../../src/core/arc/util/Time")
local UnitTypes: any = require("../../../src/core/content/UnitTypes")
local UnlockableContent: any = require("../../../src/core/ctype/UnlockableContent")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/editor-objectives.json"))
local tell = dialogs.tell
local EventType = InputEvent.InputEventType
local Connector = MapObjectivesCanvas.Connector

-- Puts each element where its number is. One comes after those that it has.
for _, element in vectors.elements do
	if element.children ~= nil then
		for i, child in element.children do
			element.children[i] = vectors.elements[child + 1]
		end
	end
	if element.tooltip ~= nil then
		element.tooltip = vectors.elements[element.tooltip + 1]
	end
end
for _, case in vectors.cases do
	for _, step in case do
		if type(step) == "table" and type(step[3]) == "number" then
			step[3] = vectors.elements[step[3] + 1]
		end
	end
end

local function clicks(e: any): boolean
	for _, l in e:getListeners() do
		if Obj.instanceOf(l, ClickListener) then
			return true
		end
	end
	return false
end

-- The elements of a class in the dialog on top.
local function all(class: any, filter: ((any) -> boolean)?): { any }
	local found = {}
	Core.scene:getDialog():forEach(function(e)
		if Obj.instanceOf(e, class) and (filter == nil or filter(e)) then
			table.insert(found, e)
		end
	end)
	return found
end

local function click(class: any, n: number, filter: ((any) -> boolean)?)
	local found = all(class, filter)
	if #found == 0 then
		tell("none")
	else
		found[n % #found + 1]:fireClick()
	end
end

local function other(e: any): boolean
	return not (Obj.instanceOf(e, ImageButton) or Obj.instanceOf(e, TextButton) or Obj.instanceOf(e, Connector))
end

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
	dialogs.hosted(vectors, function()
		local vars = Vars :: any
		local time, mobileBefore, indexer = Time.time, vars.mobile, vars.indexer
		vars.indexer = BlockIndexer.new()
		local had: { [any]: any } = {}
		for _, content in Vars.content:getContentMap() do
			for _, u in content do
				if Obj.instanceOf(u, UnlockableContent) then
					had[u] = { u.uiIcon, u.localizedName }
					u.uiIcon = (Core.atlas :: any):find(u.name)
					u.localizedName = u.name
				end
			end
		end
		local dialog: any
		local clipboard: string?
		local tapped: any
		local app, input = scenes.app, scenes.pointer
		function app.getClipboardText(): string?
			return clipboard
		end
		function app.setClipboardText(_self: any, text: string)
			clipboard = text
			tell("clipboard", text)
		end
		input.mouseReturn = Vec2.new()
		function input.ctrl(): boolean
			return tapped ~= nil
		end
		function input.keyTap(_self: any, key: any): boolean
			return key == tapped
		end
		local ui = vars.ui
		function ui.showInfoFade(_self: any, info: string)
			tell("info", info)
		end
		function ui.showErrorMessage(_self: any, text: string)
			tell("error", text)
		end
		function ui.showConfirm(_self: any, title: string, text: string, confirmed: () -> ())
			tell("confirm", title, text)
			confirmed()
		end
		ui.picker = {
			show = function(_self: any, color: any, consumer: (any) -> ())
				tell("picker", color:toString())
				consumer(Color.new(0.25, 0.5, 0.75, 1))
			end,
		}
		ui.logic = {
			show = function(_self: any, code: string?, executor: any, privileged: boolean, modified: (string) -> ())
				tell("logic", code or "null", executor or "null", privileged)
				modified("end")
			end,
		}
		local millis, duration = Time.millis(), ClickListener.visualPressedDuration
		ClickListener.visualPressedDuration = 0
		local ok, e = pcall(dialogs.play, vectors.cases[name], typed, function()
			vars.mobile = mobile == true
			dialog = MapObjectivesDialog.new()
		end, {
			x = function(v)
				input.x = v
			end,
			y = function(v)
				input.y = v
			end,
			down = function(v)
				tell(Core.scene:touchDown(input.x, input.y, v, KeyCode.mouseLeft))
			end,
			right = function(v)
				tell(Core.scene:touchDown(input.x, input.y, v, KeyCode.mouseRight))
			end,
			drag = function(v)
				Core.scene:touchDragged(input.x, input.y, v)
			end,
			up = function(v)
				Core.scene:touchUp(input.x, input.y, v, KeyCode.mouseLeft)
			end,
			held = function() end,
			wait = function()
				Time.setMillis(Time.millis() + 120)
			end,
			time = function(v)
				Time.time = v
			end,
			key = function(v)
				tapped = if v == 0 then nil elseif v == 1 then KeyCode.c else KeyCode.v
			end,
			clip = function(v)
				clipboard = if v < 0 then nil else typed[v + 1]
			end,
			over = function(v)
				screens.pointer(dialogs.nth(Connector, v), EventType.enter)
			end,
			out = function(v)
				screens.pointer(dialogs.nth(Connector, v), EventType.exit)
			end,
			icon = function(v)
				click(ImageButton, v)
			end,
			choice = function(v)
				click(TextButton, v)
			end,
			pick = function(v)
				click(TextButton, v, function(b)
					return string.find(b:getText(), "back", 1, true) == nil
				end)
			end,
			image = function(v)
				click(Image, v, clicks)
			end,
			other = function(v)
				click(Button, v, other)
			end,
			checks = function()
				for _, box in all(CheckBox) do
					box:fireClick()
				end
			end,
			fill = function(v)
				for i, field in all(TextField) do
					field:setProgrammaticChangeEvents(true)
					field:setText(typed[(v + i - 1) % #typed + 1])
					tell(field:isValid())
				end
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
			mobile = function(v)
				vars.mobile = v > 0
			end,
			team = function(v)
				MapObjectivesDialog.showTeamSelect(v > 0, function(team)
					tell(if team == nil then "null" else team:toString())
				end)
			end,
		})
		for u, was in had do
			u.uiIcon, u.localizedName = was[1], was[2]
		end
		Time.setMillis(millis)
		ClickListener.visualPressedDuration = duration
		Time.time, vars.mobile, vars.indexer = time, mobileBefore, indexer
		if not ok then
			error(e, 0)
		end
	end)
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
				return Seq.with(at(O.ResearchObjective.new(nil), 0, 2), at(O.BuildCountObjective.new(nil, 2), 0, 5))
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
