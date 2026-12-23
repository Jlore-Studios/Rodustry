--!strict
-- Rodustry: original file (GPL-3.0).
-- SchematicsDialog, with its SchematicImage and its SchematicInfoDialog, against upstream's:
-- tools/extract/VectorsArcSchematicsDialog.java, which says what the steps are.
local dialogs = require("../../../dialogs")
local keep = require("../../../keep")
local savedialogs = require("../../../savedialogs")
local scenes = require("../../../scenes")
local screens = require("../../../screens")
local Binding = require("../../../../src/core/input/Binding") :: any
local Blocks = require("../../../../src/core/content/Blocks") :: any
local Button = require("../../../../src/core/arc/scene/ui/Button")
local ClickListener = require("../../../../src/core/arc/scene/event/ClickListener")
local ContentType = require("../../../../src/core/ctype/ContentType")
local Core = require("../../../../src/core/arc/Core") :: any
local Dialog = require("../../../../src/core/arc/scene/ui/Dialog")
local Fi = require("../../../../src/core/arc/files/Fi")
local FileSystem = require("../../../../src/core/java/FileSystem")
local Fonts = require("../../../../src/core/ui/Fonts")
local Icon = require("../../../../src/core/gen/Icon") :: any
local ImageButton = require("../../../../src/core/arc/scene/ui/ImageButton")
local InputEvent = require("../../../../src/core/arc/scene/event/InputEvent")
local ItemModule = require("../../../../src/core/world/modules/ItemModule") :: any
local Items = require("../../../../src/core/content/Items") :: any
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local Label = require("../../../../src/core/arc/scene/ui/Label")
local Obj = require("../../../../src/core/java/Obj")
local Schematic = require("../../../../src/core/game/Schematic") :: any
local Schematics = require("../../../../src/core/game/Schematics") :: any
local SchematicsDialog = require("../../../../src/core/ui/dialogs/SchematicsDialog")
local ScrollPane = require("../../../../src/core/arc/scene/ui/ScrollPane")
local Seq = require("../../../../src/core/arc/struct/Seq")
local StringMap = require("../../../../src/core/arc/struct/StringMap")
local TextField = require("../../../../src/core/arc/scene/ui/TextField")
local Texture = require("../../../../src/core/arc/graphics/Texture") :: any
local UI = require("../../../../src/core/core/UI") :: any
local Vars = require("../../../../src/core/Vars") :: any
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

local case = savedialogs.case
local tell = dialogs.tell

