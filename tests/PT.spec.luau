--!strict
require("./powershim")
local out: { [string]: () -> () } = {}
for _, m in { "PowerTests.spec", "PowerTestFixture.spec", "ConsumeGeneratorTests.spec", "DirectConsumerTests.spec" } do
	for name, fn in (require :: any)("./upstream/mindustry/power/" .. m) do
		out[m .. " " .. name] = fn
	end
end
return out
