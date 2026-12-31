--!strict
-- Rodustry: original file (GPL-3.0).
-- The licenses are whole, and players can read them in the game (Place.spec has the screen).

local fs = require("@lune/fs")
local assert = require("../assert")
local License = require("../../roblox/client/License")
local LicenseApache = require("../../roblox/client/LicenseApache")

local function read(path: string): string
	return (string.gsub(fs.readFile(path), "\r\n", "\n"))
end

return {
	["the licenses that players read are LICENSE and Arc's to the letter"] = function()
		assert.truthy(License == read("LICENSE"))
		assert.truthy(LicenseApache == read("licenses/Apache-2.0.txt"))
	end,

	["LICENSE is the whole GPL 3, and Arc's Apache 2 is there too"] = function()
		local gpl = read("LICENSE")
		for _, part in
			{
				"GNU GENERAL PUBLIC LICENSE",
				"Version 3, 29 June 2007",
				"17. Interpretation of Sections 15 and 16.",
				"END OF TERMS AND CONDITIONS",
				"How to Apply These Terms to Your New Programs",
			}
		do
			assert.truthy(string.find(gpl, part, 1, true), part)
		end
		local apache = read("licenses/Apache-2.0.txt")
		assert.truthy(string.find(apache, "Version 2.0, January 2004", 1, true))
		assert.truthy(string.find(apache, "END OF TERMS AND CONDITIONS", 1, true))
	end,
}
