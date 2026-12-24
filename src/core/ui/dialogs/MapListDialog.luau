--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/MapListDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the view's settings load with the first dialog; the list's columns are counted by what the scene's margins leave.

-- A list of the maps, which a player searches and filters. Abstract: a subclass has showMap(map), and may have
-- buildButtons().
--
-- The translation:
-- - Upstream reads the view's settings, which every map dialog shares, as the class loads, and so after Core.settings
--   has loaded. They are MapListDialog.statics.view here, read as the first dialog is made.
-- - MapPriority's constants carry their comparator, as Java's do.
local BaseDialog = require("./BaseDialog")
local BorderImage = require("../BorderImage")
local Class = require("../../java/Class")
local ClickListener = require("../../arc/scene/event/ClickListener")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core") :: any
local ElementGestureListener = require("../../arc/scene/event/ElementGestureListener")
local Gamemode = require("../../game/Gamemode")
local Icon = require("../../gen/Icon")
local Image = require("../../arc/scene/ui/Image")
local JavaString = require("../../java/JavaString")
local KeyCode = require("../../arc/input/KeyCode")
local Num = require("../../java/Num")
local ObjectMap = require("../../arc/struct/ObjectMap")
local Pal = require("../../graphics/Pal")
local Planets = require("../../content/Planets")
local Room = require("../Room")
local Scaling = require("../../arc/util/Scaling")
local Scl = require("../../arc/scene/ui/layout/Scl")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Seq = require("../../arc/struct/Seq")
local Strings = require("../../arc/util/Strings")
local Structs = require("../../arc/util/Structs")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Tex = require("../../gen/Tex")
local TextureRegionDrawable = require("../../arc/scene/style/TextureRegionDrawable")
local Vars = require("../../Vars") :: any

local f32 = Num.f32
local toLowerCase = JavaString.toLowerCase

local MapListDialog: any = setmetatable({}, BaseDialog)
MapListDialog.__index = MapListDialog
MapListDialog.__newindex = (BaseDialog :: any).__newindex

export type MapListDialog = any

-- MapPriority ----------------------------------------------------------------------------------------------------------

local function byName(m: any): string
	return m:name()
end

local newestFirst = Structs.comparingLong(function(m: any): number
	return -m.file:lastModified()
end)

local MapPriority = {
	name = table.freeze({ name = "name", ordinal = 0, comparator = Structs.comparing(byName) }),
	custom = table.freeze({
		name = "custom",
		ordinal = 1,
		comparator = Structs.comps(
			Structs.comparingBool(function(m: any): boolean
				return not m.custom
			end),
			newestFirst
		),
	}),
	builtin = table.freeze({
		name = "builtin",
		ordinal = 2,
		comparator = Structs.comps(
			Structs.comparingBool(function(m: any): boolean
				return m.custom
			end),
			newestFirst
		),
	}),
	recent = table.freeze({
		name = "recent",
		ordinal = 3,
		comparator = Structs.comps(newestFirst, Structs.comparing(byName)),
	}),
}
MapListDialog.MapPriority = table.freeze(MapPriority)

local PRIORITIES: { any } = { MapPriority.name, MapPriority.custom, MapPriority.builtin, MapPriority.recent }

Class.define(MapPriority, {
	name = "mindustry.ui.dialogs.MapListDialog$MapPriority",
	kind = "enum",
	super = "java.lang.Enum",
	constants = { "name", "custom", "builtin", "recent" },
})

-- MapViewSettings ------------------------------------------------------------------------------------------------------

local MapViewSettings = {}
MapViewSettings.__index = MapViewSettings
MapListDialog.MapViewSettings = MapViewSettings

function MapViewSettings.new(): any
	return setmetatable({
		showBuiltIn = true,
		showCustom = true,
		showModded = true,
		searchAuthor = false,
		searchDescription = false,
		searchModname = false,
		priority = MapPriority.recent,
		planets = Seq.new(),
	}, MapViewSettings)
end

function MapViewSettings.save(self: any)
	Core.settings:putJson("editormapviewsettings", MapViewSettings, self)
end

