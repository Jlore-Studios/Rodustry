--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/MenuFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the dialogs its buttons show are looked up on the click, and a host may leave entries out, or the background until it's seen.

-- The translation:
-- - MenuButton.new(text, icon, runnable, submenu?): Java's varargs submenu is an array. The one that makes a button of a
--   submenu alone is MenuButton.ofSubmenu(text, icon, submenu).
-- - entries: a host's own. By name, which of upstream's entries there are (ENTRIES), and all of them if nil. It takes
--   effect as the menu is built, and desktopButtons is nil then.
-- - black: a host's own, for a player who goes straight into a world and may never see the menu. As long as it says so MenuRenderer isn't made,
--   which takes a sixth of the loading screen, and what is behind the menu is black.
-- - nameplate: a host's own: the region of the game's name as an image, in place of upstream's logo. nil: it's written. by: whose game it is, which
--   is said before the version, or nil. It takes effect as the menu is built.
-- - Vars.becontrol checks for bleeding edge builds, which the port has none of (port/status.json): nil, it is inactive.
local Actions = require("../../arc/scene/actions/Actions") :: any
local Align = require("../../arc/util/Align")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core") :: any
local Draw = require("../../arc/graphics/g2d/Draw")
local EventType = require("../../game/EventType") :: any
local Events = require("../../arc/Events")
local Fill = require("../../arc/graphics/g2d/Fill")
local Fonts = require("../Fonts") :: any
local Icon = require("../../gen/Icon") :: any
local ImageButton = require("../../arc/scene/ui/ImageButton") :: any
local Interp = require("../../arc/math/Interp")
local Mathf = require("../../arc/math/Mathf")
local MenuRenderer = require("../../graphics/MenuRenderer") :: any
local MobileButton = require("../MobileButton") :: any
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Styles = require("../Styles") :: any
local Tex = require("../../gen/Tex") :: any
local TextButton = require("../../arc/scene/ui/TextButton") :: any
local Tmp = require("../../arc/util/Tmp")
local Touchable = require("../../arc/scene/event/Touchable")
local Vars = require("../../Vars") :: any
local Version = require("../../core/Version")
local WidgetGroup = require("../../arc/scene/ui/layout/WidgetGroup") :: any

local f32, toInt = Num.f32, Num.toInt

-- Represents a menu button definition.
local MenuButton = {}
MenuButton.__index = MenuButton

export type MenuButton = typeof(setmetatable(
	{} :: {
		icon: any,
		text: string,
		-- Ran when the button is clicked. Ignored on desktop if submenu is not nil.
		runnable: (() -> ())?,
		-- Shown when this button is clicked. Used instead of runnable on desktop.
		submenu: Seq.Seq?,
	},
	MenuButton
))

-- new(text, icon, runnable): a simple menu button, which behaves the same way on desktop and mobile. With a submenu, a
-- button that runs the runnable when clicked on mobile or shows the submenu on desktop.
function MenuButton.new(text: string, icon: any, runnable: (() -> ())?, submenu: { MenuButton }?): MenuButton
	return setmetatable({
		icon = icon,
		text = text,
		runnable = runnable,
		submenu = if submenu ~= nil then Seq.with(table.unpack(submenu)) else nil,
	}, MenuButton) :: any
end

-- A desktop-only button; used internally.
function MenuButton.ofSubmenu(text: string, icon: any, submenu: { MenuButton }): MenuButton
	return MenuButton.new(text, icon, function() end, submenu)
end

-- What Rodustry has of upstream's logo: room for its own name.
local NAMEPLATE = table.freeze({ width = 400, height = 72, scale = 1 })
-- What the image of a host's name needs besides its own height, for the version below it.
local NAMEPLATE_BELOW = 36

local MenuFragment = {}
MenuFragment.__index = MenuFragment
MenuFragment.MenuButton = MenuButton
MenuFragment.black = nil :: (() -> boolean)?
MenuFragment.nameplate = nil :: any?
MenuFragment.by = nil :: string?
-- The names of upstream's entries.
MenuFragment.ENTRIES = table.freeze({
	"campaign",
	"join",
	"custom",
	"load",
	"schematics",
	"database",
	"about",
	"editor",
	"workshop",
	"mods",
	"settings",
	"quit",
})

