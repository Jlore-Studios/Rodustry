--!strict
-- Rodustry: original file (GPL-3.0).
-- The music that roblox/first begins, before any of the game is there, and how loud the player has it.
--
--   First.told(files)           what the server has kept of the player's files is here: it is as loud as they say, or gone
--   First.into(settings)        the game's settings are loaded: without a file of theirs the music is as loud as in the place they come from
--   First.level(volume)         how far it has faded in, from 0 to 1, for a player who has the music that loud. 0 if there is none
--   First.take(name)            the Sound, if it plays what Speakers calls that: it is the caller's from here on, and goes on as it is
--   First.over()                without it
--   First.remember(volume)      each frame: the next place of this experience that they come to begins as loud
local SoundService = game:GetService("SoundService")
local TeleportService = game:GetService("TeleportService")

local First = {}

-- The Sound's name in SoundService, its attributes for how loud it is to be and for what it plays, and the one that ends its fade (roblox/first).
First.NAME, First.VOLUME, First.PLAYS, First.TAKEN = "RodustryMusic", "Volume", "Plays", "Taken"
-- Roblox's teleport setting for how loud they have the music, from 0 to 1.
First.SETTING = "RodustryMusic"
First.SETTINGS = "settings.bin"

local remembered: number? = nil
-- Whether the player's own file has said it.
local known = false

function First.find(): Sound?
	return SoundService:FindFirstChild(First.NAME) :: Sound?
end

-- What is after a value of each type in upstream's settings (arc/Settings).
local SKIPS: { [number]: string } = { [0] = "b", [1] = ">i4", [2] = ">i8", [3] = ">f", [4] = ">s2", [5] = ">s4" }

-- The setting musicvol of a settings file, from 0 to 1. Nil if there is none or it can't be read. The game's own reader isn't there so early.
function First.volumeIn(file: buffer?): number?
	if file == nil then
		return nil
	end
	local ok, volume = pcall(function(): number
		local text = buffer.tostring(file)
		local count, at = string.unpack(">i4", text)
		for _ = 1, count do
			local key, kind, value
			key, kind, at = string.unpack(">s2b", text, at)
			value, at = string.unpack(SKIPS[kind], text, at)
			if key == "musicvol" and type(value) == "number" then
				return math.clamp(value / 100, 0, 1)
			end
		end
		return 1
	end)
	return if ok then volume else nil
end

function First.remember(volume: number)
	if volume ~= remembered then
		remembered = volume
		-- The player's files come by this way too, and are more than the music.
		pcall(function()
			TeleportService:SetTeleportSetting(First.SETTING, volume)
		end)
	end
end

function First.over()
	local sound = First.find()
	if sound ~= nil then
		sound:Destroy()
	end
end

function First.told(files: { [string]: buffer })
	local volume = First.volumeIn(files[First.SETTINGS])
	if volume == nil then
		-- Nothing new is known, be it that they have no file or that it didn't arrive.
		return
	end
	known = true
	-- It may not have begun yet.
	First.remember(volume)
	local sound = First.find()
	if volume == 0 then
		First.over()
	elseif sound ~= nil then
		sound:SetAttribute(First.VOLUME, volume)
	end
end

function First.into(settings: any)
	if known or settings:has("musicvol") then
		return
	end
	local ok, volume = pcall(function(): any
		return TeleportService:GetTeleportSetting(First.SETTING)
	end)
	if ok and type(volume) == "number" then
		settings:put("musicvol", math.round(math.clamp(volume, 0, 1) * 100))
	end
end

function First.level(volume: number): number
	local sound = First.find()
	return if sound ~= nil and volume > 0 then math.clamp(sound.Volume / volume, 0, 1) else 0
end

function First.take(name: string): Sound?
	local sound = First.find()
	if sound == nil or sound:GetAttribute(First.PLAYS) ~= name then
		return nil
	end
	sound:SetAttribute(First.TAKEN, true)
	sound.Name = "Sound"
	return sound
end

return First
