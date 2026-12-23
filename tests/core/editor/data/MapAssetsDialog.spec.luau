--!strict
-- Rodustry: original file (GPL-3.0).
-- mindustry.editor.data, FileChooser and ZipOutputStream against Java's: data/upstream/vectors/save-editor.json, from
-- tools/extract/VectorsSavesEditor.java, whose cases and steps these are. After every step the whole scene is compared,
-- and what the interface, the file chooser, the clipboard and the sounds were asked.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local dialogs = require("../../../dialogs")
local json = require("../../../../tools/json")
local patches = require("../../../patches")
local scenes = require("../../../scenes")
local AssetManager = require("../../../../src/core/arc/assets/AssetManager")
local AudioBus = require("../../../../src/core/arc/audio/AudioBus")
local BorderImage = require("../../../../src/core/ui/BorderImage")
local BundleAsset = require("../../../../src/core/mod/data/BundleAsset")
local Button = require("../../../../src/core/arc/scene/ui/Button")
local ContentAsset = require("../../../../src/core/mod/data/ContentAsset")
local ContentType = require("../../../../src/core/ctype/ContentType")
local Core = require("../../../../src/core/arc/Core") :: any
local DataAssetType = require("../../../../src/core/mod/data/DataAssetType") :: any
local DataManager = require("../../../../src/core/mod/DataManager")
local Dialog = require("../../../../src/core/arc/scene/ui/Dialog")
local Fi = require("../../../../src/core/arc/files/Fi")
local FileChooser = require("../../../../src/core/ui/FileChooser")
local FileChooserDialog = require("../../../../src/core/ui/dialogs/FileChooserDialog")
local FileSystem = require("../../../../src/core/java/FileSystem")
local Group = require("../../../../src/core/arc/scene/Group")
local I18NBundle = require("../../../../src/core/arc/util/I18NBundle")
local Icon = require("../../../../src/core/gen/Icon") :: any
local Image = require("../../../../src/core/arc/scene/ui/Image")
local ImageAsset = require("../../../../src/core/mod/data/ImageAsset")
local ItemModule = require("../../../../src/core/world/modules/ItemModule") :: any
local Label = require("../../../../src/core/arc/scene/ui/Label")
local Log = require("../../../../src/core/arc/util/Log")
local MapAssetsDialog = require("../../../../src/core/editor/data/MapAssetsDialog")
local MockFiles = require("../../../../src/core/arc/mock/MockFiles")
local Music = require("../../../../src/core/arc/audio/Music")
local MusicAsset = require("../../../../src/core/mod/data/MusicAsset")
local Obj = require("../../../../src/core/java/Obj")
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local OS = require("../../../../src/core/arc/util/OS") :: any
local PatchAsset = require("../../../../src/core/mod/data/PatchAsset")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Slider = require("../../../../src/core/arc/scene/ui/Slider")
local Sound = require("../../../../src/core/arc/audio/Sound")
local SoundAsset = require("../../../../src/core/mod/data/SoundAsset")
local Streams = require("../../../../src/core/arc/util/io/Streams")
local Strings = require("../../../../src/core/arc/util/Strings")
local TextButton = require("../../../../src/core/arc/scene/ui/TextButton")
local TextField = require("../../../../src/core/arc/scene/ui/TextField")
local Throwable = require("../../../../src/core/java/Throwable")
local Time = require("../../../../src/core/arc/util/Time")
local Tooltip = require("../../../../src/core/arc/scene/ui/Tooltip")
local Vars = require("../../../../src/core/Vars") :: any
local ZipOutputStream = require("../../../../src/core/java/ZipOutputStream")

local DIR = "/tmp/files"
local dir = Fi.new(DIR)
-- Where the game's own file chooser looks, and what is there.
local PICK = "/tmp/rodustry-pick"
local PICKED = { "deep/x.png", "One.PNG", "note.txt", "two.jpg", "z.json" }

local vectors: any = nil

local function hexToBuffer(hex: string): buffer
	return buffer.fromstring((string.gsub(hex, "..", function(byte)
		return string.char(tonumber(byte, 16) :: number)
	end)))
end

local function bufferToHex(bytes: buffer): string
	return (string.gsub(buffer.tostring(bytes), ".", function(c)
		return string.format("%02x", string.byte(c))
	end))
