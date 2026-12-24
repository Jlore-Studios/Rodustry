--!strict
-- Rodustry: original file (GPL-3.0).
-- Content packs of the public API (docs/API.md, "Packs"): content of a world's own, and changes to the game's, as data.
--
-- A pack is one JSON text and not a Luau table, because the order of its fields counts (a patch's changes are made in
-- order, and content is numbered in order) and a table has none. What is in it becomes upstream's data assets
-- (core/mod/DataManager), which a map can bring too: applied when the world starts, sent to every client with the world,
-- and undone when it ends. So a pack's content is named as upstream names it: "tin" is "dp-tin" in the game.
local ContentAsset = require("../core/mod/data/ContentAsset")
local ContentParser: any = require("../core/mod/ContentParser")
local ContentType = require("../core/ctype/ContentType")
local DataAssetType: any = require("../core/mod/data/DataAssetType")
local EventType = require("../core/game/EventType")
local Events = require("../core/arc/Events")
local Jval = require("../core/arc/util/serialization/Jval")
local Log = require("../core/arc/util/Log")
local PatchAsset = require("../core/mod/data/PatchAsset")
local SaveVersion: any = require("../core/io/SaveVersion")
local Seq = require("../core/arc/struct/Seq")
local Throwable = require("../core/java/Throwable")
local Vars: any = require("../core/Vars")

local Packs = {}

-- The most packs a world takes.
Packs.MAX_PACKS = 16
-- The longest they may be together, in bytes. Each client is sent all of it, compressed.
Packs.MAX_BYTES = 1000000
-- The most pieces of content in one pack.
Packs.MAX_CONTENT = 1000
-- The most patches in one pack.
Packs.MAX_PATCHES = 1000
-- The longest name of a pack or of its content.
Packs.MAX_NAME = 50
-- The longest side of a sprite: upstream's DataPatcher.maxImageSize.
Packs.MAX_SPRITE = 2000
-- The longest id of a sprite's image.
Packs.MAX_IMAGE = 200
-- The most content of one type there can be, upstream's included: saves and packets have its number as a short.
Packs.MAX_IDS = 32767

-- What upstream puts before the names of content and images that a map brings.
local PREFIX = "dp-"

export type Piece = { type: string, name: string }
export type Sprite = { image: string, width: number, height: number }

-- What a pack says of itself: Packs.read.
export type Info = {
	name: string,
	-- the planets it is for; nil for all
	planets: { string }?,
	-- its content, by its names in the game ("dp-tin")
	content: { Piece },
	patches: number,
	-- images by the names of the game's sprites ("dp-tin"), for whoever draws them
	sprites: { [string]: Sprite },
	bytes: number,
}

-- A pack in a world.
export type Loaded = {
	name: string,
	planets: { string }?,
	-- what there is of it now
	content: { Piece },
	sprites: { [string]: Sprite },
	-- what upstream's reader made of mistakes that it goes on after, each with the part it is in
	warnings: { string },
}

type Part = { what: string, asset: any }
type Pack = {
	info: Info,
	parts: { Part },
	-- every word of its content and its patches, what a sprite may be named for
	words: { [string]: boolean },
}

local function fail(message: string): never
	error(Throwable.new("java.lang.IllegalArgumentException", message), 0)
end

local TYPES: { [string]: any } = {}
local typeNames: { string } = {}
for _, type in ContentAsset.loadableContent do
	TYPES[type.name] = type
	table.insert(typeNames, type.name)
end

local function known(what: string, value: any, keys: { [string]: boolean })
	if not value:isObject() then
		fail(`{what} is an object`)
	end
	local seen: { [string]: boolean } = {}
	for _, entry in value:asObject() do
		if not keys[entry.key] then
			fail(`{what} has no "{entry.key}"`)
		elseif seen[entry.key] then
			fail(`{what} has "{entry.key}" twice`)
		end
		seen[entry.key] = true
	end
end

-- The items of a list, none if there is no such field.
local function listOf(what: string, value: any, max: number): { any }
	if value == nil then
		return {}
	elseif not value:isArray() then
		fail(`{what} is a list`)
	end
	local out = {}
	for _, item in value:asArray() do
		table.insert(out, item)
	end
	if #out > max then
		fail(`{what} has {#out} entries, and {max} are the most`)
	end
	return out
end