Class.define(MapViewSettings, {
	name = "mindustry.ui.dialogs.MapListDialog$MapViewSettings",
	kind = "class",
	make = "0",
	fields = {
		"showBuiltIn:boolean!k",
		"showCustom:boolean!k",
		"showModded:boolean!k",
		"searchAuthor:boolean!k",
		"searchDescription:boolean!k",
		"searchModname:boolean!k",
		"priority:mindustry.ui.dialogs.MapListDialog$MapPriority!k",
		"planets:arc.struct.Seq<java.lang.String>!k",
	},
})

-- One for all the map dialogs.
local statics: { view: any } = { view = nil }
MapListDialog.statics = statics

-- MapListDialog --------------------------------------------------------------------------------------------------------

function MapListDialog.construct(self: any, title: string, displayType: boolean)
	BaseDialog.construct(self, title)
	if statics.view == nil then
		statics.view = Core.settings:getJson("editormapviewsettings", MapViewSettings, MapViewSettings.new)
	end

	self.activeDialog = nil
	self.searchString = nil
	self.modes = Seq.new()
	self.availablePlanets = Seq.new()
	self.mapTable = Table.new()
	self.searchField = nil
	self.rulesCache = ObjectMap.new()

	self.displayType = displayType

	self.buttons:remove()

	self:addCloseListener()

	self:hidden(function()
		self.rulesCache:clear()
	end)
	self:shown(function()
		self:setup()
	end)
	self:onResize(function()
		if self.activeDialog ~= nil then
			self.activeDialog:hide()
		end
		self:setup()
	end)
end

function MapListDialog.buildButtons(_self: MapListDialog) end

local function accessible(p: any): boolean
	return p.accessible
end

function MapListDialog.setup(self: MapListDialog)
	self.availablePlanets = Vars.content:planets():select(accessible):map(function(p: any): string
		return p.name
	end)
	self.availablePlanets:add(Planets.sun.name)

	self:makeButtonOverlay()

	local buttons = self.buttons
	buttons:clearChildren()

	self.searchString = nil

	local function hide()
		self:hide()
	end
	if Core.graphics:isPortrait() and self.displayType then
		buttons:button("@back", Icon.left, hide):size(210 * 2, 64):colspan(2)
		buttons:row()
	else
		buttons:button("@back", Icon.left, hide):size(210, 64)
	end

	self:buildButtons()

	local cont = self.cont
	cont:clear()

	self:rebuildMaps()

	local pane: any = ScrollPane.new(self.mapTable)
	pane:setFadeScrollBars(false)
	pane:setScrollingDisabledX(true)

	local search: any = Table.new()
	search:image(Icon.zoom)
	self.searchField = search
		:field("", function(t: string)
			self.searchString = if #t > 0 then toLowerCase(t) else nil
			self:rebuildMaps()
		end)
		:maxTextLength(50)
		:growX()
		:get()
	self.searchField:setMessageText("@editor.search")
	search
		:button(Icon.filter, Styles.emptyi, function()
			self:showMapFilters()
		end)
		:tooltip("@editor.filters")

	cont:add(search):growX()
	cont:row()
	cont:add(pane):padLeft(28):uniformX():grow():padBottom(64)
end

-- Whether what's searched for is in the map's name, or in what else the settings say to look in.
local function found(searchString: string, map: any): boolean
	local view = statics.view
	local function has(text: string): boolean
		return string.find(toLowerCase(text), searchString, 1, true) ~= nil
	end
	return has(map:plainName())
		or (view.searchAuthor and has(map:plainAuthor()))
		or (view.searchDescription and has(map:plainDescription()))
		or (view.searchModname and has(if map.mod == nil then "" else Strings.stripColors(map.mod.meta.displayName)))
end

