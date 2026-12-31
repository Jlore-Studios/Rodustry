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
--   }
--
-- What can't be in one is an error as the server starts (check, checkFolder), and so is what can't be in a world's own (checkWorld):
-- a player's machine only shows nothing for it. The game's sounds aren't in a pack: they are the module RodustrySounds.
--
-- Models and other Instances are its children, and go into a folder of the player's PlayerGui, where no other player
-- gets them. A sprite or an Instance that shows content the world doesn't have is left out, whatever the pack says.
--
-- A world's own content packs (docs/API.md, "Content packs") have sprites too. They are listed as one pack, whose name is
-- WORLD, for as long as that world is on. The sprites aren't in its file, so a world that goes on from a save has none. The place
-- can give them itself, in any pack of its own, by the name in the game ("dp-tin"): they are listed in WORLD too, wherever the
-- world has content of its own.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ContentFilter = require("./ContentFilter")
local SpriteData =
	require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("view"):WaitForChild("SpriteData")) :: any
local RateLimit = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("RateLimit")) :: any

local Packs = {}
Packs.__index = Packs

-- A RemoteFunction: with no name, the packs there are for the player; with one, that pack.
Packs.REMOTE = "RodustryPacks"
-- The folder of the PlayerGui that holds packs' Instances, a folder each.
Packs.FOLDER = "RodustryPacks"
-- What the sprites of the world's own packs are listed as. No Instance of the place's has to have it as its name.
Packs.WORLD = ""
-- What the names of a world's own content begin with (src/api/Packs), and so its sprites'.
Packs.PREFIX = "dp-"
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

-- The world that is on, by a key that no other has, and its packs: World.packs. own is whether it has content of its own, which a
-- save or a map's file may have brought, without packs.
export type World = { key: string, packs: { { sprites: { [string]: Asset } } }, own: boolean? }

-- What a pack and a sprite of one can have, and as what.
local FIELDS: { [string]: string } = { name = "string", planets = "table", sprites = "table", instances = "table" }
local SPRITE: { [string]: string } = {
	image = "string",
	width = "number",
	height = "number",
	left = "number",
	top = "number",
	pageWidth = "number",
	pageHeight = "number",
}
-- The planets that have content of their own.
local PLANETS = { "serpulo", "erekir" }
-- A page's sides, if a sprite doesn't say them: client/render/Assets' PAGE.
local PAGE = 1024
-- How much of what the game says of a content pack an error has: so many mistakes, and so many letters of each.
local MOST_WRONG, MOST_LETTERS = 10, 300

local KINDS: { [string]: string } = { string = "a text", number = "a number", table = "a table" }

local function refuse(problem: string): never
	error(`Rodustry: {problem}`, 0)
end

-- What a field is, for whoever reads that it can't be.
local function told(value: any): string
	return if type(value) == "string" then `"{value}"` else tostring(value)
end

-- That a table has these fields only, each of its type.
local function checkFields(what: string, value: any, fields: { [string]: string })
	for key, inner in value do
		local kind = fields[key]
		if kind == nil then
			refuse(`{what} has no "{tostring(key)}"`)
		elseif type(inner) ~= kind then
			refuse(`{what}: "{key}" is {KINDS[kind]}, not {if type(inner) == "table" then "a table" else told(inner)}`)
		end
	end
end

-- That a table is a list.
local function checkList(what: string, value: { any })
	local count = 0
	for _ in value :: any do
		count += 1
	end
	if count ~= #value then
		refuse(`{what} is a list`)
	end
end

-- That Roblox can show an image: a text that names one of its own. Anything else is nothing there, without a word.
local function checkImage(what: string, image: string)
	local id = string.match(image, "^rbxassetid://(.*)$")
	local can = if id ~= nil
		then string.find(id, "^%d+$") ~= nil
		else string.find(image, "^rbx%a*://.") ~= nil
			or string.find(image, "^https?://[%w%.]*%f[%w]roblox%.com/") ~= nil
	if not can then
		refuse(`{what}: its image is an asset of Roblox's, such as "rbxassetid://123", not "{image}"`)
	end
end

