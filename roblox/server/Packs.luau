--!strict
-- Rodustry: original file (GPL-3.0).
-- Content packs: the Roblox assets that show the game's content. They stay on the server, and each player's machine gets
-- those it asks for, but only what its world allows (ContentFilter): a place can hold a planet back, and nobody finds it
-- in what their machine was sent.
--
-- The demo place's packs are ModuleScripts in ServerStorage.RodustryPacks, a pack each, by its Name. Whoever uploads the
-- images writes them, so there are none in this repository. One returns:
--
--   {
--     planets = { "serpulo" },      who the pack is for: worlds that allow one of them. Every world's, if it is left out
--     sprites = { ["duo"] = { image = "rbxassetid://1", width = 32, height = 32 } },      client/render/Assets
--     sounds = { ["shoot"] = "rbxassetid://2" },
--   }
--
-- Models and other Instances are its children, and go into a folder of the player's PlayerGui, where no other player
-- gets them. A sprite or an Instance that shows content the world doesn't have is left out, whatever the pack says.
--
-- A world's own content packs (docs/API.md, "Content packs") have sprites too. They are listed as one pack, whose name is
-- WORLD, for as long as that world is on.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ContentFilter = require("./ContentFilter")
local RateLimit = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("RateLimit")) :: any

local Packs = {}
Packs.__index = Packs

-- A RemoteFunction: with no name, the packs there are for the player; with one, that pack.
Packs.REMOTE = "RodustryPacks"
-- The folder of the PlayerGui that holds packs' Instances, a folder each.
Packs.FOLDER = "RodustryPacks"
-- What the sprites of the world's own packs are listed as. No Instance of the place's has to have it as its name.
Packs.WORLD = ""
-- How often a player may ask: a burst, and how many more each second.
Packs.ASKS, Packs.ASKS_PER_SECOND = 40, 1

-- As client/render/Assets takes it: left and top are for a sprite on a page of many, and the page's size if it isn't 1024 a side.
export type Asset = {
	image: string,
	width: number,
	height: number,
	left: number?,
	top: number?,
	pageWidth: number?,
	pageHeight: number?,
}
export type Pack = {
	name: string,
	planets: { string }?,
	sprites: { [string]: Asset }?,
	sounds: { [string]: string }?,
	instances: { Instance }?,
}
-- key changes when the pack holds other things for the player than it did: in a world that allows other planets.
export type Listed = { name: string, key: string }
export type Sent = { sprites: { [string]: Asset }, sounds: { [string]: string }, instances: number }

-- The world that is on, by a key that no other has, and its packs: World.packs.
export type World = { key: string, packs: { { sprites: { [string]: Asset } } } }

export type Packs = typeof(setmetatable(
	{} :: {
		packs: { Pack },
		-- The planets, by name, whose content a player may have now; nil for all.
		planets: (player: Player) -> { string }?,
		clock: () -> number,
		world: (() -> World?)?,
		filter: ContentFilter.ContentFilter,
		asks: any,
	},
	Packs
))

-- The packs in a folder of ModuleScripts, by name. None, if there is no folder.
function Packs.read(folder: Instance?): { Pack }
	local packs: { Pack } = {}
	local scripts: { Instance } = if folder == nil then {} else folder:GetChildren()
	for _, script in scripts do
		if script:IsA("ModuleScript") then
			local pack = (require :: any)(script)
			table.insert(packs, {
				name = script.Name,
				planets = pack.planets,
				sprites = pack.sprites,
				sounds = pack.sounds,
				instances = script:GetChildren(),
			})
		end
	end
	table.sort(packs, function(a, b)
		return a.name < b.name
	end)
	return packs
end

-- The content has to be loaded: make the first world before.
function Packs.new(
	packs: { Pack },
	planets: (player: Player) -> { string }?,
	clock: () -> number,
	world: (() -> World?)?
): Packs
	return setmetatable({
		packs = packs,
		planets = planets,
		clock = clock,
		world = world,
		filter = ContentFilter.new(),
		asks = RateLimit.new(Packs.ASKS, Packs.ASKS_PER_SECOND),
	}, Packs)
end

local function isFor(pack: Pack, planets: { string }?): boolean
	if pack.planets == nil or planets == nil then
		return true
	end
	for _, planet in pack.planets do
		if table.find(planets, planet) ~= nil then
			return true
		end
	end
	return false
end

local function keyOf(planets: { string }?): string
	if planets == nil then
		return "*"
	end
	local sorted = table.clone(planets)
	table.sort(sorted)
	return table.concat(sorted, " ")
end

-- The sprites of the world's own packs, and the key of that world; nil if it has none.
local function ofWorld(self: Packs): ({ [string]: Asset }?, string)
	local world = if self.world ~= nil then self.world() else nil
	if world == nil then
		return nil, ""
	end
	local sprites: { [string]: Asset } = {}
	for _, pack in world.packs do
		for name, sprite in pack.sprites do
			sprites[name] = sprite
		end
	end
	return if next(sprites) ~= nil then sprites else nil, world.key
end

function Packs.list(self: Packs, player: Player): { Listed }
	local planets = self.planets(player)
	local listed: { Listed } = {}
	for _, pack in self.packs do
		if isFor(pack, planets) then
			table.insert(listed, { name = pack.name, key = keyOf(planets) })
		end
	end
	local sprites, key = ofWorld(self)
	if sprites ~= nil then
		table.insert(listed, { name = Packs.WORLD, key = key })
	end
	return listed
end

-- Puts a pack's Instances where this player alone gets them, in place of those they had of it. Returns how many.
local function give(self: Packs, player: Player, pack: Pack, planets: { string }?): number
	local instances: { Instance } = pack.instances or {}
	local gui = player:FindFirstChild("PlayerGui")
	if #instances == 0 or gui == nil then
		return 0
	end
	local all = gui:FindFirstChild(Packs.FOLDER)
	if all == nil then
		local made = Instance.new("Folder")
		made.Name = Packs.FOLDER
		made.Parent = gui
		all = made
	end
	local parent = all :: Instance
	local old = parent:FindFirstChild(pack.name)
	if old ~= nil then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = pack.name
	local count = 0
	for _, instance in instances do
		if self.filter:allows(instance.Name, planets) then
			instance:Clone().Parent = folder
			count += 1
		end
	end
	folder.Parent = parent
	return count
end

-- What a player gets of a pack; nil if there is no such pack for them. How many Instances it has says when all of them
-- have arrived.
function Packs.get(self: Packs, player: Player, name: string): Sent?
	if name == Packs.WORLD then
		local sprites = ofWorld(self)
		return if sprites ~= nil then { sprites = sprites, sounds = {}, instances = 0 } else nil
	end
	local planets = self.planets(player)
	for _, pack in self.packs do
		if pack.name == name and isFor(pack, planets) then
			local sprites: { [string]: Asset } = {}
			for sprite, asset in pack.sprites or {} :: { [string]: Asset } do
				if self.filter:allows(sprite, planets) then
					sprites[sprite] = asset
				end
			end
			return { sprites = sprites, sounds = pack.sounds or {}, instances = give(self, player, pack, planets) }
		end
	end
	return nil
end

function Packs.serve(self: Packs)
	local remote = Instance.new("RemoteFunction")
	remote.Name = Packs.REMOTE
	remote.OnServerInvoke = function(player: Player, name: unknown): any
		if not self.asks:take(player.UserId, 1, self.clock()) then
			return nil
		elseif name == nil then
			return self:list(player)
		end
		return if type(name) == "string" then self:get(player, name) else nil
	end
	remote.Parent = ReplicatedStorage
end

return Packs
