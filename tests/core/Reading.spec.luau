--!strict
-- Rodustry: original file (GPL-3.0).
-- What a second reading of the port next to upstream's Java found to differ, held to Java's:
-- tools/extract/VectorsUnitsReading.java says what each case is.
local fs = require("@lune/fs")

local assert = require("../assert")
local json = require("../../tools/json")
local keep = require("../keep")

local ContentLoader = require("../../src/core/core/ContentLoader")
local Core = require("../../src/core/arc/Core") :: any
local Item = require("../../src/core/type/Item") :: any
local JsonIO = require("../../src/core/io/JsonIO") :: any
local Planets = require("../../src/core/content/Planets") :: any
local Settings = require("../../src/core/arc/Settings") :: any
local Vars = require("../../src/core/Vars") :: any

local vectors = json.decode(fs.readFile("data/upstream/vectors/units-reading.json"))

-- The base game's content, as the recorder makes it.
local function load()
	Core.settings = Settings.new()
	Core.settings:setJson(JsonIO.json)
	Vars.init()
	Vars.content = ContentLoader.new()
	Vars.content:createBaseContent()
	Vars.content:init()
end

return keep({ Core, Vars }, {
	["a sector's icon is a character, and one that isn't known the character 0"] = function()
		load()
		local sector = Planets.serpulo.sectors:get(3)
		sector.info.icon = "power"
		assert.equal(utf8.codepoint(sector:iconChar(), 1), vectors["sector icon"][1])
		sector.info.icon = "no-such-icon"
		assert.equal(utf8.codepoint(sector:iconChar(), 1), vectors["sector icon unknown"][1])
	end,

	["Item.getAllOres has the item of each ore, in the blocks' order"] = function()
		load()
		local names = {}
		for _, item in Item.getAllOres() do
			table.insert(names, item.name)
		end
		assert.equal(table.concat(names, " "), table.concat(vectors["item ores"], " "))
	end,
})
