--!strict
-- Rodustry: original file (GPL-3.0).
-- The public API (src/api, docs/API.md) loads under Lune and hands out only frozen tables, so code outside the port
-- can't change the port's state by writing into what it was given (docs/PLAN.md, M15).

local assert = require("./assert")
local Api = require("../src/api")

return {
	["the API loads and names its upstream"] = function()
		assert.equal(Api.upstream.MINDUSTRY_TAG, "v160.8")
	end,

	["the API and what it returns are frozen"] = function()
		assert.truthy(table.isfrozen(Api), "the API table")
		assert.truthy(table.isfrozen(Api.upstream), "Api.upstream")
		assert.errors(function()
			(Api :: any).upstream = nil
		end)
	end,
}
