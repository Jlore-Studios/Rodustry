--!strict
-- Rodustry: original file (GPL-3.0).
-- The client's end of the content packs (roblox/server/Packs): gets what there is for this player's world.
--
--   local packs = Packs.new(assets)      assets: render/Assets
--   packs:update()                       yields; gets what there is now
--   packs:follow(wait)                   the same, until it has them: at the start, and whenever a world has loaded
--
-- packs.sounds has what they say of sounds, by name. What a world's own content packs bring is in the game's atlas too, for
-- as long as the player is in that world.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require("./render/Assets")
local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local Core = require(rodustry:WaitForChild("core"):WaitForChild("arc"):WaitForChild("Core")) :: any
local PackSprites = require(rodustry:WaitForChild("view"):WaitForChild("PackSprites")) :: any
local Vars = require(rodustry:WaitForChild("core"):WaitForChild("Vars")) :: any

local Packs = {}
Packs.__index = Packs

-- What the server lists the sprites of its world's packs as.
local WORLD = ""
-- How often follow() tries, and how long it waits before it does again, in seconds.
local TRIES, AGAIN = 10, 2

export type Packs = typeof(setmetatable(
	{} :: {
		assets: Assets.Assets,
		sounds: { [string]: string },
		-- The key under which each pack was got.
		got: { [string]: string },
		busy: boolean,
		-- The key of the world whose sprites are in the atlas, and what takes them out.
		world: string?,
		drop: (() -> ())?,
		-- Counts what follow() was asked, so that the last one goes on alone.
		asked: number,
	},
	Packs
))

function Packs.new(assets: Assets.Assets): Packs
	return setmetatable(
		{ assets = assets, sounds = {}, got = {}, busy = false, asked = 0, world = nil, drop = nil },
		Packs
	)
end

-- Has the sprites of the server's world in the atlas, or none if this is no world of the server's. Returns whether that is
-- so now.
local function ofWorld(self: Packs, remote: RemoteFunction, key: string?): boolean
	local wanted = if Vars.net ~= nil and Vars.net:client() then key else nil
	if self.world == wanted then
		return true
	elseif self.drop ~= nil then
		self.drop()
	end
	self.world, self.drop = nil, nil
	if wanted == nil then
		return true
	end
	local pack = remote:InvokeServer(WORLD)
	if pack == nil or Core.atlas == nil then
		return false
	end
	self.assets:add(pack.sprites)
	local undo = PackSprites.add(Core.atlas, pack.sprites)
	self.world = wanted
	self.drop = function()
		undo()
		self.assets:remove(pack.sprites)
	end
	return true
end

-- Gets the packs that this machine doesn't have, or has for a world of other planets. Returns whether it has them all
-- now. What the place's packs had for a world before stays.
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
		local world: string? = nil
		for _, one in listed do
			if one.name == WORLD then
				world = one.key
			elseif self.got[one.name] ~= one.key then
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
		return ofWorld(self, remote, world) and complete
	end)
	self.busy = false
	return ok and all
end

-- Gets them, and tries again for a while if it can't: the server is asked too much, or a world has begun while the last
-- one's packs were still on their way.
function Packs.follow(self: Packs, wait: (seconds: number) -> ())
	self.asked += 1
	local asked = self.asked
	for try = 1, TRIES do
		if self:update() or self.asked ~= asked or try == TRIES then
			return
		end
		wait(AGAIN)
		if self.asked ~= asked then
			return
		end
	end
end

return Packs