export type MenuFragment = any

function MenuFragment.new(): MenuFragment
	return setmetatable({
		-- Private.
		container = nil,
		submenu = nil,
		currentMenu = nil,
		renderer = nil,
		customButtons = Seq.new(),
		-- Public.
		desktopButtons = nil,
		entries = nil,
	}, MenuFragment)
end

-- Whether the menu has one of upstream's entries.
local function has(self: any, entry: string): boolean
	return self.entries == nil or self.entries[entry] == true
end

local buildDesktop: (self: any) -> ()
local buildMobile: (self: any) -> ()

function MenuFragment.build(self: MenuFragment, parent: any)
	local ui = Vars.ui
	local function black(): boolean
		return MenuFragment.black ~= nil and MenuFragment.black()
	end
	if not black() then
		self.renderer = MenuRenderer.new()
	end

	local group = WidgetGroup.new()
	group:update(function()
		-- It takes Vars.world's tiles, so not while there is a game.
		if self.renderer == nil and Vars.state:isMenu() and not black() then
			self.renderer = MenuRenderer.new()
		end
	end)
	group:setFillParent(true)
	group:visible(function(): boolean
		return not Vars.ui.editor:isShown()
	end)
	parent:addChild(group)

	parent = group

	parent:fillDrawRect(function()
		if self.renderer == nil then
			Draw.color(Color.black)
			Fill.crect(0, 0, Core.graphics:getWidth(), Core.graphics:getHeight())
			Draw.color()
			return
		end
		self.renderer:render()
	end)

	local function noConsole(): boolean
		return not Vars.ui.consolefrag:shown()
	end

	parent:fill(function(c: any)
		c:paneCons(Styles.noBarPane, function(cont: any)
			self.container = cont
			cont.name = "menu container"

			if not Vars.mobile then
				c:left()
				buildDesktop(self)
				Events.on(EventType.ResizeEvent, function()
					buildDesktop(self)
				end)
			else
				buildMobile(self)
				Events.on(EventType.ResizeEvent, function()
					buildMobile(self)
				end)
			end
		end)
			:with(function(pane: any)
				pane:setOverscroll(false, false)
			end)
			:grow()
	end)

	parent:fill(function(c: any)
		local style = ImageButton.ImageButtonStyle.new()
		style.up = Tex.discordBanner
		c:bottom()
			:right()
			:button(Icon.discord, style, function()
				Vars.ui.discord:show()
			end)
			:visibleBoolp(noConsole)
			:marginTop(9)
			:marginLeft(10)
			:tooltip("@discord")
			:size(84, 45)
			:name("discord")
	end)

	--info icon
	if Vars.mobile then
		--left/right gutter areas
		parent:fillDrawRect(function()
			local scene = Core.scene
			local w, h = Core.graphics:getWidth(), Core.graphics:getHeight()
			if scene.marginLeft > 0 then
				Tex.paneRight:draw(0, 0, scene.marginLeft, h)
			end

			if scene.marginRight > 0 then
				Tex.paneLeft:draw(f32(w - scene.marginRight), 0, scene.marginRight, h)
			end

			if scene.marginBottom > 0 then
				local width = f32(f32(w - scene.marginRight) - scene.marginLeft)
				Tex.paneTop:draw(scene.marginLeft, 0, width, scene.marginBottom)
			end
		end)

		parent:fill(function(c: any)
			c:bottom():left()
			c:button(Icon.terminal, function()
				Vars.ui.consolefrag:toggleMobile()
			end)
				:visibleBoolp(function(): boolean
					return noConsole() and Core.settings:getBool("console")
				end)
				:pad(4)
				:size(60)
				:left()
				:row()

			local style = TextButton.TextButtonStyle.new()
			style.font = Fonts.def
			style.fontColor = Color.white
			style.up = Tex.infoBanner
			c:button("", style, function()
				Vars.ui.about:show()
			end)
				:size(84, 45)
				:visibleBoolp(function(): boolean
					return noConsole() and has(self, "about")
				end)
				:name("info")
		end)
	elseif Vars.becontrol ~= nil and Vars.becontrol:active() then
		parent:fill(function(c: any)
			c:bottom()
				:right()
				:button("@be.check", Icon.refresh, function()
					ui.loadfrag:show()
					Vars.becontrol:checkUpdate(function(result: boolean)
						ui.loadfrag:hide()
						if not result then
							ui:showInfo("@be.noupdates")
						end
					end)
				end)
				:size(200, 60)
				:name("becheck")
				:update(function(t: any)
					t:getLabel():setColor(
						if Vars.becontrol:isUpdateAvailable()
							then Tmp.c1:set(Color.white):lerp(Pal.accent, Mathf.absin(5, 1))
							else Color.white
					)
				end)
		end)
	end

	local versionText = (if Version.build == -1 then "[#fc8140aa]" else "[#ffffffba]")
		.. (if MenuFragment.by ~= nil then `by {MenuFragment.by} - ` else "")
		.. Version.combined()
	parent:fillDrawRect(function()
		local graphics = Core.graphics
		-- Upstream's logo isn't Rodustry's to use (LICENSES.md), so a host's atlas has none, and the name stands in its place.
		local named = Core.atlas.has ~= nil and not Core.atlas:has("logo")
		local plate = if named then MenuFragment.nameplate else nil
		local logo = if not named then Core.atlas:find("logo") else plate or NAMEPLATE
		local width, height = graphics:getWidth(), f32(graphics:getHeight() - Core.scene.marginTop)
		local logoscl = f32(Scl.scl(1) * logo.scale)
		local logow = Num.min(f32(logo.width * logoscl), f32(graphics:getWidth() - Scl.scl(20)))
		local logoh = f32(f32(logow * logo.height) / logo.width)

		local fx = toInt(f32(width / 2))
		local buttons = if plate ~= nil and not Vars.mobile then self.buttonsTable else nil
		if buttons ~= nil and not buttons:getChildren():isEmpty() then
			local first = buttons:getChildren():first()
			local top = first:localToStageCoordinates(Tmp.v1:set(0, first:getHeight())).y
			local right = buttons:localToStageCoordinates(Tmp.v1:set(buttons:getWidth(), 0)).x
			-- A low window has no room for it above the buttons, so it stands beside them.
			if top > height - logoh - Scl.scl(NAMEPLATE_BELOW) and right > fx - logow / 2 then
				local shown = Num.min(logow, f32(width - right - Scl.scl(20)))
				logow, logoh = shown, f32(f32(shown * logo.height) / logo.width)
				fx = toInt(f32((right + width) / 2))
			end
		end
		local fy = f32(
			f32(toInt(f32(f32(height - 6) - logoh)) + f32(logoh / 2))
				- (if graphics:isPortrait() then Scl.scl(30) else 0)
		)
		if Core.settings:getBool("macnotch") then
			fy = f32(fy - Scl.scl(Vars.macNotchHeight))
		end

		Draw.color()
		if named and plate == nil then
			local font = Fonts.outline
			local scaleX, scaleY = font:getScaleX(), font:getScaleY()
			font:getData():setScale(f32(logoh / font:getCapHeight() * scaleY * 0.6))
			font:setColor(Pal.accent)
			font:draw("Rodustry", fx, f32(fy + f32(font:getCapHeight() / 2)), Align.center)
			font:getData():setScale(scaleX, scaleY)
		else
			Draw.rect(logo, fx, fy, logow, logoh)
		end

		Fonts.outline:setColor(Color.white)
		Fonts.outline:draw(versionText, fx, f32(f32(fy - f32(logoh / 2)) - Scl.scl(2)), Align.center)
	end).touchableField =
		Touchable.disabled
