--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's server entry (demo.project.json): a world on the fixed step, with the place's players in it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Rodustry = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any
local Version = require(
	ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("core"):WaitForChild("Version")
) :: any
local Time = require(
	ReplicatedStorage:WaitForChild("Rodustry")
		:WaitForChild("core")
		:WaitForChild("arc")
		:WaitForChild("util")
		:WaitForChild("Time")
) :: any
local Admins = require("@self/Admins")
local Files = require("@self/Files")
local Game = require("@self/Game")
local Kept = require("@self/Kept")
local Link = require("@self/Link")
local Packs = require("@self/Packs")
local Playlist = require("@self/Playlist")
local Runner = require("@self/Runner")
local Store = require("@self/Store")
local TextFilter = require("@self/TextFilter")
local Texts = require("@self/Texts")

-- How often what players changed is looked at. Kept says how often it is saved.
local KEEP_SECONDS = 5

print(`Rodustry demo server: porting Mindustry {Rodustry.upstream.MINDUSTRY_TAG}`)

-- As the client's launcher does: both ends name the same version, and so do the saves.
Version.init(Version.RODUSTRY)
-- Players are units of the simulation, not Roblox characters.
Players.CharacterAutoLoads = false
-- The world has no clock of its own to know the date by.
Time.setMillis(DateTime.now().UnixTimestampMillis)
Files.serve(os.clock)

local current: Game.Game
local texts = Texts.new(
	TextFilter.new(),
	os.clock,
	function(player: Player, why: Texts.Refusal, intent: any, waited: boolean)
		current:refuse(player, why, intent, waited)
	end
)
texts:serve()
-- This script doesn't yield before the world is there, so no intent comes too early.
local link = Link.new(function(player: Player, intent: buffer)
	current:take(player, intent)
end, os.clock)
current = Game.new({
	link = link,
	texts = texts,
	clock = os.clock,
	rounds = Playlist.new({
		mode = ServerStorage:GetAttribute(Playlist.MODE) :: any,
		maps = ServerStorage:GetAttribute(Playlist.MAPS) :: any,
		read = Files.read,
		seed = Random.new():NextInteger(0, 2 ^ 31 - 1),
	}),
	name = "Rodustry",
	most = Players.MaxPlayers,
	isAdmin = Admins.of(ServerStorage:GetAttribute(Admins.ADMINS)),
})
-- With a world the content is there, and from here on nothing changes a class.
Rodustry.settleClasses()
Packs.new(Packs.read(ServerStorage:FindFirstChild("RodustryPacks")), function(_player: Player): { string }?
	return current:planets()
end, os.clock):serve()
local kept = Kept.new({
	store = Store.new(game.JobId, task.wait) :: any,
	clock = os.clock,
	wait = task.wait,
	spawn = task.spawn,
	refused = function(player: Player, name: string?)
		link:event(player, "notKept", name)
	end,
})
kept:serve()
Players.PlayerRemoving:Connect(function(player: Player)
	current:remove(player)
	kept:remove(player)
end)
game:BindToClose(function()
	kept:close()
end)
Runner.new(function(ticks: number)
	current:tick(ticks)
end):start()
task.spawn(function()
	while true do
		task.wait(KEEP_SECONDS)
		kept:update()
	end
end)
