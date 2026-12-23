--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/builder/MenuBuilder.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the fields take a Field suffix, and the token is two halves.

-- Builder for presenting a complex menu to the player.
--
-- The translation: Java's setters share their fields' names, so the fields take a Field suffix (titleField), and the
-- long token is tokenHi and tokenLo, set by token(hi, lo), and { hi, lo } to Call. MenuBuilder.of takes a NodeBuilder or DSL text.
local Call = require("../../gen/Call")
local UiDslParser = require("./UiDslParser")
local Vars = require("../../Vars")

local MenuBuilder = {}
MenuBuilder.__index = MenuBuilder

export type MenuBuilder = typeof(setmetatable(
	{} :: {
		-- Title string; if null, no title is shown at all (the orange bar is removed too)
		titleField: string?,
		-- If false, the dialog will not immediately be hidden when a button with a click listener is clicked. keep in
		-- mind that users will be able to spam buttons.
		hideOnClickField: boolean,
		-- If true (default), existing menus with this ID are hidden.
		hideExistingField: boolean,
		-- If true (default), the dialog fills the screen. If you're showing something small, make it false. For large
		-- complex menus, this has to be true in order to work properly.
		fillScreenField: boolean,
		-- Unique value that is passed to the result after menu is closed.
		tokenHi: number,
		tokenLo: number,
		-- ID for menu callback; you can reuse this as long as you have unique keys for button results.
		idField: number,
		-- contents of the dialog, must not be null
		ui: any,
	},
	MenuBuilder
))

function MenuBuilder.new(): MenuBuilder
	return setmetatable({
		titleField = nil :: string?,
		hideOnClickField = true,
		hideExistingField = true,
		fillScreenField = true,
		tokenHi = 0,
		tokenLo = 0,
		idField = 0,
		ui = nil :: any,
	}, MenuBuilder)
end

-- Returns a menu constructed from a builder, or from a DSL string (see UI DSL docs).
function MenuBuilder.of(ui: any): MenuBuilder
	local builder = MenuBuilder.new()
	builder.ui = if type(ui) == "string" then UiDslParser.parse(ui) else ui
	return builder
end

-- Whether a call to one player reaches anyone, or fails as Java's does: a server's to a player without a connection.
-- Java's does nothing anywhere else, and Call doesn't take a nil connection for one.
local function reaches(player: any): boolean
	return player.con ~= nil or Vars.net:server()
end

-- Submits this menu to the relevant player.
function MenuBuilder.show(self: MenuBuilder, player: any)
	if not reaches(player) then
		return
	end
	Call.menuBuilder(
		player.con,
		self.idField,
		{ self.tokenHi, self.tokenLo },
		self.titleField,
		self.hideOnClickField,
		self.hideExistingField,
		self.fillScreenField,
		self.ui
	)
end

-- Submits this menu to all players.
function MenuBuilder.showAll(self: MenuBuilder)
	Call.menuBuilder(
		self.idField,
		{ self.tokenHi, self.tokenLo },
		self.titleField,
		self.hideOnClickField,
		self.hideExistingField,
		self.fillScreenField,
		self.ui
	)
end

-- Rebuilds a specific Table with the specified elementId. This can be used for updating dialog content based on user
-- interaction.
function MenuBuilder.update(self: MenuBuilder, player: any, elementId: string)
	if not reaches(player) then
		return
	end
	Call.menuBuilderUpdate(player.con, self.idField, elementId, self.ui)
end

function MenuBuilder.hideExisting(self: MenuBuilder, hideExisting: boolean): MenuBuilder
	self.hideExistingField = hideExisting
	return self
end

function MenuBuilder.token(self: MenuBuilder, hi: number, lo: number): MenuBuilder
	self.tokenHi = hi
	self.tokenLo = lo
	return self
end

function MenuBuilder.title(self: MenuBuilder, title: string?): MenuBuilder
	self.titleField = title
	return self
end

function MenuBuilder.hideOnClick(self: MenuBuilder, hideOnClick: boolean): MenuBuilder
	self.hideOnClickField = hideOnClick
	return self
end

function MenuBuilder.fillScreen(self: MenuBuilder, fillScreen: boolean): MenuBuilder
	self.fillScreenField = fillScreen
	return self
end

function MenuBuilder.id(self: MenuBuilder, id: number): MenuBuilder
	self.idField = id
	return self
end

return MenuBuilder
