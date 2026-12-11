--!strict
-- Rodustry: original file (GPL-3.0).
-- Pal (src/core/graphics/Pal.luau) against Java's Pal (data/upstream/vectors/team.json, by tools/extract/Vectors.java).
local fs = require("@lune/fs")
local assert = require("../../assert")
local calls = require("../../calls")
local json = require("../../../tools/json")
local Pal = require("../../../src/core/graphics/Pal")

local vectors = json.decode(fs.readFile("data/upstream/vectors/team.json"))

local function same(c: any, bits: { number }): boolean
	return calls.same(c.r, calls.float(bits[1]))
		and calls.same(c.g, calls.float(bits[2]))
		and calls.same(c.b, calls.float(bits[3]))
		and calls.same(c.a, calls.float(bits[4]))
end

return {
	["every color is Java's, bit for bit"] = function()
		local wrong, seen = {}, {}
		for _, entry in vectors.pal do
			seen[entry.name] = true
			local c = (Pal :: any)[entry.name]
			if c == nil or not same(c, entry.color) then
				table.insert(wrong, entry.name)
			end
		end
		assert.none(wrong, "Pal colors that differ from Java's")

		local extra = {}
		for name in Pal do
			if not seen[name] then
				table.insert(extra, name)
			end
		end
		table.sort(extra)
		assert.none(extra, "Pal fields Java's Pal doesn't have")
	end,

	["a field that names another is the same object, as Java's reference is"] = function()
		assert.equal(Pal.placeRotate, Pal.accent)
		assert.equal(Pal.placing, Pal.accent)
		assert.truthy(Pal.surgeAmmoBack ~= Pal.surge, "surgeAmmoBack is a copy")
	end,
}
