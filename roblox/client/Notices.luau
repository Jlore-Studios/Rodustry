--!strict
-- Rodustry: original file (GPL-3.0).
-- What the place has to tell a player that upstream's game has no words for, in the game's own dialogs and notices. The
-- texts are English in every language: upstream's bundles have none for them.
--
--   Notices.refused("filter")     the server didn't take a text (Link's event textRefused)
--   Notices.waits(place)          a program waits on the server for the player's next new text (textWaits)
--   Notices.keepCode(dialog)      a processor's program that wasn't taken stays in the clipboard, from LogicDialog
--   Notices.notKept("saves/1")    a file has no room (notKept), or nothing more is kept, for nil
--                                 or a schematic has none, for { name, most }: how many they may keep
--   Notices.full(10, 10)          they have so many schematics and may keep so many (Room)
--   Notices.notSaving()           the files of the last visit couldn't be loaded (Kept.get)
--   Notices.notLoaded()           a screen can't open, since the game's files for it didn't come (Later)
--   Notices.cantHost()            others can't join a player's own game (Host Multiplayer Game)
--   Notices.gamepad()             what a gamepad's buttons do, once (host/Gamepad)
--   Notices.noMods()              there are no mods (Mods)
--   Notices.noFiles()             a game can't open or save a file on the player's computer (Import, Export, Open Folder)
--   Notices.noLinks()             nor open a web page
--
--   Notices.LEAVING               while the place is to send the player elsewhere
--   Notices.scripts()             in place of Vars.mods:getScripts(), which runs what is typed into the console
--   Notices.about(dialog, source) what the game is, whose work, and where its source is, in the About dialog
--   Notices.license()             the license's text and that of Arc's, down to their ends
--
-- What of the files is told while the game still loads is shown once it is there.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Align = require(core:WaitForChild("arc"):WaitForChild("util"):WaitForChild("Align")) :: any
local BaseDialog = require(core:WaitForChild("ui"):WaitForChild("dialogs"):WaitForChild("BaseDialog")) :: any
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local Dialog = require(core:WaitForChild("arc"):WaitForChild("scene"):WaitForChild("ui"):WaitForChild("Dialog")) :: any
local Events = require(core:WaitForChild("arc"):WaitForChild("Events")) :: any
local EventType = require(core:WaitForChild("game"):WaitForChild("EventType")) :: any
local License = require("./License")
local Pal = require(core:WaitForChild("graphics"):WaitForChild("Pal")) :: any
local Scl = require(
	core:WaitForChild("arc"):WaitForChild("scene"):WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Scl")
) :: any
local Table = require(
	core:WaitForChild("arc"):WaitForChild("scene"):WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Table")
) :: any
local Time = require(core:WaitForChild("arc"):WaitForChild("util"):WaitForChild("Time")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Notices = {}

-- How long a notice at the top stays, in seconds.
Notices.SECONDS = 5

local REFUSED: { [string]: string } = {
	chat = "To talk, use Roblox's chat (its button at the top, or the / key). This one is for commands.",
	code = "This can't be used here: it is too long, or has words that Roblox's filter changes.",
	filter = "Roblox's text filter can't be reached. Try again later.",
	often = "You are changing programs too quickly.",
	soon = "Wait a minute before you change this text again.",
}

local function whenLoaded(show: () -> ())
	if Vars.clientLoaded then
		show()
		return
	end
	local shown = false
	Events.on(EventType.ClientLoadEvent, function()
		if not shown then
			shown = true
			show()
		end
	end)
end

-- The program of the processor that was edited last, and when, in Time's ticks.
local written: string?, writtenAt = nil, 0
-- For how long a refusal can be of it: the server asks Roblox's filter first.
local ANSWER = 10 * 60
-- Those that wait on the server, by their processors' places, and how many there are.
local waiting: { [string]: string }, waitingCount = {}, 0
-- More than the server has wait (Texts.MOST_LATER). It doesn't say when one is through.
local MOST_WAITING = 50

local function placeOf(at: { x: number, y: number }): string
	return `{at.x} {at.y}`
end

function Notices.keepCode(dialog: any)
	-- show(code, executor, privileged, modified) has modified hear a program that changed.
	local show = dialog.show
	function dialog.show(self: any, code: string?, executor: any, privileged: boolean?, modified: any): any
		if modified == nil then
			return show(self)
		end
		return show(self, code, executor, privileged, function(changed: string)
			written, writtenAt = changed, Time.globalTime
			modified(changed)
		end)
	end
end

-- A program has new words too soon after the last text: it runs, and others see it, when its minute is over.
function Notices.waits(at: { x: number, y: number })
	if written ~= nil then
		if waitingCount >= MOST_WAITING then
			waiting, waitingCount = {}, 0
		end
		if waiting[placeOf(at)] == nil then
			waitingCount += 1
		end
		waiting[placeOf(at)] = written
		written = nil
	end
	Vars.ui:showInfoToast("Saved. With new words in it, it starts in a minute or so.", Notices.SECONDS)
end

-- A notice that only shows during a game, which is where texts are written. The server puts the old program back into a
-- processor whose new one it refused, so what the player wrote is in the clipboard then, and not lost. Of a program that
-- waited it says whose it was.
function Notices.refused(refusal: string | { why: string, build: { x: number, y: number } })
	local why: string, code: string?
	if type(refusal) == "table" then
		local place = placeOf(refusal.build)
		why, code = refusal.why, waiting[place]
		if code ~= nil then
			waiting[place] = nil
			waitingCount -= 1
		end
	else
		why = refusal
		if why ~= "chat" and written ~= nil and Time.globalTime - writtenAt < ANSWER then
			code, written = written, nil
		end
	end
	local text = REFUSED[why] or `This text wasn't taken: {why}`
	if code ~= nil then
		Core.app:setClipboardText(code)
		text ..= "\nYour program is in the game's clipboard: Edit, Load from Clipboard."
	end
	Vars.ui:showInfoToast(text, Notices.SECONDS)
end

-- What the place says to this player (Server's `say`). It looks as what upstream's server says does (Call.infoMessage), but one
-- that is longer than the screen is high can be scrolled, for its button has to be on the screen.
function Notices.said(text: string)
	local dialog: any = Dialog.new("")
	local cont = dialog.cont
	cont:image():width(400):pad(2):height(4):color(Pal.accent)
	cont:row()
	cont:paneCons(function(inner: any)
		-- A text whose first letter is an "@" is no name of one of the game's.
		inner:add((string.gsub(text, "^@", " @"))):width(400):wrap():get():setAlignment(Align.center, Align.center)
	end)
	dialog.buttons
		:button("@ok", function()
			dialog:hide()
		end)
		:size(110, 50)
		:pad(4)
	dialog:closeOnBack()
	dialog:show()
end

-- On the loading screen, once the player has left the world of a place that sends them on (Place).
Notices.LEAVING = "Leaving..."

-- "1 schematic", "10 schematics".
local function schematics(count: number): string
	return `{count} {if count == 1 then "schematic" else "schematics"}`
end

-- What the player was about to keep or change is as it was, and what they drew is still in their hands.
function Notices.full(count: number, most: number)
	local text = `You may keep {schematics(most)} here, and you have {count}.`
	if count <= most then
		text ..= " Delete one to keep another."
	else
		text ..= ` You can use, export and delete them all, but to add or change one, delete {count - most} first.`
	end
	Vars.ui:showInfo(text)
end

function Notices.notKept(name: (string | { name: string, most: number })?)
	whenLoaded(function()
		if type(name) == "table" then
			Vars.ui:showErrorMessage(
				`There is no room to keep {name.name} for your next visit: you may keep {schematics(name.most)} here.`
			)
		elseif name == nil then
			Vars.ui:showErrorMessage("What you change from here on isn't kept for your next visit.")
		else
			Vars.ui:showErrorMessage(
				`There is no room to keep {name} for your next visit. Delete something you don't need.`
			)
		end
	end)
end

-- What the place that has the player's schematics itself wouldn't change is as it was. why: its words. most: there is no room for more.
function Notices.back(why: string?, most: number?, count: number)
	if most ~= nil then
		Notices.full(count, most)
	elseif why ~= nil then
		-- They are the place's, so a "[" is a letter, and "@ok" is no name of a text.
		Vars.ui:showInfo((string.gsub(string.gsub(why, "%[", "[["), "^@", " @")))
	end
end

function Notices.noSchematics()
	whenLoaded(function()
		Vars.ui:showErrorMessage(
			"Your schematics couldn't be loaded, so none can be saved or changed now. They may be back on your next visit."
		)
	end)
end

function Notices.notSaving()
	whenLoaded(function()
		Vars.ui:showErrorMessage(
			"Your settings and saves couldn't be loaded. What you change now isn't kept. They may be back on your next visit."
		)
	end)
end

function Notices.notLoaded()
	Vars.ui:showInfo("The server didn't send what this needs. Try again.")
end

-- In place of the dialog that opens a player's own game to others.
function Notices.cantHost()
	Vars.ui:showInfo("Nobody can join a game of your own. To play with others, choose Join Game in the main menu.")
end

-- What a gamepad's buttons do: once for each player, the first time they use one.
function Notices.gamepad()
	if Core.settings:getBool("gamepadtold") then
		return
	end
	Core.settings:put("gamepadtold", true)
	Vars.ui:showInfo(table.concat({
		"[accent]Your gamepad[]",
		"Left stick: move",
		"Right stick: the pointer",
		"A, right trigger: choose, build, shoot",
		"B, left trigger: back, cancel, remove",
		"Bumpers: zoom, turn a block, scroll",
		"X: pick the block you point at",
		"Left stick pressed: command units, fly",
		"D-pad: choose a block, or a button in a menu",
		"Y and D-pad: map, pause, clear plans, hold them",
		"View or Create: the menu",
	}, "\n"))
end

-- In place of the dialog of mods, which come from the web or from files, and are Java or JavaScript.
function Notices.noMods()
	Vars.ui:showInfo("Rodustry has no mods: Roblox can't run them.")
end

function Notices.noFiles()
	Vars.ui:showInfo("Roblox doesn't let a game open or save files on your device.")
end

function Notices.noLinks()
	Vars.ui:showInfo("Roblox doesn't let a game open web pages.")
end

-- The console (Developer Options) prints what running a line gives. Upstream's lines are JavaScript.
Notices.NO_SCRIPTS = "Rodustry can't run JavaScript. The console shows the game's log, and 'clear' empties it."
local Scripts = {}

function Scripts.runConsole(_self: any, _text: string): string
	return Notices.NO_SCRIPTS
end

function Notices.scripts(): any
	return Scripts
end

-- Whose work this is, that it has no warranty, its license, and where its source is: the license asks that who plays can learn
-- them, and this is the one screen that says so. Roblox allows a game no links, so the source is named. It says what the game
-- comes from, and not that it is that game: the name is Anuken's.
local ABOUT = "Rodustry, by Jlore Studios. An unofficial port of Mindustry by Anuke and contributors, who aren't affiliated with it "
	.. "and don't endorse it.\n\n"
	.. "Copyright (C) Anuke and contributors\nCopyright (C) 2026 Jlore Studios\n\n"
	.. "It uses Mindustry's code, changed, and its art, and parts of Arc (Apache License 2.0). It is free software under the GNU "
	.. "General Public License, version 3, with no warranty: you may copy, change and share it.\n\nSource code: "
-- Whose the sounds and the music are (SoundPack.credits), or nil if the place has none.
Notices.heard = nil :: string?
Notices.SOURCE = "on GitHub, Jlore-Studios/Rodustry"

-- Roblox's Community Standards ("Directing Users Off-Platform") allow no game to show another site's address, and the GPL has
-- four and the Apache License two, none of them in their terms. So these say that there is one. The texts in ./License and
-- ./LicenseApache have them, which every player's copy of the game comes with.
local ADDRESS = "(web address)"
local LEFT_OUT = "Roblox doesn't allow web addresses here, so they are left out below. The files of the game have the "
	.. "licenses word for word, and so has its source code."
local ARC = "The parts of Arc are under this license:"

-- A license's paragraphs, each on one line. It breaks its lines where they are 70 letters long.
local function paragraphs(text: string): { string }
	local out = {}
	text = string.gsub(string.gsub(text, "<https?://[^>]+>", ADDRESS), "https?://%S+", ADDRESS)
	for _, paragraph in string.split(string.gsub(text, "\n%s*\n", "\0"), "\0") do
		local line = string.gsub(string.match(paragraph, "^%s*(.-)%s*$") :: string, "%s+", " ")
		if line ~= "" then
			-- A "[" is a letter, and begins no color.
			table.insert(out, (string.gsub(line, "%[", "[[")))
		end
	end
	return out
end

-- How many letters of the licenses are laid out in a frame, all of a paragraph with its first. All 50,000 at once took half a second.
local LETTERS = 700

function Notices.license()
	local dialog = BaseDialog.new("GNU General Public License")
	dialog:addCloseButton()
	local text = Table.new()
	-- The scroll bar takes this much of the pane, on the right.
	local bar = 40
	local width = math.min(700, Core.graphics:getWidth() / Scl.scl() - 40 - bar)
	-- Loaded here, for few players read it and it needn't come before the game.
	local apache = require("./LicenseApache")
	local all, rest = {}, 0
	for _, part in { { LEFT_OUT }, paragraphs(License), { ARC }, paragraphs(apache) } do
		for _, paragraph in part do
			table.insert(all, paragraph)
			rest += #paragraph
		end
	end
	local made, shown, high, whole = 0, 0, 0, 0
	-- Adds what comes next, and leaves as much room below as the rest will take by what came first, so that the scroll bar is as long as it will be. That
	-- stays as it is till the end: with another height all that is there would be moved.
	local function more(letters: number)
		local till = shown + letters
		while shown < till and made < #all do
			made += 1
			local cell = text:add(all[made]):width(width):wrap():padBottom(12):padRight(bar)
			cell:row()
			shown += #all[made]
			rest -= #all[made]
			-- Laid out here at the size that it will have, so that the page does it no more.
			local label = cell:get()
			label:setWidth(Scl.scl(width))
			label:setHeight(label:getPrefHeight())
			label:validate()
			high += label:getHeight() / Scl.scl() + 12
		end
		text:marginBottom(if made < #all then math.max(whole - high, 0) else 0)
	end
	-- What is seen of it at first.
	repeat
		more(LETTERS)
	until made == #all or high > Core.graphics:getHeight() / Scl.scl()
	whole = high / shown * (shown + rest)
	more(0)
	dialog.cont:pane(text)
	dialog:show()
	-- The rest, a frame after another: a dialog itself has fewer frames while nothing on it changes.
	local function on()
		if made < #all and dialog:isShown() then
			more(LETTERS)
			Core.app:post(on)
		end
	end
	Core.app:post(on)
end

-- In place of what upstream's dialog has: links, and a page with an address to write to. source: where the source of this place
-- is (Said), SOURCE if nil.
function Notices.about(dialog: any, source: string?)
	function dialog.setup(self: any)
		self.cont:clear()
		self.buttons:clear()
		self:addCloseButton()
		self.cont
			:add(`{ABOUT}{source or Notices.SOURCE}.` .. (if Notices.heard ~= nil then `\n\n{Notices.heard}` else ""))
			:width(math.min(600, Core.graphics:getWidth() / Scl.scl() - 40))
			:wrap()
		self.buttons:button("License", Notices.license):size(200, 64)
	end
end

return Notices
