--!strict
-- Rodustry: original file (GPL-3.0).
-- The people behind the players of a server's world, for the list of players: whether one is the player's friend on Roblox,
-- the picture that Roblox has of them, and Roblox's own window that asks them to be friends.
--
--   Friends.new(assets):known(user)      for PlayerListFragment.knownOf
--
-- The server says on each Player by which name its world has them (Remotes.NAME). Roblox is asked once for each, when the list
-- first shows them, and tells of who is made a friend later.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local arc = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc")
local graphics = arc:WaitForChild("graphics")
local Texture = require(graphics:WaitForChild("Texture")) :: any
local TextureRegion = require(graphics:WaitForChild("g2d"):WaitForChild("TextureRegion")) :: any
local TextureRegionDrawable =
	require(arc:WaitForChild("scene"):WaitForChild("style"):WaitForChild("TextureRegionDrawable")) :: any
local Remotes = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Remotes")) :: any

local Friends = {}
Friends.__index = Friends

-- One of the sizes that Roblox has these pictures in: a list's row shows it at some 40 of a screen's points.
Friends.PIXELS = 100

type Known = {
	friend: boolean,
	picture: any?,
	befriend: (() -> ())?,
}

type Person = {
	picture: any,
	name: string,
	-- Whether they are a friend. nil until Roblox has said it.
	friend: boolean?,
	befriend: () -> (),
}

export type Friends = typeof(setmetatable(
	{} :: {
		-- render/Assets.
		assets: any,
		people: { [Player]: Person },
		listens: boolean,
	},
	Friends
))

function Friends.new(assets: any): Friends
	return setmetatable({ assets = assets, people = {}, listens = false }, Friends)
end

-- What Roblox tells of: who becomes a friend or is one no more, in any window of its own.
local function listen(self: Friends)
	if self.listens then
		return
	end
	self.listens = true
	Players.PlayerRemoving:Connect(function(player: Player)
		local person = self.people[player]
		if person ~= nil then
			self.people[player] = nil
			self.assets.assets[person.name] = nil
		end
	end)
	for name, friend in { PlayerFriendedEvent = true, PlayerUnfriendedEvent = false } :: { [string]: boolean } do
		task.spawn(function()
			local ok, event = pcall(StarterGui.GetCore, StarterGui, name)
			if ok and event ~= nil then
				event.Event:Connect(function(player: Player)
					local person = self.people[player]
					if person ~= nil then
						person.friend = friend
					end
				end)
			end
		end)
	end
end

local function personOf(self: Friends, player: Player): Person
	local known = self.people[player]
	if known ~= nil then
		return known
	end
	listen(self)
	local size = Friends.PIXELS
	local name = `person/{player.UserId}`
	-- Nothing has looked for it yet, so nothing has to look again (Assets.add).
	self.assets.assets[name] = {
		image = `rbxthumb://type=AvatarHeadShot&id={player.UserId}&w={size}&h={size}`,
		width = size,
		height = size,
	}
	local person: Person = {
		picture = TextureRegionDrawable.new(TextureRegion.new(Texture.new(name, size, size))),
		name = name,
		friend = nil,
		befriend = function()
			local ok, why = pcall(StarterGui.SetCore, StarterGui, "PromptSendFriendRequest", player)
			if not ok then
				warn(`Rodustry: Roblox's window for friends didn't open: {why}`)
			end
		end,
	}
	self.people[player] = person
	if player ~= Players.LocalPlayer then
		task.spawn(function()
			local ok, friend: any = pcall(Players.LocalPlayer.IsFriendsWithAsync, Players.LocalPlayer, player.UserId)
			if person.friend == nil then
				person.friend = (ok and friend == true) :: boolean
			end
		end)
	end
	return person
end

-- What there is to know of a player of the world's, or nil: a world of the player's own has nobody else.
function Friends.known(self: Friends, user: any): Known?
	for _, player in Players:GetPlayers() do
		if player:GetAttribute(Remotes.NAME) == user.name then
			local person = personOf(self, player)
			return {
				friend = person.friend == true,
				picture = person.picture,
				befriend = if person.friend == false then person.befriend else nil,
			}
		end
	end
	return nil
end

return Friends
