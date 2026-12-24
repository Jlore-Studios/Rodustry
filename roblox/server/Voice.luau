--!strict
-- Rodustry: original file (GPL-3.0).
-- Players who talk with each other, as the place's option `voice` has it. Roblox's own way lets players be heard from their
-- characters, and there are none here. So each player's microphone goes to everybody's speakers, equally loud wherever they are, and
-- the server says who may hear it.
--
--   Voice.new(who, players)      who: "everyone", or "team" for those who play for the same one. players: who is in the world
--   voice:update()               who hears whom, as it is now
--
-- Whether two may talk at all, by their age and their settings, is Roblox's to say: it gives no sound of a microphone to others.
local Players = game:GetService("Players")

local Voice = {}
Voice.__index = Voice

Voice.WHO = table.freeze({ "everyone", "team" })
-- Seconds between two updates.
Voice.PAUSE = 1

type Info = { player: Player, team: string }
-- A player's microphone, and who may hear it, as it was last said.
type Seat = { device: any, said: string? }

export type Voice = typeof(setmetatable(
	{} :: { who: string, players: () -> { Info }, seats: { [Player]: Seat }, speakers: any },
	Voice
))

function Voice.new(who: string, players: () -> { Info }): Voice
	local service = game:GetService("VoiceChatService") :: any
	if service.UseAudioApi ~= Enum.AudioApiRollout.Enabled or service.EnableDefaultVoice then
		warn(
			"Rodustry: for the option voice, set VoiceChatService's UseAudioApi to Enabled and its EnableDefaultVoice to false in Studio"
		)
	end
	local speakers = Instance.new("AudioDeviceOutput")
	speakers.Name = "RodustryVoice"
	speakers.Parent = game:GetService("SoundService")
	return setmetatable({ who = who, players = players, seats = {}, speakers = speakers }, Voice)
end

-- Never the player themselves. Nobody, for one who isn't in the world and would talk to their team.
local function access(self: Voice, player: Player, teams: { [Player]: string }): (any, { number })
	if self.who == "everyone" then
		return Enum.AccessModifierType.Deny, { player.UserId }
	end
	local hear: { number } = {}
	for other, team in teams do
		if other ~= player and team == teams[player] then
			table.insert(hear, other.UserId)
		end
	end
	table.sort(hear)
	return Enum.AccessModifierType.Allow, hear
end

function Voice.update(self: Voice)
	local teams: { [Player]: string } = {}
	if self.who == "team" then
		for _, info in self.players() do
			teams[info.player] = info.team
		end
	end
	local here = {}
	for _, player in Players:GetPlayers() do
		here[player] = true
		local seat = self.seats[player]
		local isNew = seat == nil
		if seat == nil then
			local device = Instance.new("AudioDeviceInput") :: any
			device.Player = player
			seat = { device = device }
			self.seats[player] = seat
		end
		local kind, ids = access(self, player, teams)
		local said = table.concat(ids, " ")
		if seat.said ~= said then
			seat.said = said
			seat.device.AccessType = kind
			seat.device:SetUserIdAccessList(ids)
		end
		-- Heard only once it is settled by whom.
		if isNew then
			local wire = Instance.new("Wire")
			wire.SourceInstance, wire.TargetInstance = seat.device, self.speakers
			wire.Parent = seat.device
			seat.device.Parent = player
		end
	end
	for player in self.seats do
		if not here[player] then
			self.seats[player] = nil
		end
	end
end

return Voice
