--!strict
-- Rodustry: original file (GPL-3.0).
-- BaseRegistry (src/core/ai/BaseRegistry.luau) against Java's: every base part of the game, sorted by what it costs and
-- by what it needs, and the ores of each item (pathbases.json).

local assert = require("../../assert")
local baseparts = require("../../baseparts")
local pathworlds = require("../../pathworlds")
local BaseRegistry = require("../../../src/core/ai/BaseRegistry")
local Num = require("../../../src/core/java/Num")
local Vars = require("../../../src/core/Vars")

local vectors = baseparts.vectors

local index: { [string]: number } = {}
for _, file in vectors.files do
	index[file.name] = file.same
end

local function bits(x: number): number
	return bit32.band(Num.floatToIntBits(x), 0xFFFFFFFF)
end

local function check(parts: any, want: any, at: string)
	assert.equal(parts.size, #want, at)
	for i, line in want do
		local part = parts:get(i - 1)
		assert.equal(
			{
				index[part.schematic.name],
				bits(part.tier),
				part.centerX,
				part.centerY,
				if part.required == nil then "" else part.required.name,
				if part.core == nil then "" else part.core.name,
				part.schematic.tiles.size,
			} :: { any },
			line,
			`{at}, {i}`
		)
	end
end

local function names(map: any): { { string } }
	local out = {}
	for _, item in Vars.content:items() do
		local block = map:get(item)
		if block ~= nil then
			table.insert(out, { item.name, block.name })
		end
	end
	return out
end

return pathworlds.tests({
	["every part is where Java has it, twice over"] = function()
		baseparts.use(function()
			local registry = BaseRegistry.new()
			for _, oreFloors in { vectors.oreFloors, vectors.again } do
				registry:load()
				check(registry.cores, vectors.cores, "the cores")
				check(registry.parts, vectors.parts, "the parts that need nothing")
				for _, entry in vectors.required do
					local content = Vars.content:item(entry[1]) or Vars.content:liquid(entry[1])
					check(registry:forResource(content), entry[2], `the parts for {entry[1]}`)
				end
				assert.equal(names(registry.ores), vectors.ores)
				assert.equal(names(registry.oreFloors), oreFloors)
			end
		end)
	end,

	["without Schematics, loading isn't ported yet"] = function()
		assert.errors(function()
			BaseRegistry.new():load()
		end, "BaseRegistry: not yet ported (Schematics)")
	end,
})