local function checkSprite(what: string, sprite: any)
	if type(sprite) ~= "table" then
		refuse(`{what} is a table with image, width and height, not {told(sprite)}`)
	end
	checkFields(what, sprite, SPRITE)
	for _, field in { "image", "width", "height" } do
		if sprite[field] == nil then
			refuse(`{what} has no {field}`)
		end
	end
	checkImage(what, sprite.image)
	for _, field in { "width", "height", "pageWidth", "pageHeight" } do
		local side = sprite[field]
		if side ~= nil and not (side >= 1 and side % 1 == 0) then
			refuse(`{what}: its {field} is a whole number of pixels from 1, not {side}`)
		end
	end
	if (sprite.left == nil) ~= (sprite.top == nil) then
		refuse(`{what} is on a page, so it has both left and top`)
	elseif sprite.left == nil then
		if sprite.pageWidth ~= nil or sprite.pageHeight ~= nil then
			refuse(`{what} has the size of a page, so it has left and top too: where on it the sprite is`)
		end
		return
	end
	-- Its corner can be outside, for a page has only what the game shows of a sprite. But not all of it.
	for _, way in
		{
			{ at = "left", size = "width", page = "pageWidth" },
			{ at = "top", size = "height", page = "pageHeight" },
		}
	do
		local at, page = sprite[way.at], sprite[way.page]
		if at % 1 ~= 0 then
			refuse(`{what}: its {way.at} is a whole number of pixels, not {at}`)
		elseif at >= (page or PAGE) or at + sprite[way.size] <= 0 then
			local says = if page == nil then `, which is {PAGE} pixels if {way.page} doesn't say another` else ""
			refuse(`{what}: its {way.at}, {at}, is outside of the page{says}`)
		end
	end
end

-- The names of the game's sprites.
local function spriteNames(): { [string]: boolean }
	local names: { [string]: boolean } = {}
	for line in string.gmatch(SpriteData.sprites, "[^\n]+") do
		-- What is before one says which of upstream's pages it is on (view/Sprites).
		names[string.match(line, "^[@$]?(%S+)") :: string] = true
	end
	return names
end

