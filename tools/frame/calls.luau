--!strict
-- Rodustry: original file (GPL-3.0).
-- With CALLS=1, tools/frame says how often a frame calls a method of Roblox's, from which line, and how much it hands over: parts, or
-- pixels (tools/namecalls/rewrite). CALLS=chain says too through which functions it came to that. It takes time of its own, so what a frame took
-- says nothing then. tools/namecalls does the same in Studio, with the time that each takes there.
local process = require("@lune/process") :: any

local rewrite = require("../namecalls/rewrite")

local chain = process.env.CALLS == "chain"

return {
	on = process.env.CALLS ~= nil,
	NAME = rewrite.NAME,
	rewrite = rewrite.rewrite,
	counter = function(tell: (name: string, count: number) -> ()): (...any) -> ...any
		return function(at: any, method: string, line: string, ...: any): ...any
			local key = `call {method}, {line}`
			if chain then
				-- Who called the function that the line is in, and who called that.
				for level = 3, 5 do
					key ..= ` < {debug.info(level, "n") or "?"}:{debug.info(level, "l") or 0}`
				end
			end
			tell(key, 1)
			local what, count = rewrite.carries(method, ...)
			if what ~= nil then
				tell(`{key}: {what}`, count)
			end
			return at[method](at, ...)
		end
	end,
}
