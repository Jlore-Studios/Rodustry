--!strict
-- Rodustry: original file (GPL-3.0).
-- The server's part in the invites that players send from the game (roblox/client/Invites). Roblox's own window sends them.
-- What the place has to say here is what a friend who comes by one brings along (Player:GetJoinData().LaunchData):
--
--   Invites.new({ launchData = options.launchData, closed = function(player) ... end, clock = os.clock,
--     wait = task.wait, spawn = task.spawn }):serve()
--
-- The client asks before it opens the window, and says that it was closed, which only it knows. It is taken at its word: more
-- than once for a window that it asked for it can't say it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RateLimit = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("RateLimit")) :: any

local Invites = {}
Invites.__index = Invites

-- A RemoteFunction. With "open" it answers the text for the window, or nil. "closed" has no answer.
Invites.REMOTE = "RodustryInvite"
-- How many seconds the place has for an answer.
Invites.PATIENCE = 3
-- How many letters Roblox takes.
Invites.MOST = 200
-- How often a player can have the place asked: a burst, and how often a second after it.
Invites.BURST, Invites.PER_SECOND = 5, 0.5

export type Host = {
	-- The place's: the text that a player's invite has, or nil for none. friend is the user id of whom it is for, or nil if the
	-- player has yet to choose. It may yield.
	launchData: ((player: Player, friend: number?) -> string?)?,
	-- Hears a player who has closed the window.
	closed: (player: Player) -> (),
	clock: () -> number,
	wait: (seconds: number) -> (),
	spawn: (run: () -> ()) -> (),
}

export type Invites = typeof(setmetatable({} :: { host: Host, limit: any, open: { [Player]: boolean } }, Invites))

function Invites.new(host: Host): Invites
	return setmetatable({
		host = host,
		limit = RateLimit.new(Invites.BURST, Invites.PER_SECOND),
		-- Who has a window.
		open = setmetatable({}, { __mode = "k" }) :: any,
	}, Invites)
end

-- Why a place's answer is no text for an invite, or nil if it is one.
local function problem(answer: any): string?
	if type(answer) ~= "string" then
		return `it is a {type(answer)}, not a text`
	end
	local letters = utf8.len(answer)
	if letters == nil then
		return "it isn't UTF-8"
	elseif letters > Invites.MOST then
		return `it has {letters} letters, and Roblox takes {Invites.MOST}`
	end
	return nil
end

-- What the place has for a player's window. Whatever goes wrong, the window opens, only without it.
local function ask(self: Invites, player: Player): string?
	local host = self.host
	local launchData = host.launchData
	if launchData == nil then
		return nil
	end
	local answered: { ok: boolean, answer: any }? = nil
	host.spawn(function()
		local ok, answer = pcall(launchData, player, nil)
		answered = { ok = ok, answer = answer }
	end)
	local till = host.clock() + Invites.PATIENCE
	while answered == nil and host.clock() < till do
		host.wait(0.05)
	end
	local why: string?
	if answered == nil then
		why = `there was no answer in {Invites.PATIENCE} seconds`
	elseif not answered.ok then
		why = tostring(answered.answer)
	elseif answered.answer == nil then
		return nil
	else
		why = problem(answered.answer)
		if why == nil then
			return answered.answer
		end
	end
	warn(`Rodustry: the place's launchData gave nothing for an invite of {player.Name}'s: {why}`)
	return nil
end

function Invites.take(self: Invites, player: Player, what: unknown): string?
	if what == "open" then
		if not self.limit:take(player, 1, self.host.clock()) then
			return nil
		end
		self.open[player] = true
		return ask(self, player)
	elseif what == "closed" and self.open[player] then
		self.open[player] = nil
		self.host.closed(player)
	end
	return nil
end

function Invites.serve(self: Invites)
	local remote = Instance.new("RemoteFunction")
	remote.Name = Invites.REMOTE
	remote.OnServerInvoke = function(player: Player, what: unknown): string?
		return self:take(player, what)
	end
	remote.Parent = ReplicatedStorage
end

return Invites
