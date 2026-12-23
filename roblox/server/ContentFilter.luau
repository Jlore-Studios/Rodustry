--!strict
-- Rodustry: original file (GPL-3.0).
-- Which content's an asset is, by its name, and whether the planets that a world allows have that content. A name is the
-- content's own, with what upstream's sprites add to it: "duo", "duo-top", "conveyor-0-1", "block-duo-full".
--
-- It asks the content itself (UnlockableContent.isOnPlanet), as the API's option `planets` does. So whoever makes a pack
-- doesn't have to sort it, and new content is sorted as it is added. What no content's name begins is everyone's: the
-- interface, effects, cracks.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local ContentType = require(core:WaitForChild("ctype"):WaitForChild("ContentType")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local ContentFilter = {}
ContentFilter.__index = ContentFilter

-- What upstream's icons have before a content's name: its type. A sector's name never stands alone.
local TYPES: { [string]: any } = {
	block = ContentType.block,
	item = ContentType.item,
	liquid = ContentType.liquid,
	sector = ContentType.sector,
	status = ContentType.status,
	unit = ContentType.unit,
}

-- Content by name.
type Names = { [string]: { any } }

export type ContentFilter = typeof(setmetatable(
	{} :: {
		-- The content whose assets go by its name alone, and that of each type.
		named: Names,
		typed: { [any]: Names },
		-- The planets that some content is shown on: those a world can hold back.
		planets: { [any]: boolean },
	},
	ContentFilter
))

-- Once the content is loaded, which the first world does.
function ContentFilter.new(): ContentFilter
	local named: Names, typed: { [any]: Names }, planets: { [any]: boolean } = {}, {}, {}
	local function add(names: Names, content: any)
		names[content.name] = names[content.name] or {}
		table.insert(names[content.name], content)
	end
	for _, kind in ContentType.all do
		typed[kind] = {}
		for _, content in Vars.content:getBy(kind) do
			if content.name ~= nil and content.shownPlanets ~= nil then
				add(typed[kind], content)
				if kind ~= ContentType.sector then
					add(named, content)
				end
				for _, planet in content.shownPlanets do
					planets[planet] = true
				end
			end
		end
	end
	return setmetatable({ named = named, typed = typed, planets = planets }, ContentFilter)
end

-- The content that has the longest part of a name, from its start.
local function find(names: Names, name: string): { any }?
	local word: string? = name
	while word ~= nil do
		-- The variants of a floor or an ore are numbered: "sand-floor1".
		local found = names[word] or names[(string.gsub(word, "%d+$", ""))]
		if found ~= nil then
			return found
		end
		word = string.match(word, "^(.+)%-[^%-]*$")
	end
	return nil
end

-- The content that an asset of this name shows, or nil for none.
function ContentFilter.contentOf(self: ContentFilter, name: string): { any }?
	local kind, rest = string.match(name, "^(%l+)%-(.+)$")
	local found: { any }? = nil
	if kind ~= nil and TYPES[kind] ~= nil then
		found = find(self.typed[TYPES[kind]], rest :: string)
	end
	-- Not every name that begins like that has a type: "unit-cargo-loader" is a block.
	return found or find(self.named, name)
end

local function shows(self: ContentFilter, content: any, planet: any): boolean
	local kind = content:getContentType()
	if kind == ContentType.planet then
		return content == planet or not self.planets[content]
	elseif kind == ContentType.sector then
		return content.planet == planet or not self.planets[content.planet]
	end
	return content:isOnPlanet(planet)
end

-- Whether a world that allows these planets, by name, has the asset's content. nil allows all of them.
function ContentFilter.allows(self: ContentFilter, name: string, planets: { string }?): boolean
	if planets == nil then
		return true
	end
	local contents = self:contentOf(name)
	if contents == nil then
		return true
	end
	for _, planetName in planets do
		local planet = Vars.content:getByName(ContentType.planet, planetName)
		for _, content in contents do
			if planet ~= nil and shows(self, content, planet) then
				return true
			end
		end
	end
	return false
end

return ContentFilter
