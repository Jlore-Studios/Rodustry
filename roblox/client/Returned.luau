--!strict
-- Rodustry: original file (GPL-3.0).
-- The schematics that the place wouldn't save, rename or delete, where it has them in a store of its own
-- (roblox/server/SchematicStore): each is again what it is there, in the player's files, in the game's list and on its screen, and
-- the player reads why.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HostFiles = require("./host/HostFiles")
local Notices = require("./Notices")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Fi = require(core:WaitForChild("arc"):WaitForChild("files"):WaitForChild("Fi")) :: any
local KeptFiles = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("KeptFiles")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Returned = {}

-- What the server says (Kept's `back`): the files as they are there, no bytes for one that isn't, and why.
export type Back = { files: { HostFiles.Change }, why: string?, most: number? }

function Returned.schematics(files: HostFiles.HostFiles, back: Back)
	for _, file in back.files do
		-- What the player has changed again since is on its way there.
		if files:restore(file.name, file.bytes) then
			Vars.schematics:reread(Fi.new(`{HostFiles.DIRECTORY}/{file.name}`))
		end
	end
	local dialog = Vars.ui.schematics
	-- What it shows may be one that is gone.
	if dialog.info:isShown() then
		dialog.info:hide()
	end
	if dialog:isShown() then
		dialog.rebuildPane()
	end
	Notices.back(back.why, back.most, files:count(KeptFiles.SCHEMATICS))
end

return Returned
