--!strict
-- Rodustry: original file (GPL-3.0).
-- ModListing, by ModListing.java: its text, and the releases it can't choose from yet.
local assert = require("../../assert")
local ModListing = require("../../../src/core/mod/ModListing") :: any

return {
	["a listing's text is Java's"] = function()
		local listing = ModListing.new()
		assert.equal(
			tostring(listing),
			"ModListing{repo='null', name='null', internalName='null', author='null', lastUpdated='null', "
				.. "description='null', minGameVersion='null', hasScripts=false, hasJava=false, stars=0}"
		)
		listing.repo, listing.name, listing.author, listing.hasJava, listing.stars = "a/b", "it's", "c", true, 12
		assert.equal(
			tostring(listing),
			"ModListing{repo='a/b', name='it's', internalName='null', author='c', lastUpdated='null', "
				.. "description='null', minGameVersion='null', hasScripts=false, hasJava=true, stars=12}"
		)
		local release = ModListing.ModRelease.new()
		release.id, release.version = "5", "1.0"
		assert.equal(tostring(release), "ModRelease{id='5', version='1.0'}")
	end,

	["choosing a release waits for ModsDialog, but no releases need no choice"] = function()
		local listing = ModListing.new()
		assert.equal(listing:getMatchingRelease(), nil)
		listing.releases = {}
		assert.errors(function()
			listing:getMatchingRelease()
		end, "not yet ported (ModsDialog)")
	end,
}
