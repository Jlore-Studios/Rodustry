--!strict
-- Rodustry: original file (GPL-3.0).
-- src/core/Upstream.luau mirrors tools/upstream.env, the pin tools/fetch-upstream.sh fetches.

local fs = require("@lune/fs")
local assert = require("./assert")
local Upstream = require("../src/core/Upstream")

return {
	["src/core/Upstream.luau matches tools/upstream.env"] = function()
		local env: { [string]: string } = {}
		for _, line in string.split(fs.readFile("tools/upstream.env"), "\n") do
			local key, value = string.match(line, "^([%u_]+)=(.+)$")
			if key and value then
				env[key] = value
			end
		end
		assert.equal(table.clone(Upstream), env)
	end,

	["the pins are full commit hashes and a v-tag"] = function()
		assert.truthy(string.match(Upstream.MINDUSTRY_COMMIT, "^%x+$") and #Upstream.MINDUSTRY_COMMIT == 40)
		assert.truthy(string.match(Upstream.ARC_COMMIT, "^%x+$") and #Upstream.ARC_COMMIT == 40)
		assert.truthy(string.match(Upstream.MINDUSTRY_TAG, "^v%d+"))
	end,
}
