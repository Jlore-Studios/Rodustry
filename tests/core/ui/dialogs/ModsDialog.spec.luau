--!strict
-- Rodustry: original file (GPL-3.0).
-- ModsDialog against Java: tests/modsdialogs.luau. And how it reads versions.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local modsdialogs = require("../../../modsdialogs")
local ArrayMap = require("../../../../src/core/arc/struct/ArrayMap")
local ModListing = require("../../../../src/core/mod/ModListing") :: any
local ModsDialog = require("../../../../src/core/ui/dialogs/ModsDialog")
local Version = require("../../../../src/core/core/Version") :: any

local tests = modsdialogs.cases(false)

tests["a version's tag, a version and the release that matches are Java's"] = function()
	local build, revision = Version.build, Version.revision
	local ok, thrown = pcall(function()
		-- Each null keeps its place, as false.
		for _, row in json.decode(fs.readFile("data/upstream/vectors/mods-browser.json"), { null = false }).versions do
			local text: string? = row[1] or nil
			local where = tostring(text)
			assert.equal(ModsDialog.parseVersionTag(text), row[2] or nil, where)
			assert.equal(ModsDialog.parseVersion(text), row[3] or nil, where)
			local matches = {}
			for _, at in { { 160, 8 }, { 160, 0 }, { 159, 8 }, { -1, 0 } } do
				Version.build, Version.revision = at[1], at[2]
				local listing = ModListing.new()
				if text ~= nil then
					listing.releases = ArrayMap.new()
					listing.releases:put(text, ModListing.ModRelease.new())
					listing.releases:put("160", nil)
				end
				table.insert(matches, tostring(ModsDialog.matchesGameVersionString(text)))
				table.insert(matches, tostring(ModsDialog.matchesGameVersion(ModsDialog.parseVersion(text))))
				table.insert(matches, tostring(listing:getMatchingRelease() ~= nil))
			end
			assert.equal(table.concat(matches, " "), row[4], where)
		end
	end)
	Version.build, Version.revision = build, revision
	if not ok then
		error(thrown, 0)
	end
end

return tests
