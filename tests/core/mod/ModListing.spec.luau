--!strict
-- Rodustry: original file (GPL-3.0).
-- ModListing, by ModListing.java: its text, and the release it chooses. ModsDialog.spec holds the choice to Java.
local assert = require("../../assert")
local ArrayMap = require("../../../src/core/arc/struct/ArrayMap")
local ModListing = require("../../../src/core/mod/ModListing") :: any
local Version = require("../../../src/core/core/Version") :: any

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

	["the release for this build is the first that matches, as ModsDialog's rules say"] = function()
		local build, revision = Version.build, Version.revision
		Version.build, Version.revision = 160, 8
		local listing = ModListing.new()
		assert.equal(listing:getMatchingRelease(), nil)
		listing.releases = ArrayMap.new()
		local none = listing:getMatchingRelease()
		for _, version in { "159", "160.7", "160.8", "160", "abc" } do
			local release = ModListing.ModRelease.new()
			release.id = version
			listing.releases:put(version, release)
		end
		local exact = listing:getMatchingRelease().id
		Version.revision = 9
		local any = listing:getMatchingRelease().id
		Version.build = 161
		-- What is no version matches every build.
		local other = listing:getMatchingRelease().id
		Version.build, Version.revision = build, revision
		assert.equal({ tostring(none), exact, any, other }, { "nil", "160.8", "160", "abc" })
	end,
}
