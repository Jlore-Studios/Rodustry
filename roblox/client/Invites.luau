--!strict
-- Rodustry: original file (GPL-3.0).
-- The button that invites friends, in the menu of a server's world and in the list of players. It opens Roblox's own window,
-- and is only there while Roblox says that this player can invite: not on every device, nor everyone.
--
--   Invites.add(paused)      once Vars.ui is there. paused: which entries the place wants in the menu (Remotes.Said)
--
-- The server is asked first what a friend who comes by the invite brings along (roblox/server/Invites). Without an answer the
-- window opens without it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local PlayerListFragment =
	require(core:WaitForChild("ui"):WaitForChild("fragments"):WaitForChild("PlayerListFragment")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Invites = {}

-- The menu's entry (Server.PAUSED). A place that leaves it out has no button in the list of players either.
Invites.ENTRY = "invite"
-- How many seconds the server has for its answer: a little more than it gives the place.
Invites.PATIENCE = 5
-- How many seconds after a no Roblox is asked again.
Invites.AGAIN = 60

-- What Roblox said last, and when.
local can, askedAt = false, -math.huge
-- Whether a window is on its way.
local opening = false
local listens = false

local function ask()
	askedAt = os.clock()
	task.spawn(function()
		local ok, answer = pcall(SocialService.CanSendGameInviteAsync, SocialService, Players.LocalPlayer)
		can = ok and answer == true
	end)
end

local function remote(): RemoteFunction
	return ReplicatedStorage:WaitForChild("RodustryInvite") :: RemoteFunction
end

-- What the server has for the window, or nil.
local function launchData(): string?
	local done, data = false, nil :: string?
	task.spawn(function()
		local ok, answer = pcall(function(): any
			return remote():InvokeServer("open")
		end)
		done, data = true, if ok and type(answer) == "string" then answer else nil
	end)
	local till = os.clock() + Invites.PATIENCE
	while not done and os.clock() < till do
		task.wait(0.05)
	end
	return data
end

local function listen()
	if listens then
		return
	end
	listens = true
	SocialService.GameInvitePromptClosed:Connect(function(player: Instance)
		if player == Players.LocalPlayer then
			pcall(function()
				remote():InvokeServer("closed")
			end)
		end
	end)
end

function Invites.open()
	if opening then
		return
	end
	opening = true
	task.spawn(function()
		listen()
		local data = launchData()
		local options: ExperienceInviteOptions? = nil
		if data ~= nil then
			options = Instance.new("ExperienceInviteOptions")
			if options ~= nil then
				options.LaunchData = data
			end
		end
		local ok, why = pcall(function()
			SocialService:PromptGameInvite(Players.LocalPlayer, options)
		end)
		opening = false
		if not ok then
			warn(`Rodustry: Roblox's window for invites didn't open: {why}`)
		end
	end)
end

function Invites.add(paused: { string }?)
	if paused ~= nil and table.find(paused, Invites.ENTRY) == nil then
		return
	end
	ask()
	-- What the button does, or nil for no button now.
	local function invites(): (() -> ())?
		if not can and os.clock() - askedAt >= Invites.AGAIN then
			ask()
		end
		return if can then Invites.open else nil
	end
	Vars.ui.paused.invites = invites
	PlayerListFragment.invites = invites
end

return Invites