end

-- The vectors with each step's tree as tests/dialogs.luau has it: the file has an element as [i, children...], where
-- elements[i + 1] is the element, or as 0 where it is the step before's.
local function load(): any
	if vectors ~= nil then
		return vectors
	end
	vectors = json.decode(fs.readFile("data/upstream/vectors/save-editor.json"))
	local function whole(packed: any): any
		if packed == 0 then
			return 0
		end
		local node = table.clone(vectors.elements[packed[1] + 1])
		if node.children ~= nil then
			node.children = {}
			for i = 2, #packed do
				node.children[i - 1] = whole(packed[i])
			end
		end
		return node
	end
	for _, steps in vectors.cases do
		for _, step in steps do
			step[3] = whole(step[3])
		end
	end
	return vectors
end

local function tell(what: string)
	what = string.gsub(what, "patch%-[%x-]+%.json", "patch-?.json")
	dialogs.tell((string.gsub(string.gsub(what, DIR, ""), "\n", "/")))
end

-- What the steps go on with.
local clipboard: string? = nil
local asked: any = nil
local confirm: (() -> ())? = nil
local input: ((string) -> ())? = nil
local loading: { () -> () } = {}
local audio: { [string]: any } = {}

local ui: any = {
	loadAnd = function(_, call: () -> ())
		tell("load")
		call()
	end,
	showConfirm = function(_, text: string, confirmed: () -> ())
		tell("confirm " .. text)
		confirm = confirmed
	end,
	showInfo = function(_, info: string)
		tell("info " .. info)
	end,
	showInfoFade = function(_, info: string)
		tell("fade " .. info)
	end,
	showErrorMessage = function(_, text: string)
		tell("error " .. text)
	end,
	showException = function(_, a: any, b: any)
		if b == nil then
			tell("exception " .. Strings.getSimpleMessage(a))
		else
			tell(`exception {a} {Strings.getSimpleMessage(b)}`)
		end
	end,
	showTextInput = function(_, title: string, text: string, length: number, def: string, confirmed: (string) -> ())
		tell(`input {title} {text} {length} {def}`)
		input = confirmed
	end,
	editor = {
		rebuildBlockSelection = function()
			tell("blocks")
		end,
	},
}

local platform = {
	showFileChooser = function(_, params: any)
		tell(
			`chooser {params.openField} {params.allowMultiple} {params.titleField} {params.fileName} {table.concat(
				params.extensionsField,
				","
			)}`
		)
		asked = params
	end,
	shareFile = function(_, file: any)
		tell("share " .. file:path())
	end,
}

-- What the game asks of a sound or a tune.
local Beep: any = setmetatable({}, Sound :: any)
Beep.__index = Beep
function Beep.valid(self: any): boolean
	return self.isValid
end
function Beep.isLazy(self: any): boolean
	return self.lazy
end
function Beep.countPlaying(self: any): number
	return self.playing
end
function Beep.getLength(_self: any): number
	return 75.5
end
function Beep.play(self: any, bus: any): number
	tell(`play {self.name} {bus == Vars.control.sound.uiBus}`)
	self.playing += 1
	return 1
end
function Beep.stop(self: any)
	tell("stop " .. self.name)
	self.playing = 0
end
function Beep.checkLazyLoad(self: any, complete: () -> ())
	tell("lazy " .. self.name)
	table.insert(loading, function()
		self.lazy, self.isValid = false, true
		complete()
	end)
end

-- 1980-01-01, the first time a zip can hold, which the recorder gives every entry of Java's.
local ZIP_START = 315532800000

local Tune: any = setmetatable({}, Music :: any)
Tune.__index = Tune
Tune.valid = Beep.valid
Tune.countPlaying = Beep.countPlaying
Tune.stop = Beep.stop
function Tune.isPlaying(self: any): boolean
	return self.playing > 0
end
function Tune.getLength(_self: any): number
	return 130.25
end
function Tune.getPosition(self: any): number
	return self.at
end
function Tune.setPosition(self: any, position: number)
	tell(`seek {self.name} {scenes.bits(position)}`)
	self.at = position
end
function Tune.play(self: any)
	tell("play " .. self.name)
	self.playing = 1
end

