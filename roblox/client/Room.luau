--!strict
-- Rodustry: original file (GPL-3.0).
-- How many schematics a place lets this player keep (Server.start's mostSchematics), for the game's own screens
-- (core/game/Schematics' room): what goes past it is stopped before anything is made or changed.
--
--   Schematics.room = Room.new(most, { count = ..., more = Kept.more, spawn = task.spawn, post = ..., full = Notices.full })
--   room:set(most)          the server says another number
--   room:want(1, go)        runs go if there is room for one more, or for 0 if one may change; if not, the player reads why
--
-- The server has the last word (roblox/server/Kept). When there is no room by what it said last, it is asked first, for the
-- player may have been given more. The game goes on meanwhile.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KeptFiles = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("KeptFiles")) :: any

local Room = {}
Room.__index = Room

export type Most = number | false | nil

export type Host = {
	-- How many schematics the player keeps now.
	count: () -> number,
	-- Asks the server how many they may, who want so many more. Yields, and may fail.
	more: (adds: number) -> Most,
	spawn: (run: () -> ()) -> (),
	-- Runs something in the game's next frame.
	post: (run: () -> ()) -> (),
	-- Tells the player that there is no room.
	full: (count: number, most: number) -> (),
}

export type Room = typeof(setmetatable({} :: { most: Most, host: Host, asking: boolean }, Room))

function Room.new(most: Most, host: Host): Room
	return setmetatable({ most = most, host = host, asking = false }, Room)
end

function Room.set(self: Room, most: Most)
	self.most = most
end

function Room.count(self: Room): number
	return self.host.count()
end

-- How many they may keep; nil if that has no limit, or the place has yet to say.
function Room.limit(self: Room): number?
	return if self.most == false then nil else self.most :: number?
end

-- otherwise runs in place of go, just before the player is told. While the server is asked, another wish is none.
function Room.want(self: Room, adds: number, go: () -> (), otherwise: (() -> ())?)
	local host = self.host
	if KeptFiles.fits(self.most, host.count(), adds) then
		go()
		return
	elseif self.asking then
		return
	end
	self.asking = true
	host.spawn(function()
		local ok, most: any = pcall(host.more, adds)
		host.post(function()
			self.asking = false
			if ok then
				self.most = most
			end
			local limit, count = self:limit(), host.count()
			if limit == nil or KeptFiles.fits(limit, count, adds) then
				go()
				return
			end
			if otherwise ~= nil then
				otherwise()
			end
			host.full(count, limit)
		end)
	end)
end

return Room
