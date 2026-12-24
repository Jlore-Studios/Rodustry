--!strict
-- Rodustry: original file (GPL-3.0).
-- What the list of players shows under a name: the values in the Player's `leaderstats`, which Server.setStats or a script of the
-- place's makes. And Roblox's own list in place of the game's, for a place that wants it (the server's option robloxList).
--
--   PlayerStats.of(player)            the first four in the game's markup, in a line or two, or nil
--   PlayerStats.useRobloxList()       after the interface is made
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local core = rodustry:WaitForChild("core")
local Events = require(core:WaitForChild("arc"):WaitForChild("Events")) :: any
local EventType = require(core:WaitForChild("game"):WaitForChild("EventType")) :: any
local PlayerListFragment =
	require(core:WaitForChild("ui"):WaitForChild("fragments"):WaitForChild("PlayerListFragment")) :: any
local Remotes = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Remotes")) :: any
local Title = require(rodustry:WaitForChild("net"):WaitForChild("Title")) :: any
local UI = require(core:WaitForChild("core"):WaitForChild("UI")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local PlayerStats = {}

PlayerStats.MOST = 4
-- From here on a number is short, as the game has its items': 120k.
PlayerStats.SHORT = 100000

local function written(value: any): string
	if type(value) ~= "number" then
		return (string.gsub(tostring(value), "%[", "[["))
	elseif math.abs(value) >= PlayerStats.SHORT then
		return UI.formatAmount(value)
	elseif value % 1 == 0 then
		return string.format("%d", value)
	end
	return (string.gsub(string.format("%.2f", value), "%.?0+$", ""))
end

function PlayerStats.of(player: Player): { string }?
	local folder = player:FindFirstChild("leaderstats")
	if folder == nil then
		return nil
	end
	local stats = {}
	for i, value: any in folder:GetChildren() do
		if value:IsA("ValueBase") then
			-- As Roblox's list orders them.
			local primary: any, priority: any = value:FindFirstChild("IsPrimary"), value:FindFirstChild("Priority")
			table.insert(stats, {
				value = value,
				primary = primary ~= nil and primary.Value == true,
				priority = if priority ~= nil then priority.Value else 0,
				at = i,
			})
		end
	end
	if #stats == 0 then
		return nil
	end
	table.sort(stats, function(a, b): boolean
		if a.primary ~= b.primary then
			return a.primary
		elseif a.priority ~= b.priority then
			return a.priority > b.priority
		end
		return a.at < b.at
	end)
	local out = {}
	for i = 1, math.min(#stats, PlayerStats.MOST) do
		local value = stats[i].value
		table.insert(out, `{Title.markup(value.Name)} {written(value.Value)}`)
	end
	-- A phone's row has room for two beside each other.
	local across = if Vars.mobile then 2 else PlayerStats.MOST
	local lines = {}
	for i = 1, #out, across do
		table.insert(lines, table.concat(out, "   ", i, math.min(i + across - 1, #out)))
	end
	return lines
end

-- Of a player of the world's, for PlayerListFragment.statsOf.
function PlayerStats.ofUser(user: any): { string }?
	for _, player in Players:GetPlayers() do
		if player:GetAttribute(Remotes.NAME) == user.name then
			return PlayerStats.of(player)
		end
	end
	return nil
end

-- Roblox draws its list at the top right, over the minimap, and opens it as soon as it is enabled. So at a computer it comes with the
-- first press of the game's key for its own, and from then on Tab is Roblox's. A phone has no such key: there the list is
-- in Roblox's menu, and the game's button still opens the game's. At a computer the menu has an entry for that.
function PlayerStats.useRobloxList()
	local enabled, own = false, false
	local function enable()
		if not enabled then
			enabled = true
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, true)
		end
	end
	PlayerListFragment.instead = function(): boolean
		if Vars.mobile or own then
			return false
		end
		enable()
		return true
	end
	Vars.ui.paused.players = function()
		own = true
		Vars.ui.listfrag:toggle()
		own = false
	end
	Events.on(EventType.WorldLoadEvent, function()
		if Vars.mobile and Vars.net:client() then
			enable()
		end
	end)
end

return PlayerStats