-- The game's data assets, with what draws only told.
local Data: any = setmetatable({}, DataManager :: any)
Data.__index = Data
function Data.regenerateContentSprites(_self: any, forcePack: boolean)
	tell(`sprites {forcePack}`)
end
function Data.reloadImages(self: any, images: any)
	tell(`images {images == self:getImages()}`)
end

-- Steps ---------------------------------------------------------------------------------------------------------------

local function top(): any
	local all = Core.scene.root:getChildren()
	for i = all.size - 1, 0, -1 do
		if Obj.instanceOf(all:get(i), Dialog) then
			return all:get(i)
		end
	end
	return nil
end

local function each(e: any, cons: (any) -> ())
	cons(e)
	if Obj.instanceOf(e, Group) then
		for _, child in e:getChildren() do
			each(child, cons)
		end
	end
end

-- The k-th of the elements in the dialog on top that are such, "what#k", from 0.
local function find(what: string, is: (any, string) -> boolean): any
	local name, k = string.match(what, "^(.*)#(%d+)$")
	local want = name or what
	local found = {}
	each(top(), function(e)
		if is(e, want) then
			table.insert(found, e)
		end
	end)
	return found[(tonumber(k) or 0) + 1] or error(`only {#found} of {what}`)
end

local function isButton(button: any, what: string): boolean
	if not Obj.instanceOf(button, Button) then
		return false
	end
	local icon = string.match(what, "^Icon%.(.*)$")
	local has = false
	each(button, function(e)
		if icon == nil and Obj.instanceOf(e, Label) then
			has = has or string.find(Obj.toString(e:getText()), what, 1, true) ~= nil
		elseif icon ~= nil and Obj.instanceOf(e, Image) then
			has = has or e:getDrawable() == Icon[icon]
		end
	end)
	return has
end

local function is(class: any): (any) -> boolean
	return function(e)
		return Obj.instanceOf(e, class)
	end
end

local function sha(bytes: buffer): string
	return bufferToHex(Streams.sha256(bytes))
end

