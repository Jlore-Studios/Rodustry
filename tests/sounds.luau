--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs: which of upstream's sounds (or music) one is, and what a run plays.
local Musics = require("../src/core/gen/Musics")
local Sound = require("../src/core/arc/audio/Sound")
local Sounds = require("../src/core/gen/Sounds")

local sounds = {}

-- A sound's name: its field in Sounds, or in Musics, or "?". Every sound that isn't loaded is alike but for that, so a
-- spec compares names. A RandomSound's is its sounds' names, by "|".
function sounds.name(sound: any): string
	if type(sound) == "table" and sound.sounds ~= nil then
		local names: { string } = {}
		for _, one in sound.sounds do
			table.insert(names, sounds.name(one))
		end
		return table.concat(names, "|")
	end
	for _, module: any in { Sounds, Musics } do
		for name, value in module do
			if type(value) == "table" and rawequal(value, sound) then
				return name
			end
		end
	end
	return "?"
end

export type Heard = { string | number }

-- What run plays, in order: { name, x, y, pitch, volume } of a sound at a place, { name, "play", volume, pitch } of one
-- anywhere, and { name, "loop", x, y, volume } of what Vars.control's sound control loops. An error in run is raised.
function sounds.heard(run: () -> ()): { Heard }
	local out: { Heard } = {}
	local Vars: any = require("../src/core/Vars")
	local at, play, control = Sound.at, Sound.play, Vars.control
	Sound.at = function(self: any, a: any, b: number?, c: number?, d: number?): number
		if type(a) ~= "number" then
			table.insert(out, { sounds.name(self), a:getX(), a:getY(), b or 1, c or 1 })
		else
			table.insert(out, { sounds.name(self), a, b :: number, c or 1, d or 1 })
		end
		return -1
	end
	Sound.play = function(self: any, volume: number?, pitch: number?): number
		table.insert(out, { sounds.name(self), "play", volume or 1, pitch or 1 })
		return -1
	end
	Vars.control = {
		sound = {
			loop = function(_: any, sound: any, pos: any, volume: number?)
				if volume == nil then
					table.insert(out, { sounds.name(sound), "loop", pos })
				else
					table.insert(out, { sounds.name(sound), "loop", pos:getX(), pos:getY(), volume })
				end
			end,
			addAmbientSource = function(_: any, source: any)
				table.insert(out, { sounds.name(source:getAmbientSound()), "ambient" })
			end,
		},
	}
	local ok, err = pcall(run)
	Sound.at, Sound.play, Vars.control = at, play, control
	if not ok then
		error(err, 0)
	end
	return out
end

return sounds