-- Whether a sprite is one of a world's own content.
local function isOwn(sprite: string): boolean
	return string.sub(sprite, 1, #Packs.PREFIX) == Packs.PREFIX
end

-- Whether the game shows an image of this name: one of its sprites, one of content that the world brings, a skin's for one of those
-- ("duo@gold"), or a picture or a cursor of the client's, which have the names of files.
local function isShown(names: { [string]: boolean }, name: string): boolean
	local of = string.match(name, "^(.+)@.") or name
	return names[of] or isOwn(of) or string.find(of, "[/.]") ~= nil
end

-- What a place gives as `packs`. Errors, naming the pack and what of it, if anything in there can't be.
function Packs.check(packs: { Pack })
	checkList(`the option "packs"`, packs)
	local taken: { [string]: boolean } = {}
	local names: { [string]: boolean }? = nil
	for i, pack: any in packs do
		if type(pack) == "string" then
			refuse(`pack {i} is a table, not a text: a content pack's JSON is for the "packs" of what rounds returns`)
		elseif type(pack) ~= "table" then
			refuse(`pack {i} is a table, not {told(pack)}`)
		elseif type(pack.name) ~= "string" or pack.name == "" or utf8.len(pack.name) == nil then
			refuse(`pack {i} has a name, a text`)
		end
		local what = `the pack "{pack.name}"`
		if taken[pack.name] then
			refuse(`two packs have the name "{pack.name}"`)
		end
		taken[pack.name] = true
		if pack.sounds ~= nil then
			refuse(`{what} has no "sounds": the game's are in the module RodustrySounds, which tools/sounds makes`)
		end
		checkFields(what, pack, FIELDS)
		if pack.planets ~= nil then
			checkList(`{what}: its planets`, pack.planets)
			if #pack.planets == 0 then
				refuse(`{what}: its planets are one or more, or left out for all`)
			end
			for _, planet in pack.planets do
				if table.find(PLANETS, planet) == nil then
					refuse(`{what}: its planets are "{table.concat(PLANETS, '" and "')}", and not {told(planet)}`)
				end
			end
		end
		for name, sprite in pack.sprites or {} do
			if type(name) ~= "string" then
				refuse(`{what}: its sprites are by name, not a list`)
			end
			local known = names or spriteNames()
			names = known
			local called = `{what}, the sprite "{name}"`
			if not isShown(known, name) then
				refuse(`{called}: the game has no sprite of this name`)
			end
			checkSprite(called, sprite)
		end
		if pack.instances ~= nil then
			checkList(`{what}: its instances`, pack.instances)
			for n, instance in pack.instances do
				if typeof(instance) ~= "Instance" then
					refuse(`{what}: instance {n} is an Instance, not {told(instance)}`)
				elseif not instance.Archivable then
					refuse(`{what}: its {instance.Name} isn't Archivable, so no player can be given a copy`)
				end
			end
		end
	end
end

-- That the scripts of a folder of packs can be read as such (read). What is in the packs, check says.
function Packs.checkFolder(folder: Instance?)
	if folder ~= nil and table.find({ "string", "number", "boolean", "function" }, type(folder)) ~= nil then
		refuse(`packsIn takes a folder of ModuleScripts, not {told(folder)}`)
	end
	local scripts: { Instance } = if folder == nil then {} else folder:GetChildren()
	for _, script in scripts do
		if not script:IsA("ModuleScript") then
			if script:IsA("LuaSourceContainer") then
				refuse(`the pack "{script.Name}" is a {script.ClassName}, and only a ModuleScript can return one`)
			end
			continue
		end
		local what = `the pack "{script.Name}"`
		local ok, pack = pcall(require :: any, script)
		if not ok then
			refuse(`{what} can't be read: {pack}`)
		elseif type(pack) ~= "table" then
			refuse(`{what}: its ModuleScript returns a table, not {told(pack)}`)
		elseif pack.instances ~= nil then
			refuse(`{what} has no "instances": they are the children of its ModuleScript`)
		end
		for key in pack do
			-- Its name is the ModuleScript's. Of sounds, check says where they are.
			if FIELDS[key] == nil and key ~= "sounds" then
				refuse(`{what} has no "{tostring(key)}"`)
			end
		end
	end
end

-- What a world says of its own content packs (World.packs). Errors for what upstream goes on after, a field that isn't there, say:
-- whoever plays would find it, and not whoever wrote it.
function Packs.checkWorld(packs: { { name: string, sprites: { [string]: Asset }, warnings: { string } } })
	local wrong: { string } = {}
	for _, pack in packs do
		local what = `the content pack "{pack.name}"`
		for _, warning in pack.warnings do
			if utf8.len(warning) ~= nil and utf8.len(warning) :: number > MOST_LETTERS then
				warning = string.sub(warning, 1, utf8.offset(warning, MOST_LETTERS + 1) :: number - 1) .. "..."
			end
			table.insert(wrong, `{what}, {warning}`)
		end
		local names: { string } = {}
		for name in pack.sprites do
			table.insert(names, name)
		end
		table.sort(names)
		for _, name in names do
			local ok, problem = (pcall :: any)(
				checkImage,
				`{what}, the sprite {string.gsub(name, "^dp%-", "")}`,
				pack.sprites[name].image
			)
			if not ok then
				table.insert(wrong, (string.gsub(problem, "^Rodustry: ", "")))
			end
		end
	end
	if #wrong > MOST_WRONG then
		local more = #wrong - MOST_WRONG
		wrong = table.move(wrong, 1, MOST_WRONG, 1, {})
		table.insert(wrong, `and {more} more`)
	end
	if #wrong > 0 then
		refuse(table.concat(wrong, "\n"))
	end
end

export type Packs = typeof(setmetatable(
	{} :: {
		packs: { Pack },
		-- The planets, by name, whose content a player may have now; nil for all.
		planets: (player: Player) -> { string }?,
		clock: () -> number,
		world: (() -> World?)?,
		-- Made for the first who asks what a planet has: the content is loaded by then.
		filter: ContentFilter.ContentFilter?,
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

-- The content has to be loaded by the time that `planets` returns: with the first world.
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
		filter = nil :: ContentFilter.ContentFilter?,
		asks = RateLimit.new(Packs.ASKS, Packs.ASKS_PER_SECOND),
	}, Packs)
end

local function allows(self: Packs, name: string, planets: { string }?): boolean
	if self.filter == nil then
		self.filter = ContentFilter.new()
	end
	return (self.filter :: ContentFilter.ContentFilter):allows(name, planets)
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

-- The sprites of the world's own content, and the key of that world; nil if it has none. The place's come first, so that
-- those of the world's own packs take their place.
local function ofWorld(self: Packs, planets: { string }?): ({ [string]: Asset }?, string)
	local world = if self.world ~= nil then self.world() else nil
	if world == nil then
		return nil, ""
	end
	local sprites: { [string]: Asset } = {}
	if world.own then
		for _, pack in self.packs do
			if isFor(pack, planets) then
				for name, sprite in pack.sprites or {} :: { [string]: Asset } do
					if isOwn(name) then
						sprites[name] = sprite
					end
				end
			end
		end
	end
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
	local sprites, key = ofWorld(self, planets)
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
		if allows(self, instance.Name, planets) then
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
	local planets = self.planets(player)
	if name == Packs.WORLD then
		local sprites = ofWorld(self, planets)
		return if sprites ~= nil then { sprites = sprites, sounds = {}, instances = 0 } else nil
	end
	for _, pack in self.packs do
		if pack.name == name and isFor(pack, planets) then
			local sprites: { [string]: Asset } = {}
			for sprite, asset in pack.sprites or {} :: { [string]: Asset } do
				if not isOwn(sprite) and allows(self, sprite, planets) then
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
