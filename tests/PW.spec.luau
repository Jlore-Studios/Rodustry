--!strict
require("./powershim")
local replay = require("./powerreplay")
local tests: { [string]: () -> () } = {}
replay.launch()
for _, s in replay.scenarios() do
	tests[s.name] = function()
		replay.run(s)
	end
end
return tests
