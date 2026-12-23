--!strict
-- Rodustry: original file (GPL-3.0).
-- SaveVersion and SaveIO on worlds made from a seed (tests/savefiles.luau), against Java's: each region a save has, the
-- same once the save is loaded and written again, and what a save with one thing wrong does.
-- data/upstream/vectors/save-scenes.json and save-broken.json, from tools/extract/VectorsSaves.java.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local savefiles = require("../../savefiles")

local REGIONS = { "header", "version", "meta", "patches", "content", "map", "entities", "markers", "custom" }

local function vectors(name: string): any
	return json.decode(fs.readFile(`data/upstream/vectors/save-{name}.json`))
end

local function same(ours: any, java: any, label: string)
	if type(ours) == "table" and type(java) == "table" then
		for i, region in REGIONS do
			assert.equal(ours[i], java[i], `{label}: {region}`)
		end
	end
	assert.equal(ours, java, label)
end

-- Where each region starts in a save: its length's place, then the next region's.
local function regionStarts(save: buffer): { number }
	local starts = { 8 }
	for i = 1, 7 do
		local at = starts[i]
		starts[i + 1] = at + 4 + bit32.byteswap(buffer.readu32(save, at))
	end
	return starts
end

return savefiles.inGame({
	["writes a world as Java does, and the same once it is loaded"] = function()
		for i, row in vectors("scenes") do
			local seed = i - 1
			local options = savefiles.scene(seed)
			local save = savefiles.write(options)
			same(savefiles.regions(save), row[1], `scene {seed}`)
			savefiles.begin(seed)
			savefiles.load(save)
			same(savefiles.written(options), row[2], `scene {seed} loaded`)
		end
	end,

	["a save with one thing wrong loads or fails as in Java"] = function()
		for i, row in vectors("broken") do
			local seed: number, cut: boolean, region: number, offset: number, value: number, want: any =
				table.unpack(row)
			local save = savefiles.write(savefiles.scene(seed))
			local at = (if region == -1 then 0 else regionStarts(save)[region + 1]) + offset
			if cut then
				save = buffer.fromstring(buffer.readstring(save, 0, at))
			else
				buffer.writeu8(save, at, value)
			end

			savefiles.begin(seed)
			local ok, err = pcall(savefiles.load, save)
			local label =
				`{i}: scene {seed}, region {REGIONS[region + 3]} at {offset} is {if cut then "cut" else value}`
			if type(want) == "string" then
				want = savefiles.plainCauses(want)
			end
			same(if ok then (savefiles.written()) else savefiles.plainCauses(savefiles.causes(err)), want, label)
		end
	end,
})
