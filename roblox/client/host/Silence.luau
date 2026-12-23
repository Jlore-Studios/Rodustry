--!strict
-- Rodustry: original file (GPL-3.0).
-- A sound engine without sounds, for Arc's audio (Soloud's header lists what one does): filters and buses are there to be
-- set, no voice plays, and there is nothing to load. It stands until the place has sounds of its own, since the port ships
-- none of upstream's (LICENSES.md).
--
--   Silence.use()     before the game makes its SoundControl
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local arc = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc")
local Soloud = require(arc:WaitForChild("audio"):WaitForChild("Soloud")) :: any

local Silence = {}

local FALSE = { "idGetPause", "idGetLooping", "idValid" }
local ZERO = {
	"backendId",
	"backendChannels",
	"backendSamplerate",
	"backendBufferSize",
	"version",
	"activeVoiceCount",
	"idGetVolume",
	"idPosition",
	"streamLength",
	"wavLength",
	"sourceCount",
}
-- A sound can't be told from a voice that plays: 0 is neither.
local PLAYS = { "sourcePlay", "sourcePlayBus" }
local HANDLES = {
	"busNew",
	"filterBiquad",
	"filterEcho",
	"filterLofi",
	"filterFlanger",
	"filterBassBoost",
	"filterWaveShaper",
	"filterRobotize",
	"filterFreeverb",
}
-- These stay errors.
local LOADS = { "wavLoadBytes", "wavLoadFile", "streamLoadBytes", "streamLoadFile" }

function Silence.use()
	local handles = 0
	for name in table.clone(Soloud) :: { [string]: any } do
		if table.find(LOADS, name) ~= nil then
			continue
		elseif table.find(HANDLES, name) ~= nil then
			Soloud[name] = function(): number
				handles += 1
				return handles
			end
		else
			Soloud[name] = function() end
		end
	end
	for _, name in FALSE do
		Soloud[name] = function(): boolean
			return false
		end
	end
	for _, names in { ZERO, PLAYS } do
		for _, name in names do
			Soloud[name] = function(): number
				return 0
			end
		end
	end
	Soloud.backendString = function(): string
		return "none"
	end
end

return Silence
