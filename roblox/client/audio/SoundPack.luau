--!strict
-- Rodustry: original file (GPL-3.0).
-- Which sounds there are, as Assets is for sprites: whoever owns the place uploads sounds and names each by the file it
-- stands for, without its ending: "sounds/block/click", "music/game1" (SoundData has them all). The port ships none of
-- upstream's (LICENSES.md), and one that isn't in the pack is silent.
--
--   local pack = SoundPack.new({ ["sounds/block/click"] = { sound = "rbxassetid://...", seconds = 0.1 } })
--   HostFiles.new(kept, pack:files(resource, has))     the game's files, with a reference for each sound
local core = game:GetService("ReplicatedStorage"):WaitForChild("Rodustry"):WaitForChild("core")
local SoundData = require(core:WaitForChild("gen"):WaitForChild("SoundData")) :: any
local SoundEngine = require(
	game:GetService("ReplicatedStorage"):WaitForChild("Rodustry"):WaitForChild("view"):WaitForChild("SoundEngine")
) :: any

local SoundPack = {}
SoundPack.__index = SoundPack

export type Entry = {
	-- "rbxassetid://..." or any other content id.
	sound: string,
	-- How long it is.
	seconds: number,
}

export type SoundPack = typeof(setmetatable({} :: { entries: { [string]: Entry } }, SoundPack))

function SoundPack.new(entries: { [string]: Entry }?): SoundPack
	return setmetatable({ entries = entries or {} }, SoundPack)
end

-- The files of a host, with those of the sounds: what gives one, and what says whether it is there.
function SoundPack.files(
	self: SoundPack,
	resource: ((path: string) -> buffer?)?,
	has: ((path: string) -> boolean)?
): ((path: string) -> buffer?, (path: string) -> boolean)
	local known: { [string]: boolean } = {}
	for _, list in { SoundData.sounds, SoundData.music } do
		for _, data in list do
			known[data.path] = true
		end
	end
	local function get(path: string): buffer?
		if known[path] then
			local entry = self.entries[(string.gsub(path, "%.%w+$", ""))]
			return if entry ~= nil then SoundEngine.reference(entry.sound, entry.seconds) else buffer.create(0)
		end
		return if resource ~= nil then resource(path) else nil
	end
	return get,
		function(path: string): boolean
			return known[path] or (if has ~= nil then has(path) else get(path) ~= nil)
		end
end

return SoundPack