end

local function checkPlay(run: () -> ()): () -> ()
	return function()
		if not Vars.mods:hasContentErrors() then
			run()
		else
			Vars.ui:showInfo("@mod.noerrorplay")
		end
	end
end

-- Shows one of the ui's dialogs, by its field there.
local function show(dialog: string): () -> ()
	return function()
		Vars.ui[dialog]:show()
	end
end

local function exit()
	Core.app:exit()
end

function buildMobile(self: any)
	local container = self.container
	container:clear()
	container.name = "buttons"
	container:setSize(Core.graphics:getWidth(), Core.graphics:getHeight())

	container:defaults():size(120):pad(5):padTop(4)

	local play = MobileButton.new(Icon.play, "@campaign", checkPlay(show("planet")))
	local custom = MobileButton.new(Icon.rightOpenOut, "@customgame", checkPlay(show("custom")))
	local maps = MobileButton.new(Icon.download, "@loadgame", checkPlay(show("load")))
	local join = MobileButton.new(Icon.add, "@joingame", checkPlay(show("join")))
	local editor = MobileButton.new(Icon.terrain, "@editor", checkPlay(show("maps")))
	local tools = MobileButton.new(Icon.settings, "@settings", show("settings"))
	local mods = MobileButton.new(Icon.book, "@mods", show("mods"))
	local last = if Vars.ios
		then MobileButton.new(Icon.info, "@about.button", show("about"))
		else MobileButton.new(Icon.exit, "@quit", exit)

	local customs = self.customButtons:map(function(b: any): any
		return MobileButton.new(b.icon, b.text, b.runnable or function() end)
	end)

	if self.entries ~= nil then
		-- Those there are, in upstream's order, four in a row or two.
		local portrait = Core.graphics:isPortrait()
		container:marginTop(if portrait then 0 else 60)
		local inRow, count = if portrait then 2 else 4, 0
		local function add(button: any)
			container:add(button)
			count += 1
			if count % inRow == 0 then
				container:row()
			end
		end
		local named: { { any } } = if portrait
			then {
				{ "campaign", play },
				{ "load", maps },
				{ "custom", custom },
				{ "join", join },
				{ "editor", editor },
				{ "settings", tools },
				{ "mods", mods },
			}
			else {
				{ "campaign", play },
				{ "join", join },
				{ "custom", custom },
				{ "load", maps },
				{ "editor", editor },
				{ "settings", tools },
				{ "mods", mods },
			}
		for _, one in named do
			if has(self, one[1]) then
				add(one[2])
			end
		end
		for i = 0, customs.size - 1 do
			add(customs:get(i))
		end
		if has(self, if Vars.ios then "about" else "quit") then
			add(last)
		end
	elseif not Core.graphics:isPortrait() then
		container:marginTop(60)
		container:add(play)
		container:add(join)
		container:add(custom)
		container:add(maps)
		-- add odd custom buttons
		for i = 1, customs.size - 1, 2 do
			container:add(customs:get(i))
		end
		container:row()

		container:add(editor)
		container:add(tools)
		container:add(mods)
		-- add even custom buttons (before the exit button)
		for i = 0, customs.size - 1, 2 do
			container:add(customs:get(i))
		end
		container:add(last)
	else
		container:marginTop(0)
		container:add(play)
		container:add(maps)
		container:row()
		container:add(custom)
		container:add(join)
		container:row()
		container:add(editor)
		container:add(tools)
		container:row()
		container:add(mods)
		-- add custom buttons
		for i = 0, customs.size - 1 do
			container:add(customs:get(i))
			if i % 2 == 0 then
				container:row()
			end
		end
		container:add(last)
	end
