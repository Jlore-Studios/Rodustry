--!strict
-- Rodustry: original file (GPL-3.0).
-- The small classes a save's reading and writing pass around (src/core/io's SaveOptions and SaveReadState,
-- maps/MapException) and LegacyIO's table of old unit names, by hand from their Java.

local assert = require("../../assert")
local LegacyIO = require("../../../src/core/io/versions/LegacyIO")
local MapException = require("../../../src/core/maps/MapException")
local SaveOptions = require("../../../src/core/io/SaveOptions")
local SaveReadState = require("../../../src/core/io/SaveReadState")

return {
	["SaveOptions starts with no assets embedded and no extra tags"] = function()
		local options = SaveOptions.new()
		assert.equal(options.embedAssets, false)
		assert.equal(options.extraTags, nil)
	end,

	["SaveReadState starts empty around its context, each with its own list of buildings"] = function()
		local context = {}
		local a, b = SaveReadState.new(context), SaveReadState.new(context)
		assert.truthy(rawequal(a.context, context))
		assert.equal(a.preview, false)
		assert.equal(a.ruleString, nil)
		a.allBuildings:add("x")
		assert.equal(a.allBuildings.size, 1)
		assert.equal(b.allBuildings.size, 0)
	end,

	["MapException carries its map and prints as Java's does"] = function()
		local map = { name = "m" }
		local ok, caught = pcall(function()
			error(MapException.new(map, "no spawn"))
		end)
		assert.truthy(not ok)
		assert.truthy(rawequal((caught :: any).map, map))
		assert.equal((caught :: any):getMessage(), "no spawn")
		assert.equal(tostring(caught), "mindustry.maps.MapException: no spawn")
	end,

	["LegacyIO's unitMap names the unit each old one became, and two old ones became poly"] = function()
		assert.equal(LegacyIO.unitMap.size, 12)
		assert.equal(LegacyIO.unitMap:get("titan"), "mace")
		assert.equal(LegacyIO.unitMap:get("chaos-array"), "scepter")
		assert.equal(LegacyIO.unitMap:get("reaper"), "eclipse")
		assert.equal(LegacyIO.unitMap:get("phantom"), "poly")
		assert.equal(LegacyIO.unitMap:get("spirit"), "poly")
		assert.errors(function()
			LegacyIO.readServers()
		end, "not yet ported")
	end,
}
