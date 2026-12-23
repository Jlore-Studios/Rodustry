--!strict
-- Rodustry: original file (GPL-3.0).
-- The client's end of the content packs (roblox/server/Packs): gets what there is for this player's world.
--
--   local packs = Packs.new(assets)      assets: render/Assets
--   packs:update()                       yields; at the start, and again whenever a world has loaded
--
-- packs.sounds has what they say of sounds, by name.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./render/Assets")

local Packs = {}
Packs.__index = Packs

export type Packs = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		sounds: { [string]: string },
		-- The key under which each pack was got.
		got: { [string]: string },
		busy: boolean,
	},
	Packs
))

function Packs.new(assets: Assets.Assets): Packs
	return setmetatable({ assets = assets, sounds = {}, got = {}, busy = false }, Packs)
end

-- Gets the packs that this machine doesn't have, or has for a world of other planets. Returns whether it has them all
-- now. What a world before had stays.
function Packs.update(self: Packs): boolean
	if self.busy then
		return false
	end
	self.busy = true
	local ok, all = pcall(function(): boolean
		local remote = ReplicatedStorage:WaitForChild("RodustryPacks") :: RemoteFunction
		local listed = remote:InvokeServer()
		if type(listed) ~= "table" then
			return false
		end
		local complete = true
		for _, one in listed do
			if self.got[one.name] ~= one.key then
				local pack = remote:InvokeServer(one.name)
				if pack == nil then
					complete = false
				else
					self.assets:add(pack.sprites)
					for name, sound in pack.sounds do
						self.sounds[name] = sound
					end
					self.got[one.name] = one.key
				end
			end
		end
		return complete
	end)
	self.busy = false
	return ok and all
end

return Packs
