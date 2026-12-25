--!strict
-- Rodustry: original file (GPL-3.0).
-- Two moments of a core's way to another sector as tools/sight/launch looks at them all: what the client shows, beside upstream's sprite
-- batch.
local assert = require("../assert")
local compare = require("../../tools/sight/compare")
local Flights = require("../../tools/sight/flights")

return {
	["a core on its way is as upstream's sprite batch draws it, with its flames and the clouds"] = function()
		local flights = Flights.open("core-shard", "serpulo", 480, 270)
		local ok, why = pcall(function()
			for way, part in { starts = 0.9, lands = 0.7 } do
				local look = flights.look(way, part)
				assert.equal(#look.patches, 0, `{way}: {compare.text(look.patches, 3)}`)
				-- And there is a core.
				local lit = 0
				for i = 0, buffer.len(look.plain.data) - 12, 12 do
					lit += if buffer.readf32(look.plain.data, i + 4) > 60 then 1 else 0
				end
				assert.truthy(lit > 2000, `{way}: {lit}`)
			end
		end)
		flights.close()
		if not ok then
			error(why, 0)
		end
	end,
}