local ops: { [string]: (string) -> () } = {
	settle = function()
		for _ = 1, 5 do
			Core.scene:act(0.5)
		end
	end,
	frame = function()
		Core.scene:act(0.10000000149011612)
		Core.scene:draw()
	end,
	press = function(v)
		find(v, isButton):fireClick()
	end,
	picture = function(v)
		find(v, is(BorderImage)):fireClick()
	end,
	typed = function(v)
		Core.scene:setKeyboardFocus(find("#0", is(TextField)))
		for _, c in { string.byte(v, 1, -1) } do
			Core.scene:keyTyped(c)
		end
	end,
	erase = function(v)
		Core.scene:setKeyboardFocus(find("#0", is(TextField)))
		for _ = 1, tonumber(v) :: number do
			Core.scene:keyTyped(8)
		end
	end,
	slide = function(v)
		find("#0", is(Slider)):setValue(tonumber(v))
	end,
	clip = function(v)
		clipboard = if v == "null" then nil else (string.gsub(v, "/", "\n"))
	end,
	choose = function(v)
		local files = {}
		for name in string.gmatch(v, "[^,]+") do
			table.insert(files, dir:child(name))
		end
		Time.setMillis(ZIP_START)
		asked:handleChooseResult(files)
	end,
	yes = function()
		(confirm :: any)()
	end,
	input = function(v)
		(input :: any)(v)
	end,
	loaded = function()
		while #loading > 0 do
			(table.remove(loading, 1) :: () -> ())()
		end
	end,
	playing = function(v)
		audio[v].playing = 0
	end,
	at = function(v)
		audio.song.at = tonumber(v)
	end,
	broken = function(v)
		audio[v].isValid = false
	end,
	mobile = function(v)
		Vars.mobile = v == "true"
	end,
	android = function(v)
		OS.isAndroid = v == "true"
	end,
	ios = function(v)
		Vars.ios = v == "true"
	end,
	read = function(v)
		tell(dir:child(v):readString())
	end,
	hash = function(v)
		local bytes = dir:child(v):readBytes()
		tell(`{buffer.len(bytes)} {sha(bytes)}`)
	end,
	data = function()
		for _, type in DataAssetType.all do
			for _, a in Vars.state.data:getAssets(type) do
				local bytes = if a:isAlwaysEmbedded()
					then a:getData()
					elseif a:getCacheFile() == nil then buffer.create(0)
					else a:getCacheFile():readBytes()
				tell(`{type.name}:{a.name}:{a.path}:{string.sub(sha(bytes), 1, 8)}`)
				if type == DataAssetType.patch then
					tell(tostring(a.warnings.size))
				elseif type == DataAssetType.content then
					tell(`{a.warnings.size} {a.errored} {a.type.name}`)
				end
			end
		end
	end,
	tips = function()
		local listeners, at = 0, 0
		each(top(), function(e)
			listeners += e:getListeners().size
			for _, listener in e:getListeners() do
				if Obj.instanceOf(listener, Tooltip) then
					each(listener.container, function(x)
						if Obj.instanceOf(x, Label) then
							tell(`{at}:{Obj.toString(x:getText())}`)
						end
					end)
				end
			end
			at += 1
		end)
		tell(tostring(listeners))
	end,
	uiicon = function(v)
		local at = string.split(v, ",")
		local u = Vars.state.data:getContent():find(function(a)
			return a.name == at[1]
		end).content
		u.uiIcon = Core.atlas:find(at[2])
		u.fullIcon = Core.atlas:find(at[3])
	end,
	arrays = function()
		tell(`{ItemModule.empty:length()} {Vars.content:items().size}`)
	end,
	starts = function(v)
		audio[v].playing = 1
	end,
	has = function(v)
		local at = string.split(v, ",")
		tell(`{v} {Vars.content:getByName((ContentType :: any)[at[1]], at[2]) ~= nil}`)
	end,
	drawable = function(v)
		Core.atlas:drawable(v)
	end,
	region = function(v)
		tell(`{v} {Core.atlas:getRegionMap():containsKey(v)} {Core.atlas:getDrawables():containsKey(v)}`)
	end,
	ask = function(v)
		local at = string.split(v, "|")
		local extensions = if at[2] == "" then {} else string.split(at[2], ",")
		local params = if at[1] == "open" then FileChooser.open(extensions) else FileChooser.save(extensions)
		if at[3] ~= "" then
			params:title(at[3])
		end
		if at[4] ~= "" then
			params:name(at[4])
		end
		local ok, thrown = pcall(function(): any
			if at[5] == "one" then
				params:submit(function(f)
					tell("one " .. f:name())
				end)
			else
				params:submitMulti(function(all)
					for _, f in all do
						tell("many " .. f:name())
					end
				end)
			end
			return nil
		end)
		if not ok then
			tell(Throwable.of(thrown):toString())
		end
	end,
	fallback = function(v)
		local at = string.split(v, "|")
		local extensions = string.split(at[3], ",")
		FileChooserDialog.setLastDirectory(Fi.new(PICK))
		local params = if at[1] == "save" then FileChooser.save(extensions) else FileChooser.open(extensions)
		params:title(at[2])
		if at[1] == "many" then
			params.multipleHandler = function(all: { any })
				for _, f in all do
					tell("many " .. f:path())
				end
			end
		else
			params.handler = function(f: any)
				tell("one " .. f:path())
			end
		end
		FileChooser.showFallbackFileChooser(params)
	end,
	file = function(v)
		dialogs.nth(TextButton, tonumber(v) :: number):fireClick()
	end,
	export = function(v)
		local at = string.split(v, "|")
		FileChooser.export(at[1], at[2], function(f)
			if at[3] == "" then
				error("IOException: no", 0)
			end
			f:writeString(at[3])
		end)
	end,
}

-- The step's name is an op's and what it works on.
local STEPS: any = setmetatable({}, {
	__index = function(_, step: string): any
		local name, rest = string.match(step, "^(%S+) ?(.*)$")
		local op = ops[name :: string]
		return if op == nil
			then nil
			else function()
				op(rest :: string)
			end
	end,
})

-- Cases ---------------------------------------------------------------------------------------------------------------

local function made(asset: any, path: string, file: string?): any
	asset:setPath(path)
	if file == nil then
		asset:setHash(buffer.create(32))
	else
		asset:updateData(hexToBuffer(vectors.files[file]))
	end
	return asset
end