function MapListDialog.rebuildMaps(self: MapListDialog)
	local mapTable = self.mapTable
	mapTable:clear()

	mapTable:marginRight(12)

	local maxwidth = math.max(Num.toInt(f32(Room.width() / Scl.scl(230))), 1)
	local mapsize = 200
	local noMapsShown = true

	local i = 0

	local view = statics.view
	local maps = Vars.maps
	local mapList: any = Seq.new()
	local activePlanetFilters = view.planets:select(function(p: string): boolean
		return self.availablePlanets:contains(p)
	end)

	if view.showCustom then
		mapList:addAll(maps:customMaps())
	end
	if view.showBuiltIn then
		mapList:addAll(maps:defaultMaps())
	end
	if view.showModded then
		mapList:addAll(maps:moddedMaps())
	end

	mapList:distinct()
	mapList:sort(view.priority.comparator)

	for _, map in mapList do
		local invalid = false
		for _, mode in self.modes do
			invalid = invalid or not mode:valid(map)
		end

		-- Only filter through active planets.
		if not activePlanetFilters:isEmpty() then
			local rules = self.rulesCache:getProv(map, function(): any
				return map:rules()
			end)
			if not activePlanetFilters:contains(rules.planet.name) then
				continue
			end
		end

		if invalid or (self.searchString ~= nil and not found(self.searchString, map)) then
			continue
		end

		noMapsShown = false

		if i % maxwidth == 0 then
			mapTable:row()
		end

		local button = mapTable
			:button("", Styles.grayt, function()
				self:showMap(map)
			end)
			:width(mapsize)
			:bottom()
			:pad(8)
			:get()
		button:clearChildren()
		button:margin(9)
		button:bottom()

		-- TODO hide in editor?
		button
			:tableCons(function(t: any)
				t:left()
				for _, mode in Gamemode.all do
					local icon = Vars.ui:getIcon("mode" .. Strings.capitalize(mode.name) .. "Small")
					if mode:valid(map) and Core.atlas:isFound(icon:getRegion()) then
						t:image(icon):size(16):pad(4)
					end
				end
				if t:getChildren().size == 0 then
					t:add():size(16):pad(4)
				end
			end)
			:left()
			:row()

		button:add(map:name()):width(mapsize - 18):center():get():setEllipsisBool(true)
		button:row()
		button:image():growX():pad(4):color(Pal.gray)
		button:row()
		local image: any, border: any = Image.new(map:safeTexture()), BorderImage.new(map:safeTexture())
		image:setScaling(Scaling.fit)
		border:setScaling(Scaling.fit)
		button:stack({ image, border }):size(mapsize - 20)

		if self.displayType then
			button:row()
			button
				:add(
					if map.custom
						then "@custom"
						elseif map.workshop then "@workshop"
						elseif map.mod ~= nil then "[lightgray]" .. map.mod.meta.displayName
						else "@builtin"
				)
				:color(Color.gray)
				:padTop(3)
		end

		i += 1
	end

	if noMapsShown then
		mapTable:add("@maps.none")
	end
end

-- Takes an item out of a Seq that has it, or puts it in.
local function toggle(seq: any, item: any)
	if seq:contains(item) then
		seq:remove(item)
	else
		seq:add(item)
	end
end

-- The dialog that asks which planets' maps to show.
local function showPlanets(self: any)
	local view = statics.view
	local dialog: any = BaseDialog.new("@editor.filters.planetselect")
	dialog.cont:paneCons(function(t: any)
		t:table(Tex.button, function(t2: any)
			t2:defaults():width(300):height(60)

			local function planetButton(text: string, icon: any, name: string)
				t2:button(text, icon, Styles.flatTogglet, Vars.iconMed, function()
					toggle(view.planets, name)
					self:rebuildMaps()
				end)
					:marginLeft(12)
					:checked(view.planets:contains(name))
					:row()
			end

			planetButton("@rules.anyenv", Icon.planet, Planets.sun.name)

			for _, planet in Vars.content:planets():select(accessible) do
				-- Get the planet's custom icon. Defaults to the default colored planet icon
				local foundIcon = Core.atlas:find(planet.name .. "-ui", planet.name)
				local picon = if Core.atlas:isFound(foundIcon)
					then TextureRegionDrawable.new(foundIcon)
					else Icon.planet:tint(planet.iconColor)

				planetButton(planet.localizedName, picon, planet.name)
			end
		end)
	end)
	dialog:addCloseButton()
	dialog:show()
end