end

local function fadeInMenu(self: any)
	self.submenu:clearActions()
	self.submenu:actions({ Actions.alpha(1, f32(0.15), Interp.fade) })
end

local function fadeOutMenu(self: any)
	local submenu = self.submenu
	--nothing to fade out
	if submenu:getChildren():isEmpty() then
		return
	end

	submenu:clearActions()
	submenu:actions({
		Actions.alpha(1),
		Actions.alpha(0, f32(0.2), Interp.fade),
		Actions.run(function()
			submenu:clearChildren()
		end),
	})
end

local function addButtons(self: any, t: any, buttons: { MenuButton })
	for _, b in buttons do
		local out: any
		out = t:button(b.text, b.icon, Styles.flatToggleMenut, function()
			if self.currentMenu == out then
				self.currentMenu = nil
				fadeOutMenu(self)
			elseif b.submenu ~= nil and b.submenu:any() then
				local submenu, scene = self.submenu, Core.scene
				self.currentMenu = out
				submenu:clearChildren()
				fadeInMenu(self)
				--correctly offset the button
				local height = f32(f32(Core.graphics:getHeight() - scene.marginTop) - scene.marginBottom)
				submenu:add():height(f32(f32(height - out:getY(Align.topLeft)) / Scl.scl(1)))
				submenu:row()
				addButtons(self, submenu, b.submenu:toArray())
			else
				self.currentMenu = nil
				fadeOutMenu(self);
				(b.runnable :: any)()
			end
		end)
			:marginLeft(11)
			:get()
		out:update(function()
			out:setChecked(self.currentMenu == out)
		end)
		t:row()
	end