local function schematic(name: string, width: number, height: number, labels: { string }, blocks: { any }): any
	local tiles = Seq.new()
	for i, block in blocks do
		tiles:add(Schematic.Stile.new(block, i - 1, (i - 1) // 2, nil, (i - 1) % 4))
	end
	local s = Schematic.new(tiles, StringMap.of("name", name), width, height)
	for _, label in labels do
		s.labels:add(label)
	end
	return s
end

local function tagged(s: any, tag: string, value: string): any
	s.tags:put(tag, value)
	return s
end

-- Which of the like a step means: from 0, or below it from the last.
local at = 0

local function chosen(of: { any }): any
	return of[(if at < 0 then #of + at else at) + 1]
end

local function like(is: (any) -> boolean): any
	local all = {}
	for i = 0, screens.count() - 1 do
		local e = screens.element(i)
		if is(e) then
			table.insert(all, e)
		end
	end
	return chosen(all)
end

local function icon(name: string): any
	local image = Icon.icons:get(name)
	return like(function(e: any): boolean
		return Obj.instanceOf(e, ImageButton) and e:getStyle().imageUp == image
	end)
end

local function picture(): any
	return like(function(e: any): boolean
		return getmetatable(e) == Button
	end)
end

local function label(text: string): any
	for i = screens.count() - 1, 0, -1 do
		local e = screens.element(i)
		if Obj.instanceOf(e, Label) and tostring(e:getText()) == text then
			return e
		end
	end
	error("no label " .. text, 2)
end

local function point(e: any)
	local v = e:localToStageCoordinates(Vec2.new(e:getWidth() / 2, e:getHeight() / 2))
	scenes.pointer.x, scenes.pointer.y = v.x // 1, v.y // 1
end

local function tellSchematic(s: any)
	local keys = s.tags:keys():toSeq()
	keys:sort()
	local tags = {}
	for _, key in keys do
		if key ~= "contentMap" then
			table.insert(tags, `{key}={s.tags:get(key)}`)
		end
	end
	tell(
		`{s:name()} {s.labels:toString()} {table.concat(tags, ",")} {s.tiles.size} {if s.file == nil
			then "-"
			else s.file:name()}`
	)
end

-- Schematics whose pictures are no more than a size.
local function newSchematics(pictures: { [any]: any }): any
	local made = Schematics.new()
	function made.hasPreview(_: any, s: any): boolean
		return pictures[s] ~= nil
	end
	function made.getPreview(_: any, s: any): any
		tell("previews " .. s:name())
		if pictures[s] == nil then
			local texture = Texture.new("preview", s.width * 10, s.height * 10)
			function texture.isDisposed(p: any): boolean
				return p.gone == true
			end
			pictures[s] = texture
		end
		return pictures[s]
	end
	return made
end

return keep({}, {
	["the schematics: found, placed, read, written, named and tagged"] = function()
		savedialogs.content()
		local system = FileSystem.current
		FileSystem.current = FileSystem.memory()
		local root = Fi.new("/tmp/abcSchematics/schematics")
		local from = root:parent():child("from")
		Schematics.write(schematic("cab bca", 2, 2, { "Abc", "bca" }, { Blocks.conveyor }), from:child("a.msch"))
		Schematics.write(schematic("aaa", 1, 1, {}, { Blocks.router }), from:child("b.msch"))
		Schematics.write(
			tagged(schematic("ccc", 1, 1, { "aaa" }, { Blocks.router }), "steamid", "7"),
			from:child("c.msch")
		)
		from:child("d.msch"):writeString("abc")
		local files = {
			{ from:child("a.msch") },
			{ from:child("b.msch"), from:child("d.msch"), from:child("c.msch") },
			{ from:child("d.msch") },
			{ root:parent():child("out.msch") },
		}
		local cores = { { items = ItemModule.new() }, { items = ItemModule.new() } }
		cores[1].items:set(Items.copper, 30)
		for _, item in Vars.content:items() do
			cores[2].items:set(item, 4000)
		end
		local core: any, chat = nil, false
		local pictures: { [any]: any } = {}
		at = 0

		local texts = dialogs.vectors("schematicsdialog").texts
		local function text(v: number): string
			return texts[v + 1]
		end

		local had = { Vars.schematics, Vars.defaultContentIcons, Vars.schematicDirectory }
		local names = {}
		local ok, thrown = pcall(savedialogs.play, "schematics", function()
			-- a field keeps only what its font has
			local def = Fonts.def:getData()
			for _, ch in { string.byte("ABC-[", 1, -1) } do
				def:setGlyph(ch, def:getGlyph(string.byte("b")))
			end
			local page = Core.atlas:find("a").texture
			Core.assets = {
				setLoader = function() end,
				get = function(_: any, name: string, type_: any): any
					assert(type_ == Texture, "its class")
					tell(`gets {name} Texture`)
					return page
				end,
			}
			function scenes.pointer.keyTap(_: any, bind: any): boolean
				return chat and bind == Binding.chat
			end
			local ui = Vars.ui
			local asks = ui.showConfirm
			-- without a title it's the interface's own
			function ui.showConfirm(self: any, ...: any)
				return (if select("#", ...) == 3 then asks else UI.showConfirm)(self, ...)
			end
			Vars.player = setmetatable({
				core = function(): any
					return core
				end,
			}, { __index = Vars.player })
			Vars.control.input = {
				useSchematic = function(_: any, s: any, checkHidden: boolean?)
					tell(`uses {s:name()} {checkHidden ~= false}`)
				end,
			}
			Vars.schematicDirectory = root
			local platform = Vars.platform
			function platform.publish(_: any, s: any)
				tell("publishes " .. s:name())
			end
			function platform.viewListing(_: any, s: any)
				tell("views " .. s:name())
			end
			function platform.openWorkshop()
				tell("workshop")
			end
			local none = ContentType.error
			Vars.defaultContentIcons = { ContentType.liquid, ContentType.status, none, none, none }
			for _, liquid in Vars.content:liquids() do
				names[liquid] = liquid.localizedName
				liquid.localizedName = liquid.name
			end
			local schematics = newSchematics(pictures)
			Vars.schematics = schematics
			local a = schematic(
				"abc",
				3,
				2,
				{ "cab", "bca" },
				{ Blocks.conveyor, Blocks.conveyor, Blocks.mechanicalDrill }
			)
			local b = tagged(
				schematic(
					"Cab-Bca (abc cab bca abc cab)",
					2,
					5,
					{ "cab" },
					{ Blocks.combustionGenerator, Blocks.siliconSmelter, Blocks.laserDrill, Blocks.kiln }
				),
				"description",
				"abc cab bca abc cab bca abc cab bca abc cab"
			)
			local d = tagged(schematic("aab", 6, 6, { "aaa", "cab" }, { Blocks.steamGenerator }), "steamid", "7")
			local e = tagged(schematic("bca", 1, 1, {}, { Blocks.laserDrill }), "description", "[red]ab")
			schematics:add(a)
			schematics:add(b)
			schematics:all():add(d)
			schematics:all():add(e)
			schematics:all():sort()
			e.mod = { meta = { name = "b", displayName = "A Cc" } }
			Core.settings:putJson(
				"schematic-tags",
				"java.lang.String",
				Seq.with("abc", "cab", "abc cab bca abc cab", "c")
			)
			dialogs.all = { SchematicsDialog.new() }
		end, {
			choose = function(v: number)
				savedialogs.trying(function()
					case.asked:handleChooseResult(files[v + 1])
				end)
			end,
			import = function(v: number)
				dialogs.all[1]:importAndShow(files[v + 1][1])
			end,
			info = function(v: number)
				dialogs.all[1]:showInfo(Vars.schematics:all():get(v))
			end,
			written = function(v: number)
				tellSchematic(Schematics.read(files[v + 1][1]))
			end,
			list = function()
				for _, s in Vars.schematics:all() do
					tellSchematic(s)
					if s.file ~= nil then
						tell(if s.file:exists() then Schematics.read(s.file).labels:toString() else "gone")
					end
				end
				local all = Seq.new()
				for _, file in root:list() do
					all:add(file:name())
				end
				all:sort()
				local tags = Core.settings:getJson("schematic-tags", Seq, "java.lang.String", Seq.new)
				tell(`{all:toString()} {tags:toString()}`)
			end,
			dispose = function()
				for _, p in pictures do
					p.gone = true
				end
				table.clear(pictures)
			end,
			empty = function()
				Vars.schematics:all():clear()
				Core.settings:putJson("schematic-tags", "java.lang.String", Seq.new())
				dialogs.all[1] = SchematicsDialog.new()
			end,
			core = function(v: number)
				core = if v < 0 then nil else cores[v + 1]
			end,
			free = function(v: number)
				Vars.state.rules.infiniteResources = v > 0
			end,
			allowed = function(v: number)
				Vars.state.rules.schematicsAllowed = v > 0
			end,
			chat = function(v: number)
				chat = v > 0
			end,
			at = function(v: number)
				at = v
			end,
			tap = function(v: number)
				icon(text(v)):fireClick()
			end,
			picture = function()
				picture():fireClick()
			end,
			enter = function()
				screens.pointer(picture(), InputEvent.InputEventType.enter)
			end,
			exit = function()
				screens.pointer(picture(), InputEvent.InputEventType.exit)
			end,
			label = function(v: number)
				label(text(v)):fireClick()
			end,
			onlabel = function(v: number)
				point(label(text(v)))
			end,
			onicon = function(v: number)
				point(icon(text(v)))
			end,
			away = function()
				scenes.pointer.x, scenes.pointer.y = 0, 0
			end,
			hidden = function()
				for i = 0, screens.count() - 1 do
					local e = screens.element(i)
					if Obj.instanceOf(e, ScrollPane) then
						tell(`{e.disableX},{e.disableY}`)
					elseif Obj.instanceOf(e, Label) then
						tell(if e.wrap then "w" else "-")
					elseif Obj.instanceOf(e, Dialog) then
						tell(tostring(e.fillParent))
					end
				end
			end,
			focus = function(v: number)
				Core.scene:setKeyboardFocus(if v < 0 then nil else dialogs.nth(TextField, v))
			end,
			right = function(v: number)
				for _, l in dialogs.nth(TextField, v):getListeners() do
					if Obj.instanceOf(l, ClickListener) and l:getButton() == KeyCode.mouseRight then
						l:clicked(nil, 0, 0)
					end
				end
			end,
		}, "schematicsdialog")
		Vars.schematics, Vars.defaultContentIcons, Vars.schematicDirectory = table.unpack(had, 1, 3)
		for liquid, name in names do
			liquid.localizedName = name
		end
		FileSystem.current = system
		if not ok then
			error(thrown, 0)
		end
	end,
})
