--!strict
-- Rodustry: original file (GPL-3.0).
-- A data pack's images in the atlas, against Java's (data/upstream/vectors/images-*.json, from
-- tools/extract/VectorsImages.java): random runs on a DataImagePacker, a DataManager that makes the sprites of new
-- content, and what ContentParser finds by name with a client's atlas and files. The images have made-up pixels, the same on both sides, and every texture is compared by its pixels.
local assert = require("../../assert")
local fs = require("@lune/fs")
local images = require("../../images")
local json = require("../../../tools/json")
local patches = require("../../patches")
local AssetManager = require("../../../src/core/arc/assets/AssetManager")
local Class = require("../../../src/core/java/Class")
local ContentAsset = require("../../../src/core/mod/data/ContentAsset") :: any
local ContentParser = require("../../../src/core/mod/ContentParser")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core") :: any
local CRC32 = require("../../../src/core/java/CRC32")
local DataImagePacker = require("../../../src/core/mod/DataImagePacker") :: any
local DataManager = require("../../../src/core/mod/DataManager")
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local FileSystem = require("../../../src/core/java/FileSystem")
local Fi = require("../../../src/core/arc/files/Fi")
local FileTree = require("../../../src/core/core/FileTree")
local Icon = require("../../../src/core/gen/Icon")
local ImageAsset = require("../../../src/core/mod/data/ImageAsset")
local JsonValue = require("../../../src/core/arc/util/serialization/JsonValue")
local Loadouts = require("../../../src/core/content/Loadouts") :: any
local Log = require("../../../src/core/arc/util/Log")
local Music = require("../../../src/core/arc/audio/Music")
local Num = require("../../../src/core/java/Num")
local Pixmap = require("../../../src/core/arc/graphics/Pixmap")
local PixmapIO = require("../../../src/core/arc/graphics/PixmapIO")
local Schematic = require("../../../src/core/game/Schematic") :: any
local Schematics = require("../../../src/core/game/Schematics") :: any
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local Sound = require("../../../src/core/arc/audio/Sound")
local Sounds = require("../../../src/core/gen/Sounds") :: any
local Sprites = require("../../../src/view/Sprites")
local StringMap = require("../../../src/core/arc/struct/StringMap")
local Texture = require("../../../src/core/arc/graphics/Texture") :: any
local TextureAtlas = require("../../../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegionDrawable = require("../../../src/core/arc/scene/style/TextureRegionDrawable")
local Throwable = require("../../../src/core/java/Throwable")
local Vars = require("../../../src/core/Vars") :: any

local happened: { string } = {}
local posted: { () -> () } = {}

-- VectorsImages.plain. What indexes a null in Java, and so throws a NullPointerException, is Luau's own error here.
local function plain(text: string): string
	text =
		string.gsub(text, "java%.lang%.RuntimeException: [^\n]*attempt to index nil", "java.lang.NullPointerException")
	text = string.gsub(string.split(text, "\n")[1], "Time to pack: .*ms", "Time to pack: ?ms")
	local _, last = string.find(text, "Exception", 1, true)
	return if last == nil then text else string.sub(text, 1, last)
end

-- A test with files in memory, and with the game's content if it wants that.
local function withFiles(test: () -> (), content: boolean): () -> ()
	return function()
		local files = FileSystem.current
		FileSystem.current = FileSystem.memory()
		local atlasBefore, logger, useColors, headless = Core.atlas, Log.logger, Log.useColors, Vars.headless
		local restore = if content then patches.launch() else function() end
		if content then
			Vars.content:init()
		else
			Vars.init()
		end
		local settings, app, level = Core.settings, Core.app, Log.level
		local size, mobile, dataDirectory = Vars.maxTextureSize, Vars.mobile, Vars.dataDirectory
		Core.settings = Settings.new()
		Core.app = {
			isDesktop = function()
				return true
			end,
			post = function(_: any, run: () -> ())
				table.insert(posted, run)
			end,
		}
		Log.level = Log.LogLevel.debug
		Log.useColors = false
		Log.logger = function(kind: any, text: string)
			table.insert(happened, `{kind.name}: {plain(text)}`)
		end
		table.clear(happened)
		table.clear(posted)
		local ok, thrown = true, nil :: any
		-- What the test's items listen for goes with them.
		Events.collect(function()
			Events.on(EventType.TextureStreamEvent, function(e: any)
				table.insert(happened, "streamed " .. e.name)
			end)
			ok, thrown = pcall(test)
		end)()
		Log.level = level
		Core.settings, Core.app = settings, app
		Vars.maxTextureSize, Vars.mobile, Vars.dataDirectory = size, mobile, dataDirectory
		FileSystem.current = files
		restore()
		Core.atlas, Log.logger, Log.useColors, Vars.headless = atlasBefore, logger, useColors, headless
		if not ok then
			error(thrown, 0)
		end
	end
end

-- VectorsImages.file: what an image's file is.
local function file(width: number, height: number, seed: number, kind: string): buffer
	local png = PixmapIO.writePngBytes(images.image(width, height, seed, 1))
	if kind == "short" or kind == "tiny" then
		local cut = buffer.create(if kind == "short" then 30 else 11)
		buffer.copy(cut, 0, png, 0, buffer.len(cut))
		return cut
	elseif kind == "flat" then
		buffer.fill(png, 16, 0, 4)
	elseif kind == "text" then
		return buffer.fromstring("not an image, but a text")
	end
	return png
end

local function asset(path: string, width: number, height: number, seed: number, kind: string): any
	local out = ImageAsset.new()
	out:setPath(path)
	if kind == "missing" then
		out:setHash(buffer.create(32))
	else
		out:updateData(file(width, height, seed, kind))
	end
	return out
end

local crcs: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any

local function crc(pixmap: any): number
	local pixels = pixmap.pixels
	if crcs[pixels] == nil then
		crcs[pixels] = CRC32.of(pixels)
	end
	return crcs[pixels]
end

-- A texture's text: of one the game has, its name.
local own: { [any]: boolean } = {}
local function textOf(texture: any): string
	if own[texture] then
		return texture.name
	elseif texture:isDisposed() then
		return "disposed"
	end
	return `{texture.width}x{texture.height} {texture:getMinFilter().name} {crc(texture.image)}`
end

local function regions(all: boolean): any
	local out = {}
	for _, entry in Core.atlas:getRegionMap() do
		local name, r = entry.key, entry.value
		if all or string.sub(name, 1, 3) == "dp-" then
			table.insert(
				out,
				{
					name,
					textOf(r.texture),
					r:getX(),
					r:getY(),
					r.width,
					r.height,
					r.offsetX,
					r.offsetY,
					r.originalWidth,
					r.originalHeight,
					r.splits,
				} :: { any }
			)
		end
	end
	table.sort(out, function(a, b)
		return a[1] < b[1]
	end)
	return out
end

local function atlas(): any
	local textures, drawables = {}, {}
	for _, texture in Core.atlas:getTextures() do
		table.insert(textures, textOf(texture))
	end
	for _, entry in Core.atlas:getDrawables() do
		table.insert(drawables, entry.key)
	end
	table.sort(textures)
	table.sort(drawables)
	return { textures, regions(true), drawables }
end

local ops: { [string]: (any, any) -> () } = {
	pack = function(packer, args)
		local all = Seq.new()
		for _, a in args do
			all:add(asset(a[1], a[2], a[3], a[4], a[5]))
		end
		packer:pack(all)
	end,
	unload = function(packer)
		packer:unload()
	end,
	add = function(packer, a)
		packer:addTexture(a[1], file(a[2], a[3], a[4], a[5]))
	end,
	remove = function(packer, name)
		packer:removeTextureQueued(name)
	end,
	post = function()
		local all = table.clone(posted)
		table.clear(posted)
		for _, run in all do
			run()
		end
	end,
	drawable = function(_, name)
		Core.atlas:drawable(name)
	end,
}

local tests: { [string]: () -> () } = {}

for i, run in json.decode(fs.readFile("data/upstream/vectors/images-packer.json")) do
	tests[`run {i} of packing images does as Java's`] = withFiles(function()
		Core.atlas = TextureAtlas.new()
		local page = Texture.new(images.image(200, 160, i - 1, 1))
		Core.atlas:addRegion("error", page, 0, 0, 8, 8)
		Core.atlas:setErrorRegion("error")
		Core.atlas:addRegion("data-patch-reserved-env", page, 40, 30, 90 + (i - 1) * 5, 100)
		Vars.maxTextureSize = run.size
		Vars.mobile = run.mobile
		Core.settings:put("linear", run.linear)
		local packer = DataImagePacker.new()
		for n, step in run.steps do
			table.clear(happened)
			ops[step[1]](packer, step[2])
			local at = `step {n}, {step[1]}`
			assert.equal(happened, step[3], at)
			assert.equal(atlas(), step[4], at)
		end
	end, false)
end

-- What VectorsImages.pack and drawn make.
local function pack(later: boolean): any
	local item, block, unit = ContentType.item, ContentType.block, ContentType.unit
	local all = Seq.new()
	for _, one in
		{
			{ "tin", item, `hardness: {if later then 4 else 3}\nframes: 3\ntransitionFrames: 2` },
			{ "plain", item, "hardness: 1" },
			{ "goo", ContentType.liquid, "color: ff0000" },
			{ "dizzy", ContentType.status, "color: 00ff00\nspeedMultiplier: 0.5" },
			{ "bigwall", block, "type: Wall\nsize: 2\nrequirements: {copper: 3}" },
			{
				"gun",
				block,
				"type: ItemTurret\nsize: 2\nhealth: 100\nammo: {copper: {type: BasicBulletType, damage: 9}}",
			},
			{ "moss", block, "type: Floor\nvariants: 2" },
			{ "seam", block, "type: OreBlock\nvariants: 2\nitemDrop: copper" },
			{ "wide", item, "frames: 1\ntransitionFrames: 1" },
			{ "snap", item, "frames: 1\ntransitionFrames: 1" },
			{ "bad", item, "{hardness: [}" },
			{
				"bug",
				unit,
				"type: legs\nlegCount: 4\nweapons: [\n{\nname: dp-buggun\nmirror: true\nbullet: {damage: 1}\n}\n]",
			},
			{
				"ship",
				unit,
				"type: flying\nweapons: [\n{\nname: dp-shipgun\ntop: false\nmirror: false\nbullet: {damage: 1}\n}\n]",
			},
		} :: { { any } }
	do
		if not (later and one[1] == "plain") then
			all:add(ContentAsset.new(one[1] .. ".json", one[2], one[3]))
		end
	end
	return all
end

local SPRITES = {
	"tin.png 32 32",
	"tin1.png 32 32",
	"tin2.png 32 32",
	"tin3.png 32 32",
	"goo.png 32 32",
	"dizzy.png 24 24",
	"blocks/bigwall.png 64 64",
	"blocks/bigwall-team.png 64 64",
	"blocks/gun.png 64 64",
	"blocks/block-2.png 64 64",
	"blocks/environment/moss1.png 32 32",
	"blocks/environment/moss2.png 32 32",
	"blocks/environment/moss-edge.png 96 96",
	"blocks/environment/seam1.png 32 32",
	"blocks/environment/seam2.png 32 32",
	"wide1.png 2001 3",
	"snap1.png 4 4",
	"snap.png 8 8",
	"units/bug.png 48 50",
	"units/bug-cell.png 48 50",
	"units/bug-leg.png 30 12",
	"units/bug-base.png 20 20",
	"units/bug-foot.png 10 10",
	"units/buggun.png 20 24",
	"units/ship.png 40 40",
	"units/shipgun.png 16 20",
	"units/ship-cell.png 40 40",
	"broken.png 4 4",
}

local function drawn(): any
	local all = Seq.new()
	for i, sprite in SPRITES do
		local parts = string.split(sprite, " ")
		local kind = if parts[1] == "broken.png" or parts[1] == "snap1.png" then "text" else "png"
		all:add(asset(parts[1], tonumber(parts[2]) :: number, tonumber(parts[3]) :: number, (i - 1) * 7, kind))
	end
	return all
end

local function icon(region: any): string?
	return if region ~= nil and TextureAtlas.AtlasRegion.instanceOf(region) then region.name else nil
end

local seen: { [string]: string } = {}
local function contentState(name: string, data: any): any
	local all, made, warnings = {}, {}, {}
	for _, image in data:getImages() do
		local key = image:getFullPath() .. tostring(image.hash)
		if seen[key] == nil then
			local ok, pixmap: any = pcall(function()
				return Pixmap.new(image:getCacheFile())
			end)
			seen[key] = if ok then `{pixmap.width}x{pixmap.height} {crc(pixmap)}` else ""
		end
		table.insert(all, { image.path, seen[key] })
	end
	for _, type_ in ContentAsset.loadableContent do
		for _, c in Vars.content:getBy(type_) do
			if c.name ~= nil and string.sub(c.name, 1, 3) == "dp-" then
				local color = if type_ == ContentType.block then c.mapColor:rgba() else nil
				if color ~= nil and color >= 0x80000000 then
					color -= 0x100000000
				end
				table.insert(made, { c.name, icon(c.fullIcon), icon(c.uiIcon), color } :: { any })
			end
		end
	end
	for _, one in data:getContent() do
		local list = {}
		for _, w in one.warnings do
			table.insert(list, plain(w))
		end
		table.insert(warnings, list)
	end
	return { name, table.clone(happened), all, made, warnings, regions(false) } :: { any }
end

tests["the sprites made of a pack's content are Java's"] = withFiles(function()
	Core.atlas = Sprites.atlas()
	table.clear(own)
	for _, texture in Core.atlas:getTextures() do
		own[texture] = true
	end
	Vars.headless = false
	Vars.maxTextureSize = 512
	Vars.dataDirectory = Fi.new("data")
	local steps = json.decode(fs.readFile("data/upstream/vectors/images-content.json"))
	local at = 0
	local data = DataManager.new()
	local function step(name: string)
		at += 1
		local got, want = contentState(name, data), steps[at]
		for part, what in { "name", "log", "images", "icons", "warnings", "regions" } do
			assert.equal(got[part], want[part], `step {at}, {name}: {what}`)
		end
		table.clear(happened)
	end

	data:load(drawn():addAll(pack(false)))
	step("load")
	data:regenerateContentSprites(false)
	step("generate")
	data:regenerateContentSprites(false)
	step("generate")
	data:regenerateContentSprites(true)
	step("force")
	data:load(Seq.new():addAll(data:getImages()):addAll(pack(true)))
	step("change")
	data:regenerateContentSprites(false)
	step("generate")
	data:reloadImages(data:getImages():copy():removeAll(function(i: any): boolean
		return not i:isGenerated()
	end))
	step("generated only")
	data:load(Seq.new():addAll(data:getImages()))
	data:regenerateContentSprites(false)
	step("no content")
	data:regenerateContentSprites(true)
	step("force")
	data:unload()
	step("unload")
	Vars.headless = true
	-- Without the turret: a server has no regions, so its icons throw in Java, where the port's find that they aren't
	-- there (DrawTurret.icons).
	data:load(drawn():addAll(pack(false):removeAll(function(a: any): boolean
		return a.path == "gun.json"
	end)))
	data:regenerateContentSprites(true)
	step("headless")
	local files = {}
	for _, one in Vars.dataDirectory:child("assets/sprites/generated"):list() do
		table.insert(files, one:name())
	end
	table.sort(files)
	assert.equal(files, steps[at + 1])
	assert.equal(#steps, at + 1)
	data:unload()
end, true)

local function described(value: any): string
	if value == nil then
		return "null"
	elseif TextureAtlas.AtlasRegion.instanceOf(value) then
		return `{value.name} {Num.floatToString(value.scale)}`
	elseif getmetatable(value) == Schematic then
		local from = if value.file == nil then "" else value.file:name()
		return `{value:name()} {value.width}x{value.height} {value.tiles.size} {from}`
	elseif value == Sounds.none or value == Sounds.shoot then
		return if value == Sounds.none then "none" else "shoot"
	end
	return if getmetatable(value) == Sound then "Sound" elseif getmetatable(value) == Music then "Music" else "?"
end

tests["sprites, sounds, music and schematics by name are Java's"] = withFiles(function()
	Core.atlas = Sprites.atlas()
	Vars.headless = false
	local drawn = TextureAtlas.AtlasRegion.new(Texture.new(images.image(32, 32, 1, 1)), 0, 0, 32, 32)
	drawn.name = "drawn"
	Icon.icons:put("some", TextureRegionDrawable.new(drawn))
	local tree, assets = Vars.tree, Core.assets
	Vars.tree = FileTree.new()
	for _, name in { "schematics/one.msch", "sounds/beep.ogg", "music/tune.mp3" } do
		local at = Fi.new("data"):child(name)
		if name == "schematics/one.msch" then
			Schematics.write(Schematic.new(Loadouts.basicShard.tiles, StringMap.new(), 3, 3), at)
		else
			at:writeString("sound")
		end
		Vars.tree:addFile(name, at)
	end
	local failures = {}
	local parser: any
	for i, case in json.decode(fs.readFile("data/upstream/vectors/images-values.json")) do
		if parser == nil or parser.allowAssetLoading ~= case[3] then
			Core.assets = AssetManager.new(Vars.tree)
			parser = ContentParser.new()
			parser.allowAssetLoading = case[3]
		end
		table.clear(happened)
		local ok, value: any = pcall(function()
			return described(parser:getJson():readValue(Class.forName(case[1]), JsonValue.newString(case[2])))
		end)
		if not ok then
			value = Throwable.of(value).className
		end
		local same, why: any = pcall(
			assert.equal,
			{ value, happened, Core.assets:getQueuedAssets() } :: { any },
			{ case[4], case[5], case[6] }
		)
		if not same then
			table.insert(failures, `case {i}, {case[2]}: {why}`)
		end
	end
	Icon.icons:clear()
	Vars.tree, Core.assets = tree, assets
	assert.equal(table.concat(failures, "\n"), "")
end, true)

return tests