local function content(name: string, type: any, data: string): any
	return ContentAsset.new(name .. ".json", type, data)
end

local function sound(name: string, class: any, valid: boolean, lazy: boolean)
	local source = setmetatable({ name = name, isValid = valid, lazy = lazy, playing = 0, at = 0 }, class) :: any
	audio[name] = source
	Core.assets:addAsset("dp-" .. name, if class == Beep then Sound else Music, source)
end

-- Plays a case in a headless game with the base content, in files of its own, then puts back what that set.
local function case(name: string, build: () -> any, before: (() -> ())?): () -> ()
	return function()
		load()
		local system, files, assets = FileSystem.current, Core.files, Core.assets
		local millis = Time.millis()
		local fields =
			{ "ui", "control", "platform", "tmpDirectory", "mobile", "ios", "assetCache", "assetCacheDirectory" }
		local kept = {}
		for _, field in fields do
			kept[field] = Vars[field]
		end
		FileSystem.current = FileSystem.memory()
		local restore = patches.launch()
		local millis = Time.millis()
		Time.setMillis(ZIP_START)
		local ok, thrown = xpcall(function()
			Vars.content:init()
			for file, hex in vectors.files do
				dir:child(file):writeBytes(hexToBuffer(hex))
			end
			for _, file in PICKED do
				Fi.new(PICK):child(file):writeString("a")
			end
			local places: any = setmetatable({}, MockFiles)
			places.__index = places
			function places.localString(_: any, path: string): any
				return dir:child("local"):child(path)
			end
			function places.getExternalStoragePath(_: any): string
				return PICK .. "/deep"
			end
			Vars.platform, Vars.tmpDirectory = platform, dir:child("tmp")
			Vars.control = {
				sound = {
					uiBus = AudioBus.new(),
					keepSilent = function()
						tell("silent")
					end,
				},
			}
			clipboard, asked, confirm, input = nil, nil, nil, nil
			table.clear(loading)
			table.clear(audio)
			dialogs.play(name, function()
				function scenes.app.getClipboardText(_: any): string?
					return clipboard
				end
				function scenes.app.setClipboardText(_: any, text: string)
					tell("clipboard " .. text)
					clipboard = text
				end
				function scenes.app.openURI(_: any, uri: string): boolean
					tell("open " .. uri)
					return true
				end
				Core.files = setmetatable({}, places)
				Vars.ui = ui
				Log.logger = function(level: any, text: string)
					tell(`{level.name} {string.match(text, "^[^\n]*")}`)
				end
				Core.assets = AssetManager.new()
				Core.bundle = I18NBundle.createEmptyBundle()
				local map = ObjectMap.new()
				for key, text in vectors.bundle do
					map:put(key, text)
				end
				Core.bundle:setProperties(map)
				Vars.state.data = setmetatable(DataManager.new() :: any, Data)
				Vars.state.data:load(build())
				if before ~= nil then
					before()
				end
				dialogs.all = { MapAssetsDialog.new() }
			end, STEPS, vectors)
		end, function(raised: any): any
			return `{raised}\n{debug.traceback()}`
		end)
		Vars.state.data:unload()
		restore()
		FileSystem.current, Core.files, Core.assets = system, files, assets
		OS.isAndroid = false
		Time.setMillis(millis)
		FileChooserDialog.homeDirectory, FileChooserDialog.lastDirectory = nil, nil
		for _, field in fields do
			Vars[field] = kept[field]
		end
		if not ok then
			error(thrown, 0)
		end
	end
end