function MapListDialog.showMapFilters(self: MapListDialog)
	local view = statics.view
	local function available(p: string): boolean
		return self.availablePlanets:contains(p)
	end
	local function clearPlanets()
		view.planets:removeAll(available)
		self:rebuildMaps()
	end

	local dialog: any = BaseDialog.new("@editor.filters")
	self.activeDialog = dialog
	dialog:addCloseButton()
	dialog:hidden(function()
		view:save()
	end)
	dialog.cont:tableCons(function(menu: any)
		menu:tableCons(function(tab: any)
			-- Gamemodes
			tab:tableCons(function(t: any)
				t:add("@editor.filters.mode"):padBottom(6):row()
				t:table(Tex.button, function(left: any)
					for _, mode in Gamemode.all do
						local icon = Vars.ui:getIcon("mode" .. Strings.capitalize(mode.name))
						if Core.atlas:isFound(icon:getRegion()) then
							left:button(icon, Styles.emptyTogglei, function()
								toggle(self.modes, mode)
								self:rebuildMaps()
							end)
								:left()
								:size(60)
								:checked(self.modes:contains(mode))
								:tooltip("@mode." .. mode.name .. ".name")
						end
					end
				end)
			end)
				:expandX()
				:pad(5)
			-- Priorities
			tab:tableCons(function(t: any)
				t:add("@editor.filters.priorities"):padBottom(6):row()
				t:table(Tex.button, function(right: any)
					local icons = { Icon.fileText, Icon.players, Icon.hammer, Icon.play }

					for i, prio in PRIORITIES do
						right
							:button(icons[i], Styles.emptyTogglei, function()
								view.priority = prio
								self:rebuildMaps()
							end)
							:size(60)
							:checkedBoolf(function(): boolean
								return view.priority == prio
							end)
							:tooltip("@editor.filters.prioritize." .. prio.name, true)
					end
				end)
			end)
				:expandX()
				:pad(5)
			-- Planet selection dialog similar to the tech tree selection menu
			tab:tableCons(function(t: any)
				t:add(""):padBottom(6):row()
				t:table(Tex.button, function(but: any)
					local pButton = but:button(Icon.planet, Styles.emptyTogglei, function()
						showPlanets(self)
					end)
						:size(60)
						:tooltip("@editor.filters.planetselect")
						:checkedBoolf(function(): boolean
							return view.planets:find(available) ~= nil
						end)
						:get()
					local click: any = ClickListener.new(KeyCode.mouseRight)
					function click.clicked(_: any, _event: any, _x: number, _y: number)
						if Vars.mobile then
							return
						end
						clearPlanets()
					end
					pButton:addListener(click)
					local gesture: any = ElementGestureListener.new()
					function gesture.longPress(_: any, _e: any, _x: number, _y: number): boolean
						if not Vars.mobile then
							return false
						end
						clearPlanets()
						return true
					end
					pButton:addListener(gesture)
				end)
			end)
				:expandX()
				:pad(5)
		end):padBottom(10)
		menu:row()

		-- A button that turns one of the view's settings on and off.
		local function option(t: any, text: string, field: string)
			t:button(text, Styles.flatTogglet, function()
				view[field] = not view[field]
				self:rebuildMaps()
			end)
				:size(150, 60)
				:checked(view[field])
		end

		menu:add("@editor.filters.type"):width(120):left():row()
		menu:table(Tex.button, function(t: any)
			option(t, "@custom", "showCustom")
			option(t, "@builtin", "showBuiltIn")
			option(t, "@modded", "showModded")
		end):padBottom(10)
		menu:row()
		menu:add("@editor.filters.search"):width(120):left():row()
		menu:table(Tex.button, function(t: any)
			option(t, "@editor.filters.author", "searchAuthor")
			option(t, "@editor.filters.description", "searchDescription")
			option(t, "@editor.filters.modname", "searchModname")
		end)
	end)

	dialog:show()
end

function MapListDialog.show(self: MapListDialog, ...: any): any
	BaseDialog.show(self, ...)

	if select("#", ...) == 0 and Core.app:isDesktop() and self.searchField ~= nil then
		Core.scene:setKeyboardFocus(self.searchField)
	end

	return self
end

Class.define(MapListDialog, {
	name = "mindustry.ui.dialogs.MapListDialog",
	kind = "abstract",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(MapListDialog) :: any