local function nameOf(what: string, value: any): string
	local name = if value ~= nil and value:isString() then value:asString() else nil
	if name == nil or #name > Packs.MAX_NAME or string.match(name, "^[%w][%w_-]*$") == nil then
		fail(`{what} has a name of up to {Packs.MAX_NAME} letters, digits, "-" and "_"`)
	end
	return name :: string
end

local function side(what: string, value: any): number
	local size = if value ~= nil and value:isNumber() then value:asDouble() else nil
	if size == nil or size % 1 ~= 0 or size < 1 or size > Packs.MAX_SPRITE then
		fail(`{what} is a whole number from 1 to {Packs.MAX_SPRITE}`)
	end
	return size :: number
end

local PACK = { name = true, planets = true, content = true, patches = true, sprites = true }
local PIECE = { type = true, name = true, data = true }
local SPRITE = { image = true, width = true, height = true }

-- Notes each word of a text that can be a name, without the game's prefix.
local function note(words: { [string]: boolean }, text: string)
	for word in string.gmatch(text, "[%w_-]+") do
		words[if string.sub(word, 1, #PREFIX) == PREFIX then string.sub(word, #PREFIX + 1) else word] = true
	end
end

local function parse(text: string): Pack
	local ok, value = (pcall :: any)(Jval.read, text)
	if not ok then
		fail(`it is no JSON: {Throwable.of(value):getMessage() or "it can't be read"}`)
	end
	known("a pack", value, PACK)
	local name = nameOf("a pack", value:get("name"))

	local planets: { string }? = nil
	if value:get("planets") ~= nil then
		local names: { string } = {}
		for i, planet in listOf("planets", value:get("planets"), 100) do
			if not planet:isString() then
				fail(`planet {i} is a name`)
			end
			names[i] = planet:asString()
		end
		if #names == 0 then
			fail("planets names one planet or more, or is left out for all")
		end
		planets = table.freeze(names)
	end

	local parts: { Part }, content: { Piece } = {}, {}
	local taken: { [string]: boolean }, words: { [string]: boolean } = {}, {}
	for i, piece in listOf("content", value:get("content"), Packs.MAX_CONTENT) do
		local what = `content {i}`
		known(what, piece, PIECE)
		local kind = piece:get("type")
		local type = if kind ~= nil and kind:isString() then TYPES[kind:asString()] else nil
		if type == nil then
			fail(`{what} has a type, one of {table.concat(typeNames, ", ")}`)
		end
		local pieceName = nameOf(what, piece:get("name"))
		local data = piece:get("data")
		if data == nil or not data:isObject() then
			fail(`{what} has its data, an object`)
		end
		local called = `{type.name}/{pieceName}`
		if taken[called] then
			fail(`it has {called} twice`)
		end
		taken[called] = true
		table.insert(content, table.freeze({ type = type.name, name = PREFIX .. pieceName }))
		local written = data:toString(Jval.Jformat.plain)
		words[pieceName] = true
		note(words, written)
		table.insert(parts, { what = called, asset = ContentAsset.new(`{name}/{pieceName}.json`, type, written) })
	end

	local patches = listOf("patches", value:get("patches"), Packs.MAX_PATCHES)
	for i, patch in patches do
		if not patch:isObject() then
			fail(`patch {i} is an object`)
		end
		local written = patch:toString(Jval.Jformat.plain)
		note(words, written)
		local asset = PatchAsset.new(written)
		asset:setPath(`{name}/{i}.json`)
		table.insert(parts, { what = `patch {i}`, asset = asset })
	end

	local sprites: { [string]: Sprite } = {}
	local given = value:get("sprites")
	if given ~= nil then
		if not given:isObject() then
			fail("sprites is an object")
		end
		for _, entry in given:asObject() do
			local what = `the sprite {entry.key}`
			if #entry.key > 2 * Packs.MAX_NAME or string.match(entry.key, "^[%w][%w_-]*$") == nil then
				fail(`{what} has a name that no sprite can have`)
			elseif sprites[PREFIX .. entry.key] ~= nil then
				fail(`it has {what} twice`)
			end
			known(what, entry.value, SPRITE)
			local image = entry.value:get("image")
			if image == nil or not image:isString() or #image:asString() > Packs.MAX_IMAGE then
				fail(`{what} has an image, a text of up to {Packs.MAX_IMAGE} bytes`)
			end
			sprites[PREFIX .. entry.key] = table.freeze({
				image = image:asString(),
				width = side(`{what}'s width`, entry.value:get("width")),
				height = side(`{what}'s height`, entry.value:get("height")),
			})
		end
	end

	return {
		info = table.freeze({
			name = name,
			planets = planets,
			content = table.freeze(content),
			patches = #patches,
			sprites = table.freeze(sprites),
			bytes = #text,
		}),
		parts = parts,
		words = words,
	}
end

local function tryParse(text: any): (Pack?, string?)
	if type(text) ~= "string" then
		return nil, "it is a JSON text"
	elseif #text > Packs.MAX_BYTES then
		return nil, `it is {#text} bytes, and {Packs.MAX_BYTES} are the most`
	elseif utf8.len(text) == nil then
		return nil, "it is no UTF-8"
	end
	local ok, result = (pcall :: any)(parse, text)
	if ok then
		return result, nil
	end
	return nil, Throwable.of(result):getMessage() or "it can't be read"
end

-- What a pack says of itself, or nil and what is wrong with it. This reads the pack and doesn't load it, so what its
-- content and patches say isn't looked at yet, nor whether there are such planets.
function Packs.read(text: string): (Info?, string?)
	local pack, why = tryParse(text)
	return if pack ~= nil then pack.info else nil, why
end

-- Runs what reads content, and has it warn of a sound or a track that nobody has, as a client's does. A server's passes it over, for it
-- loads none, and only the players' machines would tell. brought: whether the map brings one of this name.
local function hearing(brought: (name: string) -> boolean, run: () -> ())
	ContentParser.bringsAudio = brought
	local ok, thrown = (pcall :: any)(run)
	ContentParser.bringsAudio = nil
	if not ok then
		error(thrown, 0)
	end
end

-- An asset's warnings in plain text, a line each: upstream writes them for a dialog, in the colors that ContentParser's
-- makeError uses.
local function warningsOf(asset: any): { string }
	local out: { string } = {}
	for _, text in asset.warnings do
		local line = string.gsub(text, "%[%[", "\1")
		for _, color in { "%[accent%]", "%[lightgray%]", "%[%]" } do
			line = string.gsub(line, color, "")
		end
		line = string.gsub(string.gsub(line, "\1", "["), "%s*\n%s*", " ")
		table.insert(out, string.match(line, "^%s*(.-)%s*$") or line)
	end
	return out
end

-- Whether a sprite can be of something with one of these names: it is one of them, or has more behind it ("tin-wall-top", "slate1"),
-- or its type before it ("block-tin-wall-ui"). Upstream makes no other name of a content's.
local function isOf(words: { [string]: boolean }, sprite: string): boolean
	for _, whole in { sprite, string.match(sprite, "^%l+%-(.+)$") or sprite } do
		local word: string? = whole
		while word ~= nil do
			if words[word] or words[(string.gsub(word, "%d+$", ""))] then
				return true
			end
			word = string.match(word, "^(.+)%-[^%-]*$")
		end
	end
	return false
end

-- What world.packs() gives of the packs in it. read: these and those that are left out, for other planets.
local function told(all: { Pack }, read: { Pack }): { Loaded }
	local words: { [string]: boolean } = {}
	for _, pack in read do
		for word in pack.words do
			words[word] = true
		end
	end
	for _, type in ContentType.all do
		for _, content in Vars.content:getBy(type) do
			-- A map's own.
			if content.name ~= nil and string.sub(content.name, 1, #PREFIX) == PREFIX then
				words[string.sub(content.name, #PREFIX + 1)] = true
			end
		end
	end
	local out: { Loaded } = {}
	for i, pack in all do
		local warnings: { string } = {}
		for _, part in pack.parts do
			for _, text in warningsOf(part.asset) do
				table.insert(warnings, `{part.what}: {text}`)
			end
		end
		local lost: { string } = {}
		for sprite in pack.info.sprites do
			local name = string.sub(sprite, #PREFIX + 1)
			if not isOf(words, name) then
				table.insert(lost, name)
			end
		end
		table.sort(lost)
		for _, name in lost do
			table.insert(warnings, `the sprite {name}: nothing in the packs has this name, so it is never shown`)
		end
		out[i] = table.freeze({
			name = pack.info.name,
			planets = pack.info.planets,
			content = pack.info.content,
			sprites = pack.info.sprites,
			warnings = table.freeze(warnings),
		})
	end
	return table.freeze(out)
end

-- Loads the packs into the world that is being made, before its rules and its map, which can name what is in them. A
-- pack for other planets than those allowed (nil for all) is left out. Errors, naming the pack and the part, if anything
-- in one can't be.
--
-- A map's file has data assets of its own, and the game holds one set: loadMap loads that file, and the packs join its
-- assets as they are about to load, after the file's own. It is upstream's DataPatchLoadEvent that lets them. before is
-- called there too.
function Packs.load(texts: { string }, allowed: { string }?, loadMap: (() -> ())?, before: (() -> ())?): { Loaded }
	if type(texts) ~= "table" then
		fail("packs is a list of JSON texts")
	elseif #texts > Packs.MAX_PACKS then
		fail(`{#texts} packs, and {Packs.MAX_PACKS} are the most`)
	end
	local all: { Pack }, read: { Pack }, bytes = {}, {}, 0
	local names: { [string]: boolean }, owners: { [string]: string } = {}, {}
	for i, text in texts do
		local pack, why = tryParse(text)
		if pack == nil then
			return fail(`pack {i}: {why}`)
		end
		local info = pack.info
		bytes += info.bytes
		if names[info.name] then
			fail(`two packs are "{info.name}"`)
		end
		names[info.name] = true
		table.insert(read, pack)
		local wanted = info.planets == nil or allowed == nil
		for _, planet in info.planets or ({} :: { string }) do
			if Vars.content:planet(planet) == nil then
				fail(`pack {i}: no planet "{planet}"`)
			end
			wanted = wanted or table.find(allowed :: { string }, planet) ~= nil
		end
		if not wanted then
			continue
		end
		for _, piece in info.content do
			local called = `{piece.type}/{piece.name}`
			if owners[called] ~= nil then
				fail(`the packs "{owners[called]}" and "{info.name}" both have {called}`)
			end
			owners[called] = info.name
		end
		table.insert(all, pack)
	end
	if bytes > Packs.MAX_BYTES then
		fail(`the packs are {bytes} bytes together, and {Packs.MAX_BYTES} are the most`)
	end

	local assets = Seq.new()
	for _, pack in all do
		for _, part in pack.parts do
			assets:add(part.asset)
		end
	end
	if loadMap ~= nil then
		local clash: string?, audio: { [string]: boolean } = nil, {}
		local stop = Events.collect(function()
			Events.on(EventType.DataPatchLoadEvent, function(e: any)
				for _, asset in e.assets do
					if getmetatable(asset) == ContentAsset :: any then
						clash = clash or owners[`{asset.type.name}/{PREFIX}{asset.name}`]
					elseif asset:getType() == DataAssetType.sound or asset:getType() == DataAssetType.music then
						-- As DataAudioLoader names it.
						audio[PREFIX .. string.gsub(asset.name, " ", "_")] = true
					end
				end
				if clash == nil then
					e.assets:addAll(assets)
				end
				if before ~= nil then
					before()
				end
			end)
		end)
		local ok, thrown = (pcall :: any)(hearing, function(name: string): boolean
			return audio[name] == true
		end, loadMap)
		stop()
		if not ok then
			error(thrown, 0)
		elseif clash ~= nil then
			fail(`the map and the pack "{clash}" both have content of one type and name`)
		end
	elseif assets:isEmpty() then
		return told(all, read)
	else
		-- What is wrong is told by the error, or by World.packs.
		local level = Log.level
		Log.level = Log.LogLevel.none
		local ok, thrown = (pcall :: any)(hearing, function(): boolean
			return false
		end, function()
			SaveVersion.loadAssets(assets)
		end)
		Log.level = level
		if not ok then
			error(thrown, 0)
		end
	end

	local wrong: { string } = {}
	for _, pack in all do
		for _, part in pack.parts do
			local asset = part.asset
			-- Content that fails once it is made is taken out again, and only it knows.
			if asset.errored or asset.error or (asset.content ~= nil and asset.content:hasErrored()) then
				local texts_ = table.concat(warningsOf(asset), "; ")
				table.insert(wrong, `the pack "{pack.info.name}", {part.what}: {texts_}`)
			end
		end
	end
	if #wrong > 0 then
		fail(table.concat(wrong, "\n"))
	end
	for _, type in ContentType.all do
		local size = Vars.content:getBy(type).size
		if size > Packs.MAX_IDS then
			fail(`the packs bring {type.name}s to {size}, and {Packs.MAX_IDS} are the most`)
		end
	end
	return told(all, read)
end

return table.freeze(Packs)