return {
	["patches are added, replaced, shown and removed as Java's are"] = case("patches", function()
		return Seq.with(
			PatchAsset.new(
				"name: Abc\nitem.copper.hardness: 9\nitem: {lead: {flammability: 2, hardness: 4}}\n\tblock: {}"
			),
			PatchAsset.new("item.lead.hardness: 3"),
			PatchAsset.new("name: bad\nitem.copper.nope: 1\nitem.nothing.x:\t2")
		)
	end),

	["content is added, replaced, exported and removed as Java's is"] = case("content", function()
		return Seq.with(
			content("tin", ContentType.item, '{hardness: 3,\tcolor: "ff0000"}'),
			content("zinc", ContentType.item, "{hardness: 4, nope: 1}"),
			content("slab", ContentType.block, '{type: "Wall", health: 50, size: 2}'),
			content("worse", ContentType.block, '{type: "Nothing"}'),
			content("goo", ContentType.liquid, "{}")
		)
	end),

	["bundles are added, replaced, exported and removed as Java's are"] = case("bundles", function()
		return Seq.with(
			made(BundleAsset.new(), "bundle_de.properties", "bundle_de.properties"),
			made(BundleAsset.new(), "bundle_lost.properties", nil)
		)
	end),

	["images are added, renamed, exported, zipped and removed as Java's are"] = case("images", function()
		return Seq.with(
			made(ImageAsset.new(), "a/One.png", "one.png"),
			made(ImageAsset.new(), "blocks/environment/lost.png", "two.png"),
			made(ImageAsset.new(), "lost-two.png", nil),
			made(ImageAsset.new(), "generated/x/three.png", "two.png"),
			made(ImageAsset.new(), "four.png", "two.png"),
			made(ImageAsset.new(), "five.png", "two.png")
		)
	end),

	["what the game made goes as an images' zip comes, as in Java"] = case("generated", function()
		return Seq.with(
			made(ImageAsset.new(), "blocks/environment/lost.png", "two.png"),
			made(ImageAsset.new(), "generated/x/three.png", "two.png"),
			made(ImageAsset.new(), "generated/x/ten.png", "two.png")
		)
	end),

	["a zip with entries that can't be read gives the rest, as in Java"] = case("zipped", function()
		return Seq.with(made(ImageAsset.new(), "generated/x/three.png", "two.png"))
	end),

	["a zip closes what is open as the next entry begins, or the zip ends"] = function()
		local file = Fi.new("open.zip")
		local system = FileSystem.current
		FileSystem.current = FileSystem.memory()
		local millis = Time.millis()
		Time.setMillis(ZIP_START)
		local zos = ZipOutputStream.new(file:write(false))
		for _, name in { "a.txt", "b/c.txt" } do
			zos:putNextEntry(ZipOutputStream.ZipEntry.new(name))
			zos:write(buffer.fromstring("a note"))
		end
		zos:close()
		Time.setMillis(millis)
		local hex = bufferToHex(file:readBytes())
		FileSystem.current = system
		assert.equal(hex, load().files["open.zip"])
	end,

	["sounds play, stop and are added as Java's are"] = case("sounds", function()
		return Seq.with(
			made(SoundAsset.new(), "Beep one.ogg", "beep.ogg"),
			made(SoundAsset.new(), "late.mp3", "beep.ogg"),
			made(SoundAsset.new(), "gone.ogg", nil),
			made(SoundAsset.new(), "mute.ogg", "beep.ogg"),
			made(SoundAsset.new(), "none.ogg", "beep.ogg")
		)
	end, function()
		sound("Beep one", Beep, true, false)
		sound("late", Beep, false, true)
		sound("gone", Beep, true, false)
		sound("mute", Beep, false, false)
	end),

	["music plays, seeks and is added as Java's is"] = case("music", function()
		return Seq.with(
			made(MusicAsset.new(), "song.ogg", "beep.ogg"),
			made(MusicAsset.new(), "tune.mp3", "beep.ogg"),
			made(MusicAsset.new(), "mute.mp3", "beep.ogg"),
			made(MusicAsset.new(), "gone.mp3", nil)
		)
	end, function()
		sound("song", Tune, true, false)
		sound("tune", Tune, true, false)
		sound("mute", Tune, false, false)
		sound("used", Beep, true, false)
	end),

	["zips of all the assets are read and written as Java's are"] = case("menu", function()
		local patch = PatchAsset.new("item.lead.hardness: 3")
		patch:setPath("one.json")
		return Seq.with(
			patch,
			made(SoundAsset.new(), "beep.ogg", "beep.ogg"),
			made(ImageAsset.new(), "a/one.png", "one.png"),
			made(ImageAsset.new(), "lost.png", nil)
		)
	end),

	["FileChooser asks a host or its own dialog as Java's does"] = case("chooser", function()
		return Seq.with(
			made(BundleAsset.new(), "same.properties", "bundle_de.properties"),
			made(BundleAsset.new(), "same.properties", "bundle_fr.properties")
		)
	end),
}
