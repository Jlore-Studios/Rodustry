--!strict
-- Rodustry: original file (GPL-3.0).
-- World.loadSector (src/core/core) on sectors the planets' generators make, against Java's (tests/sectorcases.luau).

local Core = require("../../../src/core/arc/Core")
local JsonIO = require("../../../src/core/io/JsonIO")
local Planets = require("../../../src/core/content/Planets") :: any
local Settings = require("../../../src/core/arc/Settings")
local Vars = require("../../../src/core/Vars") :: any
local assert = require("../../assert")
local savefiles = require("../../savefiles")
local sectorcases = require("../../sectorcases")

local tests = sectorcases.tests(false)

tests["a sector whose planet has no generator can't be loaded, as Java's can't"] = function()
	Core.settings = Settings.new()
	Core.settings:setJson(JsonIO.json)
	local sector = Planets.serpulo.sectors:get(3)
	local generator = Planets.serpulo.generator
	Planets.serpulo.generator = nil
	local ok = pcall(Vars.world.loadSector, Vars.world, sector)
	Planets.serpulo.generator = generator
	assert.equal(ok, false)
end

return savefiles.inGame(tests)
