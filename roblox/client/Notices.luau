--!strict
-- Rodustry: original file (GPL-3.0).
-- What the place has to tell a player that upstream's game has no words for, in the game's own dialogs and notices. The
-- texts are English in every language: upstream's bundles have none for them.
--
--   Notices.refused("filter")     the server didn't take a text (Link's event textRefused)
--   Notices.notKept("saves/1")    a file has no room (notKept), or nothing more is kept, for nil
--   Notices.notSaving()           the files of the last visit couldn't be loaded (Kept.get)
--   Notices.cantHost()            others can't join a player's own game (Host Multiplayer Game)
--   Notices.noMods()              there are no mods (Mods)
--   Notices.noFiles()             a game can't open or save a file on the player's computer (Import, Export, Open Folder)
--   Notices.noLinks()             nor open a web page
--
--   Notices.scripts()             in place of Vars.mods:getScripts(), which runs what is typed into the console
--   Notices.about(dialog)         what the game is, whose work, and where its source is, in the About dialog
--
-- What of the files is told while the game still loads is shown once it is there.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local Events = require(core:WaitForChild("arc"):WaitForChild("Events")) :: any
local EventType = require(core:WaitForChild("game"):WaitForChild("EventType")) :: any
local Scl = require(
	core:WaitForChild("arc"):WaitForChild("scene"):WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Scl")
) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Notices = {}

-- How long a notice at the top stays, in seconds.
Notices.SECONDS = 5

local REFUSED: { [string]: string } = {
	chat = "To talk, use Roblox's chat (its button at the top, or the / key). This one is for commands.",
	code = "This can't be used here: it is too long, or has words that Roblox's filter changes.",
	filter = "Roblox's text filter can't be reached. Try again later.",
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

-- A notice that only shows during a game, which is where texts are written.
function Notices.refused(why: string)
	Vars.ui:showInfoToast(REFUSED[why] or `This text wasn't taken: {why}`, Notices.SECONDS)
end

function Notices.notKept(name: string?)
	whenLoaded(function()
		if name == nil then
			Vars.ui:showErrorMessage("What you change from here on isn't kept for your next visit.")
		else
			Vars.ui:showErrorMessage(
				`There is no room to keep {name} for your next visit. Delete something you don't need.`
			)
		end
	end)
end

function Notices.notSaving()
	whenLoaded(function()
		Vars.ui:showErrorMessage(
			"Your settings and saves couldn't be loaded. What you change now isn't kept. They may be back on your next visit."
		)
	end)
end

-- In place of the dialog that opens a player's own game to others.
function Notices.cantHost()
	Vars.ui:showInfo("Nobody can join a game of your own. To play with others, choose Join Game in the main menu.")
end

-- In place of the dialog of mods, which come from the web or from files, and are Java or JavaScript.
function Notices.noMods()
	Vars.ui:showInfo("Rodustry has no mods: Roblox can't run Mindustry's.")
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

-- The GPL asks that who plays can learn it. Roblox allows a game no links, so it is the repository's name.
Notices.ABOUT = "Rodustry is Mindustry on Roblox, by Jlore Studios. Mindustry is by Anuken and contributors, "
	.. "who aren't affiliated with Rodustry and don't endorse it.\n\n"
	.. "It is free software under the GNU General Public License, version 3, and comes with no warranty. "
	.. "Its source code is on GitHub, as Jlore-Studios/Rodustry."

-- Upstream's dialog has links, which Launcher takes away.
function Notices.about(dialog: any)
	local setup = dialog.setup
	function dialog.setup(self: any)
		setup(self)
		self.cont:clear()
		self.cont:add(Notices.ABOUT):width(math.min(500, Core.graphics:getWidth() / Scl.scl() - 40)):wrap()
	end
end

return Notices
