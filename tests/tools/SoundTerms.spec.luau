--!strict
-- Rodustry: original file (GPL-3.0).
-- data/sounds/terms.json: each of upstream's sounds and tracks has an entry, and nothing but a yes gets into a pack.
local serde = require("@lune/serde")

local SoundData = require("../../src/core/gen/SoundData")
local Terms = require("../../tools/sounds/Terms")
local assert = require("../assert")

local function known(): { [string]: true }
	local names: { [string]: true } = {}
	for _, list in { SoundData.sounds, SoundData.music } do
		for _, data in list do
			names[(string.gsub(data.path, "%.%w+$", ""))] = true
		end
	end
	return names
end

local function yes(bytes: string): Terms.Term
	return {
		file = "sounds/x",
		use = "yes",
		author = "Someone",
		license = "GPL-3.0",
		source = "They said so",
		sha256 = serde.hash("sha256", bytes),
	}
end

local tests: { [string]: () -> () } = {}

tests["each sound and each track has one entry, and nothing else has"] = function()
	local names = known()
	local count = 0
	for _, term in Terms.read() do
		assert.truthy(names[term.file], `{term.file} is an entry twice, or no sound`)
		names[term.file] = nil :: any
		count += 1
	end
	assert.equal(next(names), nil, `{next(names)} has no entry`)
	assert.equal(count, 221)
end

tests["a yes names an author, a license and a source"] = function()
	for _, term in Terms.read() do
		assert.equal(Terms.problem(term), nil)
	end
	for _, field in { "author", "license", "source", "sha256" } do
		for _, value in { "", " " } do
			local term: any = yes("a")
			term[field] = value
			assert.truthy(Terms.problem(term) ~= nil, `a yes with "{value}" for its {field}`)
		end
		local term: any = yes("a")
		term[field] = nil
		assert.truthy(Terms.problem(term) ~= nil, `a yes without its {field}`)
	end
end

tests["nothing but a yes gets into a pack, and only the file it is about"] = function()
	assert.truthy(Terms.allowed({ yes("a") }, "sounds/x", "a"))
	assert.truthy(not Terms.allowed({ yes("a") }, "sounds/x", "b"), "another version of the file")
	assert.truthy(not Terms.allowed({ yes("a") }, "sounds/y", "a"), "a file without an entry")
	for _, use in { "no", "unknown", "maybe" } do
		local term: any = yes("a")
		term.use = use
		assert.truthy(not Terms.allowed({ term }, "sounds/x", "a"), use)
	end
	local term: any = yes("a")
	term.source = nil
	assert.truthy(not Terms.allowed({ term }, "sounds/x", "a"), "a yes that names no source")
end

-- What the files' own tags and upstream's history settle. A change here needs a new source, not only a new word.
tests["the files known to be another's are no yes"] = function()
	local uses: { [string]: string } = {}
	for _, term in Terms.read() do
		uses[term.file] = term.use
	end
	for _, file in { "sounds/block/coreLand", "sounds/block/coreLaunch", "sounds/environment/rain" } do
		assert.equal(uses[file], "no", file)
	end
	assert.equal(uses["music/land"], "unknown")
end

return tests
