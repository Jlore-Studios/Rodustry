--!strict
-- Rodustry: original file (GPL-3.0).
-- The music of the game's loading screen. Upstream loads in silence, but on Roblox that takes a player's first seconds in the place. What
-- roblox/first has begun before it goes on, as loud as it is.
--
--   local opening = Opening.new()
--   opening:update(seconds)      each frame of the loading screen: the track begins as soon as it is known, and fades in once it is heard
--   opening.heard()              the host's: called in each frame once it is heard, until it returns true. What else is to load comes after it
--   opening:into(sound)          the game is there: its SoundControl goes on with the track, or fades it out for the world's own
--
-- It is the main menu's track, so that the menu goes on with it. If the place hasn't that one, or Roblox doesn't give it, it is the one of a launch.
-- It is as loud as the player's setting for music, and at 0 nothing is even loaded.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local Music = require(core:WaitForChild("arc"):WaitForChild("audio"):WaitForChild("Music")) :: any

local First = require("./First")

local Opening = {}
Opening.__index = Opening

Opening.TRACKS = table.freeze({ "menu", "launch" })
-- Seconds that the track takes to fade in, as SoundControl's do, and after how many one that still isn't heard makes way for the next.
Opening.FADES, Opening.PATIENCE = 2, 10
-- What a frame counts at most: while the game loads one can take long.
local LONGEST = 0.25

export type Opening = typeof(setmetatable(
	{} :: {
		-- Which of the tracks it is, and the Music once that plays.
		at: number,
		music: any?,
		fade: number,
		awaited: number,
		heard: (() -> boolean)?,
	},
	Opening
))

function Opening.new(): Opening
	return setmetatable(
		{ at = 1, music = nil :: any?, fade = 0, awaited = 0, heard = nil :: (() -> boolean)? },
		Opening
	)
end

local function following(self: Opening)
	if self.music ~= nil then
		self.music:stop()
	end
	self.at += 1
	self.music, self.fade, self.awaited = nil, 0, 0
end

function Opening.update(self: Opening, seconds: number)
	-- The settings' defaults come with the interface: this is that of SettingsMenuDialog.
	local volume = Core.settings:getInt("musicvol", 100) / 100
	local name = Opening.TRACKS[self.at]
	if volume <= 0 or name == nil then
		First.over()
		return
	end
	if self.music == nil then
		-- The file is read a little after there is a Music for it (Launcher).
		local music = Core.assets:getOrNull(`music/{name}.ogg`, Music)
		if music ~= nil and music:valid() then
			self.music = music
			music:setLooping(true)
			if self.at == 1 then
				self.fade = First.level(volume)
			else
				First.over()
			end
			music:setVolume(self.fade * volume)
			music:play()
		end
	elseif not self.music:isPlaying() then
		following(self)
		return
	elseif self.music:getPosition() > 0 then
		self.fade = math.min(self.fade + math.min(seconds, LONGEST) / Opening.FADES, 1)
		self.music:setVolume(self.fade * volume)
		if self.heard ~= nil and self.heard() then
			self.heard = nil
		end
		return
	end
	self.awaited += seconds
	if self.awaited > Opening.PATIENCE then
		following(self)
	end
end

function Opening.into(self: Opening, sound: any)
	if self.music ~= nil and self.music:isPlaying() then
		sound:goesOnWith(self.music, self.fade)
	end
	-- If nothing took it over.
	First.over()
end

return Opening
