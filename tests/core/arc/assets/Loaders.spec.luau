--!strict
-- Rodustry: original file (GPL-3.0).
-- What reads an image from a file against Java's, by data/upstream/vectors/loaders.json
-- (tools/extract/VectorsArcLoaders.java, whose header says how it is written): scripts of random calls on an AssetManager
-- with its default loaders, of images, textures, atlases and fonts, some of them broken or gone; fonts that load their own
-- images; and the cursors Graphics makes of a Pixmap.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local images = require("../../../images")
local json = require("../../../../tools/json")
local scenes = require("../../../scenes")
local AssetDescriptor = require("../../../../src/core/arc/assets/AssetDescriptor")
local AssetManager = require("../../../../src/core/arc/assets/AssetManager")
local CRC32 = require("../../../../src/core/java/CRC32")
local Color = require("../../../../src/core/arc/graphics/Color")
local Core = require("../../../../src/core/arc/Core")
local Fi = require("../../../../src/core/arc/files/Fi")
local FileSystem = require("../../../../src/core/java/FileSystem")
local Font = require("../../../../src/core/arc/graphics/g2d/Font")
local FontLoader = require("../../../../src/core/arc/assets/loaders/FontLoader")
local JavaEnum = require("../../../../src/core/java/JavaEnum")
local MockFiles = require("../../../../src/core/arc/mock/MockFiles")
local MockGraphics = require("../../../../src/core/arc/mock/MockGraphics")
local OS = require("../../../../src/core/arc/util/OS")
local Pixmap = require("../../../../src/core/arc/graphics/Pixmap")
local PixmapLoader = require("../../../../src/core/arc/assets/loaders/PixmapLoader")
local Texture = require("../../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../../src/core/arc/graphics/g2d/TextureAtlas")
local TextureAtlasLoader = require("../../../../src/core/arc/assets/loaders/TextureAtlasLoader")
local TextureLoader = require("../../../../src/core/arc/assets/loaders/TextureLoader")
local Throwable = require("../../../../src/core/java/Throwable")

local bits = scenes.bits
local vectors = json.decode(fs.readFile("data/upstream/vectors/loaders.json"))

local DIR = "/at"