end

function buildDesktop(self: any)
	local container = self.container
	container:clear()
	container:setSize(Core.graphics:getWidth(), Core.graphics:getHeight())

	local width = 230
	local background = Styles.black6

	container:left()
	container:add():width(f32(Core.graphics:getWidth() / 10))
	container
		:table(background, function(t: any)
			self.buttonsTable = t
			t:defaults():width(width):height(70)
			t.name = "buttons"

			if self.desktopButtons == nil then
				-- Those of a list that there are.
				local function those(all: { { any } }): { MenuButton }
					local out = {}
					for _, one in all do
						if has(self, one[1]) then
							table.insert(out, one[2])
						end
					end
					return out
				end
				local buttons = Seq.new()
				self.desktopButtons = buttons
				local play = those({
					{ "campaign", MenuButton.new("@campaign", Icon.play, checkPlay(show("planet"))) },
					{ "join", MenuButton.new("@joingame", Icon.add, checkPlay(show("join"))) },
					{ "custom", MenuButton.new("@customgame", Icon.terrain, checkPlay(show("custom"))) },
					{ "load", MenuButton.new("@loadgame", Icon.download, checkPlay(show("load"))) },
				})
				if #play > 0 then
					buttons:add(MenuButton.ofSubmenu("@play", Icon.play, play))
				end
				local database = those({
					{ "schematics", MenuButton.new("@schematics", Icon.paste, show("schematics")) },
					{ "database", MenuButton.new("@database", Icon.book, show("database")) },
					{ "about", MenuButton.new("@about.button", Icon.info, show("about")) },
				})
				if #database > 0 then
					buttons:add(MenuButton.ofSubmenu("@database.button", Icon.menu, database))
				end
				if has(self, "editor") then
					buttons:add(MenuButton.new("@editor", Icon.terrain, checkPlay(show("maps"))))
				end
				if Vars.steam and has(self, "workshop") then
					buttons:add(MenuButton.new("@workshop", Icon.steam, function()
						Vars.platform:openWorkshop()
					end))
				end
				if has(self, "mods") then
					buttons:add(MenuButton.new("@mods", Icon.book, show("mods")))
				end
				if has(self, "settings") then
					buttons:add(MenuButton.new("@settings", Icon.settings, show("settings")))
				end
			end

			addButtons(self, t, self.desktopButtons:toArray())
			addButtons(self, t, self.customButtons:toArray())
			if has(self, "quit") then
				addButtons(self, t, { MenuButton.new("@quit", Icon.exit, exit) })
			end
		end)
		:width(width)
		:growY()

	container
		:table(background, function(t: any)
			self.submenu = t
			t.name = "submenu"
			t.color.a = 0
			t:top()
			t:defaults():width(width):height(70)
			t:visible(function(): boolean
				return not t:getChildren():isEmpty()
			end)
		end)
		:width(width)
		:growY()
end

-- addButton(text, icon, callback), addButton(text, callback) and addButton(button): adds a custom button to the menu.
-- If a MenuButton's submenu is nil or the player is on mobile, its runnable is invoked on click. Otherwise, the submenu
-- is shown.
function MenuFragment.addButton(self: MenuFragment, a: any, b: any, callback: (() -> ())?)
	if type(a) == "table" then
		self.customButtons:add(a)
	elseif callback == nil then
		self.customButtons:add(MenuButton.new(a, Styles.none, b))
	else
		self.customButtons:add(MenuButton.new(a, b, callback))
	end
end

return MenuFragment
