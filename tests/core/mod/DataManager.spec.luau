--!strict
-- Rodustry: original file (GPL-3.0).
-- DataManager through a run of steps, headless, against Java's (data/upstream/vectors/mod-manager.json, from
-- tools/extract/VectorsMod.java), and what it doesn't do for a client yet.
local assert = require("../../assert")
local json = require("../../../tools/json")
local patches = require("../../patches")
local fs = require("@lune/fs")
local BundleAsset = require("../../../src/core/mod/data/BundleAsset")
local ContentAsset = require("../../../src/core/mod/data/ContentAsset")
local ContentType = require("../../../src/core/ctype/ContentType")
local DataAssetType = require("../../../src/core/mod/data/DataAssetType") :: any
local DataManager = require("../../../src/core/mod/DataManager")
local FileSystem = require("../../../src/core/java/FileSystem")
local ImageAsset = require("../../../src/core/mod/data/ImageAsset")
local Items = require("../../../src/core/content/Items") :: any
local PatchAsset = require("../../../src/core/mod/data/PatchAsset")
local Seq = require("../../../src/core/arc/struct/Seq")
local SoundAsset = require("../../../src/core/mod/data/SoundAsset")
local Vars = require("../../../src/core/Vars") :: any

local function withGame(test: () -> ()): () -> ()
	return function()
		local files = FileSystem.current
		FileSystem.current = FileSystem.memory()
		local restore = patches.launch()
		Vars.content:init()
		local ok, thrown = pcall(test)
		FileSystem.current = files
		restore()
		if not ok then
			error(thrown, 0)
		end
	end
end

local function asset(class: any, path: string, data: string?): any
	local out = class.new()
	out:setPath(path)
	if data ~= nil then
		out:updateData(buffer.fromstring(data))
	else
		out:setHash(buffer.create(32))
	end
	return out
end

local function paths(assets: any): { string }
	local out = {}
	for _, one in assets do
		table.insert(out, (string.gsub(one.path, "^patch%-[%x-]+", "patch-?")))
	end
	return out
end

local STEPS: { [string]: (any) -> () } = {
	new = function() end,
	load = function(data)
		data:load(
			Seq.with(
				asset(BundleAsset, "bundle_fr.properties", "a = b"),
				PatchAsset.new("item.copper.hardness: 9"),
				asset(SoundAsset, "beep.ogg", "\1"),
				asset(ImageAsset, "a/one.png", "a/one.png"),
				asset(ImageAsset, "generated/x/two.png"),
				ContentAsset.new("tin.json", ContentType.item, "{hardness: 3}")
			)
		)
	end,
	reloadPatches = function(data)
		data:reloadPatches(
			Seq.with(PatchAsset.new("item.copper.hardness: 4"), PatchAsset.new("item.dp-tin.hardness: 4"))
		)
	end,
	reloadContent = function(data)
		data:reloadContent(true)
	end,
	clearGeneratedImages = function(data)
		data:clearGeneratedImages()
	end,
	reloadAudio = function(data)
		data:reloadAudio()
	end,
	["load nothing"] = function(data)
		data:load(Seq.new())
	end,
	["load again"] = function(data)
		data:load(Seq.with(PatchAsset.new("item.copper.hardness: 2")))
	end,
	unload = function(data)
		data:unload()
	end,
}

return {
	["it holds, orders and applies a map's assets as Java's does"] = withGame(function()
		local data = DataManager.new()
		for _, step in json.decode(fs.readFile("data/upstream/vectors/mod-manager.json")) do
			STEPS[step.step](data)
			local image = DataAssetType.image
			assert.equal({
				step = step.step,
				all = paths(data:getAllAssets()),
				external = paths(data:getAllExternalAssets()),
				missing = paths(data:getMissingAssets()),
				hasExternal = data:hasExternalAssets(),
				hardness = Items.copper.hardness,
				patched = data:isPatched(Items.copper),
				path = data:hasAssetPath(image, "a/one.png"),
				name = data:hasAssetName(image, "one"),
				either = data:hasAssetNameOrPath(image, "two", "a/one.png"),
			}, step, step.step)
		end
	end),

	["images and sounds a client would load aren't ported yet, and say so"] = withGame(function()
		Vars.headless = false
		for _, case in { { ImageAsset, "a.png", "DataImagePacker" }, { SoundAsset, "b.ogg", "Sounds" } } do
			local data = DataManager.new()
			assert.errors(function()
				data:load(Seq.with(asset(case[1], case[2], "x")))
			end, `not yet ported ({case[3]})`)
		end
		assert.errors(function()
			DataManager.new():addTexture("a", buffer.create(1))
		end, "not yet ported (DataImagePacker)")
	end),

	["the game's state has one, and a reset unloads it"] = withGame(function()
		local data = Vars.state.data
		data:load(Seq.with(PatchAsset.new("item.copper.hardness: 9")))
		assert.equal(Items.copper.hardness, 9)
		patches.reset()
		assert.equal(Items.copper.hardness, 1)
		assert.truthy(Vars.state.data ~= data)
		assert.equal(Vars.state.data:getAllAssets().size, 0)
	end),
}