local function at(name: string): any
	return Fi.new(if string.sub(name, 1, #DIR) == DIR then name else `{DIR}/{name}`)
end

-- With Java's folder, and without the words of what the runtime throws, a bad index's or a bad argument's, which are Java's
-- own.
local function plain(text: string): string
	return (string.gsub(string.gsub(text, DIR .. "/", "@/"), "java%.lang%.%w+: [^;]*", "java.lang"))
end

-- Runs with the vectors' files, and nothing else, on the disk.
local function withFiles(run: () -> ())
	local core: any = Core
	local system, files = FileSystem.current, core.files
	FileSystem.current = FileSystem.memory()
	for name, hex in vectors.files do
		local file = at(name)
		file:parent():mkdirs()
		file:writeBytes(images.fromHex(hex), false)
	end
	local Files: any = setmetatable({}, MockFiles)
	Files.__index = Files
	function Files.get(_self: any, name: string, _type: any): any
		return at(name)
	end
	core.files = setmetatable({}, Files)
	local ok, e = xpcall(run, function(raised: any): any
		return `{raised}\n{debug.traceback()}`
	end)
	FileSystem.current, core.files = system, files
	if not ok then
		error(e, 0)
	end
end

local function image(p: any): string
	return `{p.width}x{p.height} {CRC32.of(p.pixels)}`
end

local function texture(t: any): string
	local held = if t.disposed then "gone" else image(t.image)
	return `{t.width}x{t.height} [{held}] {t:getMinFilter().name} {t:getMagFilter().name} {t:getUWrap().name} {t:getVWrap().name} {t.disposed}`
end

local function region(t: any): string
	return `{bits(t.u, t.v, t.u2, t.v2)} {t.width}x{t.height} of {texture(t.texture)}`
end

local function tell(asset: any): string
	if asset == nil then
		return "null"
	elseif Pixmap.instanceOf(asset) then
		return if asset:isDisposed() then "disposed" else image(asset)
	elseif Texture.instanceOf(asset) then
		return texture(asset)
	elseif Font.instanceOf(asset) then
		local out = {
			`{asset:isFlipped()} {asset:usesIntegerPositions()} {asset:ownsTexture()} {#asset:getData():getImagePaths()}`,
		}
		for _, r in asset:getRegions() do
			table.insert(out, region(r))
		end
		for ch = 97, 101 do
			local g = asset:getData():getGlyph(ch)
			if g ~= nil then
				table.insert(out, `{g.id} {g.page} {bits(g.u, g.v, g.u2, g.v2)}`)
			end
		end
		return table.concat(out, "; ")
	end
	local out = { `{asset:getTextures().size} textures` }
	for _, a in asset:getRegions() do
		local part = if a.pixmapRegion == nil then asset:getPixmap(a) else a.pixmapRegion
		table.insert(
			out,
			`{a.name} {region(a)} {bits(a.offsetX, a.offsetY)} {a.originalWidth}x{a.originalHeight} {image(part:crop())}`
		)
	end
	return table.concat(out, "; ")
end

-- Java's order is by hash, and so by the folder's name.
local function sorted(lines: string): string
	local all = string.split(string.gsub(plain(lines), "\n$", ""), "\n")
	table.sort(all)
	return table.concat(all, "\n")
end

local function causes(e: any, levels: number): string
	local out: { string } = {}
	local cause: any = Throwable.of(e)
	while cause ~= nil and cause.className == "arc.util.ArcRuntimeException" and #out < levels do
		table.insert(out, cause.message)
		cause = cause.cause
	end
	return table.concat(out, " < ")
end

local TYPES: { any } = { Pixmap, Texture, TextureAtlas, Font }
local FILTERS = JavaEnum.values(Texture.TextureFilter)
local WRAPS = JavaEnum.values(Texture.TextureWrap)
local TEXTURES = { "a.png", "b.png", "fonts/one.png", "page.png", "gone.png", "bad.png" }

local log: { string } = {}

local function params(type_: number, n: number, spare: any): any
	local function told(_m: any, name: string, c: any)
		table.insert(log, `callback {name} {AssetDescriptor.classOf(c):getSimpleName()};`)
	end
	if n % 2 == 0 then
		return nil
	end
	local p: any
	if type_ == 0 then
		p = PixmapLoader.PixmapParameter.new()
	elseif type_ == 1 then
		p = TextureLoader.TextureParameter.new()
		if n % 3 ~= 0 then
			p.genMipMaps = true
			p.minFilter = FILTERS[n % 7 + 1]
			p.magFilter = FILTERS[n % 2 + 1]
			p.wrapU = WRAPS[n % 3 + 1]
			p.wrapV = WRAPS[n // 3 % 3 + 1]
		end
		if n % 5 == 0 then
			p.texture = spare
		end
		if n % 7 == 0 then
			local pixmap = Pixmap.new(at("b.png"))
			p.textureData = {
				getPixmap = function(_self: any): any
					return pixmap
				end,
			}
		end
	elseif type_ == 2 then
		local Parameter = TextureAtlasLoader.TextureAtlasParameter
		p = if n % 3 == 0 then Parameter.new(told) elseif n % 5 == 0 then Parameter.new() else Parameter.new(true)
	else
		p = FontLoader.FontParameter.new()
		p.flip = n % 3 == 0
		p.genMipMaps = n % 5 == 0
		p.minFilter = FILTERS[n % 7 + 1]
		p.magFilter = FILTERS[n // 7 % 2 + 1]
		if n % 4 == 1 then
			p.atlasName = if n % 8 == 1 then "s.aatls" else "t.aatls"
		end
		if n % 11 == 0 then
			p.fontData = Font.FontData.new(at("fonts/g.fnt"), false)
		end
	end
	if p.loadedCallback == nil and n % 4 == 3 then
		p.loadedCallback = told
	end
	return p
end

type Op = (m: any, name: string, type_: number, n: number, spare: any) -> string?
local ops: { [string]: Op } = {
	load = function(m, name, type_, n, spare)
		m:load(name, TYPES[type_ + 1], params(type_, n, spare))
		return nil
	end,
	update = function(m)
		return tostring(m:update())
	end,
	finish = function(m)
		m:finishLoading()
		return nil
	end,
	get = function(m, name, type_)
		return tell(m:get(name, TYPES[type_ + 1]))
	end,
	path = function(m, _name, _type, n)
		return tell(m:get(`{DIR}/{TEXTURES[n % 4 + 1]}`, Texture))
	end,
	unload = function(m, name)
		m:unload(name)
		return nil
	end,
	dispose = function(m)
		m:dispose()
		return nil
	end,
}

return {
	["the default loaders load what Java's do, and fail as they do"] = function()
		assert.equal(#vectors.scripts, 60)
		withFiles(function()
			for i, script in vectors.scripts do
				local m: any = if i % 2 == 1 then AssetManager.new(at) else AssetManager.new()
				if (i - 1) % 3 ~= 0 then
					m:setErrorListener(function(desc: any, e: any)
						table.insert(log, `error {desc.fileName} {causes(e, 1)};`)
					end)
				end
				local spare = Texture.new(Pixmap.new(at("a.png")))
				for j, step in script do
					local op, name, type_, n = step[1], step[2], step[3], step[4]
					log = {}
					local ok, got = pcall(ops[op], m, name, type_, n, spare)
					if not ok then
						local why = causes(got, 2)
						if why == "" then
							-- one of Java's own, which only a get's own mistake may be
							assert.equal(step[5], "failed", `script {i - 1}, step {j - 1} {op} {name}: {got}`)
							got = "failed"
						else
							got = "ArcRuntimeException: " .. why
						end
					end
					local where = `script {i - 1}, step {j - 1} {op} {name}`
					assert.equal(plain(got or ""), plain(step[5]), where)
					assert.equal(plain(table.concat(log)), plain(step[6]), where)
					assert.equal(
						plain(
							`{m:getLoadedAssets()} {m:getQueuedAssets()} {bits(m:getProgress())} {sorted(
								m:getDiagnostics()
							)} {texture(spare)}`
						),
						step[7],
						where
					)
				end
			end
		end)
	end,

	["parameters start as Java's, and reach what an asset needs"] = function()
		local nearest, clamp = Texture.TextureFilter.nearest, Texture.TextureWrap.clampToEdge
		local font = FontLoader.FontParameter.new()
		assert.equal({ font.flip, font.genMipMaps }, { false, false })
		assert.equal({ font.minFilter, font.magFilter }, { nearest, nearest })
		assert.equal({ font.fontData, font.atlasName, font.loadedCallback }, {})
		local texture = TextureLoader.TextureParameter.new()
		assert.equal(texture.genMipMaps, false)
		assert.equal(
			{ texture.minFilter, texture.magFilter, texture.wrapU, texture.wrapV },
			{ nearest, nearest, clamp, clamp }
		)
		assert.equal({ texture.texture, texture.textureData, texture.loadedCallback }, {})
		assert.equal(TextureAtlasLoader.TextureAtlasParameter.new().flip, false)
		withFiles(function()
			local made = Texture.new(Texture.fileData(at("fonts/one.png")))
			assert.equal(made.name, "one.png", "a file's data names its texture")
			local linear = Texture.TextureFilter.linear
			font.genMipMaps, font.minFilter, font.magFilter = true, Texture.TextureFilter.mipMap, linear
			local file = at("fonts/g.fnt")
			local needs = FontLoader.new(at):getDependencies("fonts/g.fnt", file, font)
			assert.equal(needs.size, 2)
			local given = needs:get(1).params
			assert.equal(needs:get(1).fileName, DIR .. "/fonts/two.png")
			assert.equal(
				{ given.genMipMaps, given.minFilter, given.magFilter },
				{ true, font.minFilter, linear } :: { any }
			)
			assert.equal(FontLoader.new(at):getDependencies("fonts/g.fnt", file).size, 2)

			-- a pack file's page says how its image is read
			local pack = at("s.aatls")
			local pages = TextureAtlas.TextureAtlasData.new(pack, pack:parent(), false):getPages()
			for i, need in TextureAtlasLoader.new(at):getDependencies("s.aatls", pack) do
				local page = pages:get(i)
				assert.equal(need.fileName, page.textureFile:path())
				assert.equal(need.params.genMipMaps, page.useMipMaps)
				assert.equal(need.params.minFilter, page.minFilter)
				assert.equal(need.params.magFilter, page.magFilter)
			end
		end)
	end,

	["a font of a FontData uses the images that are there"] = function()
		withFiles(function()
			local m: any = AssetManager.new(at)
			local param = FontLoader.FontParameter.new()
			param.fontData = Font.FontData.new(at("fonts/g.fnt"), false)
			m:load(DIR .. "/fonts/one.png", Texture)
			m:load(DIR .. "/fonts/two.png", Texture)
			m:load("mine", Font, param)
			m:finishLoading()
			assert.equal(m:get("mine", Font):getData(), param.fontData)
			assert.equal(m:get("mine", Font):getRegion(1).texture, m:get(DIR .. "/fonts/two.png", Texture))
		end)
	end,

	["a font loads its own images, and disposes them"] = function()
		assert.equal(#vectors.fonts, 17)
		withFiles(function()
			for _, case in vectors.fonts do
				local n = case[1]
				local ok, got = pcall(function(): string
					local f: any
					if n == 16 then
						local data = Font.FontData.new(at("fonts/g.fnt"), false)
						data.fontFile = nil
						return tell(Font.new(data, nil, false))
					end
					local file = at(({ "fonts/f.fnt", "fonts/g.fnt", "fonts/f.fnt", "fonts/h.fnt" })[n % 4 + 1])
					if n // 4 == 0 then
						f = Font.new(file)
					elseif n // 4 == 1 then
						f = Font.new(file, n % 4 < 2)
					elseif n // 4 == 2 then
						f = Font.new(file, at("a.png"), n % 4 == 2, n % 4 == 0)
					else
						f = Font.new(file, at("a.png"), true)
					end
					local before = tell(f)
					f:dispose()
					return `{before} / {f:isDisposed()} {tell(f:getRegion().texture)}`
				end)
				if not ok then
					local why = causes(got, 2)
					got = if why == "" then "failed" else "ArcRuntimeException: " .. why
				end
				assert.equal(plain(got), case[2], `font {n}`)
			end
		end)
	end,

	["cursors from a file or a Pixmap reach the host as Java's do"] = function()
		assert.equal(#vectors.cursors, 60)
		withFiles(function()
			local got = ""
			local graphics: any = MockGraphics.new()
			graphics.newCursor = function(_self: any, pixmap: any, x: number, y: number): any
				got ..= `{image(pixmap)} {x} {y}`
				return { pixmap = pixmap }
			end
			local colors = { Color.black, Color.red, Color.new(0.2, 0.4, 0.6, 0.5) }
			local os: any = OS
			local android, ios = os.isAndroid, os.isIos
			for _, case in vectors.cursors do
				local n = case[1]
				got = ""
				local name = `c{n % 4}`
				local scale, thick = 1 + n // 4 % 3, n // 12 % 4
				os.isAndroid = n % 5 == 4 and n % 2 == 0
				os.isIos = n % 5 == 4 and n % 2 == 1
				local cursor: any
				if n < 15 then
					cursor = graphics:newCursorString(name)
				elseif n < 30 then
					cursor = graphics:newCursorString(name, scale)
				elseif n < 45 then
					cursor = graphics:newCursorString(name, scale, colors[n % 3 + 1], thick)
				else
					local p = Pixmap.new(at(`cursors/{name}.png`))
					cursor = graphics:newCursorColor(p, scale, colors[n % 3 + 1], thick)
					assert.equal(p:isDisposed(), true, `cursor {n}'s own image`)
				end
				assert.equal(got, case[2], `cursor {n}`)
				assert.equal(cursor.pixmap:isDisposed(), true, `cursor {n}'s image`)
			end
			os.isAndroid, os.isIos = android, ios
		end)
	end,
}
