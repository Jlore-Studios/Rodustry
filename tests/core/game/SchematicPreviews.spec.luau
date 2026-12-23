--!strict
-- Rodustry: original file (GPL-3.0).
-- What Schematics draws a schematic's preview with, and which previews it keeps, against Java's by liquids-previews.json
-- (tools/extract/VectorsLiquidsPreviews.java, which says what is in it).
local fs = require("@lune/fs")
local assert = require("../../assert")
local Blending = require("../../../src/core/arc/graphics/Blending")
local Color = require("../../../src/core/arc/graphics/Color")
local CRC32 = require("../../../src/core/java/CRC32")
local Core: any = require("../../../src/core/arc/Core")
local Draw: any = require("../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../drawn")
local Fi = require("../../../src/core/arc/files/Fi")
local FileSystem = require("../../../src/core/java/FileSystem")
local frames = require("../../frames")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle") :: any
local json = require("../../../tools/json")
local keep = require("../../keep")
local Log = require("../../../src/core/arc/util/Log") :: any
local MockGraphics = require("../../../src/core/arc/mock/MockGraphics")
local Mat = require("../../../src/core/arc/math/Mat")
local Renderer: any = require("../../../src/core/core/Renderer")
local Schematics = require("../../../src/core/game/Schematics") :: any
local Settings = require("../../../src/core/arc/Settings")
local Sprites = require("../../../src/view/Sprites")
local Team = require("../../../src/core/game/Team")
local Tile = require("../../../src/core/world/Tile") :: any
local Tiles: any = require("../../../src/core/world/Tiles")
local Time = require("../../../src/core/arc/util/Time")
local Vars: any = require("../../../src/core/Vars")

local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-previews.json"))

-- Runs body with the content, the game's own sprites, a folder that is empty and a Schematics that has loaded it.
local function game(body: (list: any, made: any) -> ())
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.initWorld()
	local list = drawn.setupRenderer()
	Core.atlas = Sprites.atlas()
	Core.settings = Settings.new()
	FileSystem.current = FileSystem.memory()
	Vars.schematicDirectory = Fi.new("/data/schematics")
	Vars.tmpDirectory = Fi.new("/data/tmp")
	Vars.emptyTile = Tile.new(32767 - 20, 32767 - 20)
	Vars.headless = false
	local posted: { () -> () } = {}
	Core.app = {
		post = function(_: any, run: () -> ())
			table.insert(posted, run)
		end,
	}
	local made = Schematics.new()
	Vars.schematics = made
	Vars.player = { team = Team.derelict }
	-- A laser's color moves with the time, and Java's was 0.
	local time = Time.time
	Time.time = 0
	local ok, why = pcall(function()
		made:load()
		assert.equal(made.shadowBuffer, nil)
		-- The shadows' buffer is made as the application comes to it.
		for _, run in posted do
			run()
		end
		body(list, made)
	end)
	Draw.reset()
	Draw.scl()
	Draw.z(0)
	drawn.teardownRenderer()
	Time.time = time
	-- The game goes, and its world with it.
	Vars.init()
	if not ok then
		error(why, 0)
	end
end

local function readAll(): { any }
	local loaded: { [any]: boolean } = {}
	local all = {}
	for i, text in java.schematics do
		all[i] = Schematics.readBase64(text)
		all[i].file = Vars.schematicDirectory:child(`{i - 1}.msch`)
		for _, t in all[i].tiles do
			if not loaded[t.block] then
				loaded[t.block] = true
				t.block:loadIcon()
				t.block:load()
			end
		end
	end
	return all
end

-- A host whose pixels are the generator's pattern(). What it returns lists what was read, and from where.
local function readable(): { any }
	local reads: { any } = {}
	local graphics: any = MockGraphics.new()
	function graphics.readPixels(_: any, from: any, x: number, y: number, w: number, h: number): buffer
		table.insert(reads, { if from == nil then "screen" else `{from:getWidth()} {from:getHeight()}`, x, y, w, h })
		local pixels = buffer.create(w * h * 4)
		for j = 0, h - 1 do
			for i = 0, w - 1 do
				local px, py, at = x + i, y + j, (j * w + i) * 4
				buffer.writeu8(pixels, at, (px * 7 + py * 3) % 256)
				buffer.writeu8(pixels, at + 1, py * 11 % 256)
				buffer.writeu8(pixels, at + 2, bit32.bxor(px, py) % 256)
				buffer.writeu8(pixels, at + 3, 255 - px % 16)
			end
		end
		return pixels
	end
	Core.graphics = graphics
	return reads
end

return keep({ Core, Vars, FileSystem, Log }, {
	["a schematic's preview is drawn as Java's is, and kept as long"] = function()
		game(function(list, made)
			local all = readAll()
			local frame: any = frames.new(list)
			frame.moved = { 0, 0, 0, 0 }
			-- Every buffer's texture there was, and whether it is gone.
			local textures: { [any]: boolean } = {}
			local function name(texture: any)
				frame.buffers[texture] = `{texture.width} {texture.height}`
			end
			name(made.shadowBuffer:getTexture())

			for n, step in java.steps do
				local op = step[1]
				local label = `step {n}, {op}`
				list:begin()
				if op == "mobile" then
					Vars.mobile = step[2]
					-- Long enough ago to look again.
					made.lastClearTime = 0
				else
					local s = all[step[2] + 1]
					if op == "preview" then
						Draw.proj(step[2] + 1, 2, 300, 200 + step[2])
						Draw.trans(Mat.new():setToTranslation(3 + step[2], 4):scale(2, 0.5))
						Draw.blend(Blending.additive)
						Draw.color(0.5, 0.25, 1, 0.75)
						Draw.mixcol(Color.scarlet, 0.5)
						Vars.emptyTile.x, Vars.emptyTile.y = 7, 9
						local had = made:hasPreview(s)
						local texture = made:getPreview(s)
						local back = if had then { 7, 9 } else { 0, 0 }
						assert.equal({ Vars.emptyTile.x, Vars.emptyTile.y }, back, label)
						Draw.rect(Core.atlas:find("router"), 1, 2)
						Draw.reset()
						Draw.blend()
						name(texture)
						textures[texture] = textures[texture] or false
						assert.equal(texture, made:getBuffer(s):getTexture())
					elseif op == "overwrite" then
						-- What takes its place is written with its labels, where it was.
						local by = all[step[3] + 1]
						made:overwrite(s, by)
						assert.equal(by.labels == s.labels and by.file == s.file, true, label)
					else
						made:remove(s)
					end
				end
				list:finish()

				local got: { any } = {}
				for texture, gone in textures do
					if not gone and texture:isDisposed() then
						textures[texture] = true
						table.insert(got, { "dispose" })
					end
				end
				for _, event in frames.events(frame) do
					table.insert(got, event)
				end
				local why = frames.difference(label, got, step[4])
				if why ~= nil then
					error(why, 0)
				end

				local has = {}
				for i, s in all do
					if made:hasPreview(s) then
						table.insert(has, i - 1)
					end
				end
				assert.equal(has, step[5], label)
			end
		end)
	end,

	["a phone lets go of the oldest past 32, at most every two seconds"] = function()
		game(function(list, made)
			local all = readAll()
			Vars.mobile = true
			list:begin()
			for i = 1, 33 do
				made:getPreview(all[i])
			end
			-- More than 32 there were none of yet.
			assert.equal(made.lastClearTime, 0)
			made:getPreview(all[34])
			assert.equal({ made:hasPreview(all[1]), made:hasPreview(all[2]) }, { false, true })
			local cleared = made.lastClearTime
			assert.equal(cleared, Time.millis())
			for ago, stays in { [1999] = true, [2000] = true, [2001] = false } do
				made.lastClearTime = Time.millis() - ago
				made:getPreview(all[1])
				made:getPreview(all[1])
				assert.equal(made.lastClearTime == Time.millis() - ago, stays, tostring(ago))
			end
			list:finish()
		end)
	end,

	["a schematic that can't be drawn has the error's picture, and isn't tried again"] = function()
		game(function(_list, made)
			local s = readAll()[1]
			made.errorTexture = {}
			local tries, logged = 0, 0
			Log.logger = function()
				logged += 1
			end
			made.getBuffer = function()
				tries += 1
				error("IllegalStateException: no such buffer")
			end
			assert.equal(made:getPreview(s), made.errorTexture)
			assert.equal(made:getPreview(s), made.errorTexture)
			assert.equal(tries, 1)
			assert.equal(logged, 2)
			assert.equal(made:hasPreview(s), false)
		end)
	end,

	["a preview is saved as Java's file is"] = function()
		game(function(list, made)
			local all = readAll()
			local reads = readable()
			local frame: any = frames.new(list)
			frame.moved = { 0, 0, 0, 0 }
			local shadow = made.shadowBuffer:getTexture()
			frame.buffers[shadow] = `{shadow.width} {shadow.height}`
			for n, step in java.saved do
				local s = all[step[1] + 1]
				local label = `schematic {n}`
				if n % 2 == 1 then
					list:begin()
					local texture = made:getPreview(s)
					list:finish()
					frame.buffers[texture] = `{texture.width} {texture.height}`
					frames.events(frame)
				end
				table.clear(reads)
				list:begin()
				local file = Vars.schematicDirectory:child("saved.png")
				if n <= 4 then
					made:savePreview(s, file)
				else
					file = s:createSteamPreview(tostring(step[1]))
				end
				list:finish()
				local texture = made:getPreview(s)
				frame.buffers[texture] = `{texture.width} {texture.height}`
				-- Java's list has the matrices only as they change, and a frame of its own begins here with none.
				local why = frames.difference(label, frames.events(frame), step[2])
				if why ~= nil then
					error(why, 0)
				end
				local bytes = file:readBytes()
				assert.equal(
					{ table.clone(reads), file:name(), buffer.len(bytes), CRC32.of(bytes) } :: { any },
					{ step[3], step[4], step[5], step[6] } :: { any },
					label
				)
			end
		end)
	end,

	["a picture of the map is saved as Java's file is"] = function()
		game(function(list)
			local reads = readable()
			local told: { any } = {}
			local renderer = setmetatable({
				drawWeather = true,
				draw = function()
					Core.batch:stencil("draw")
				end,
			}, Renderer)
			Vars.screenshotDirectory = Fi.new("/pictures")
			Vars.ui = {
				showInfoFade = function(_: any, text: string)
					table.insert(told, { "told", (string.gsub(string.gsub(text, "/pictures", ""), "%d", "")) })
				end,
			}
			Core.bundle = I18NBundle.createEmptyBundle()
			Core.bundle:getProperties():put("screenshot", "saved to {0}")
			Core.app = {
				post = function(_: any, run: () -> ())
					run()
				end,
			}
			for n, want in java.pictures do
				local label = `picture {n}`
				Vars.world.tiles = Tiles.new(want[1], want[2])
				table.clear(reads)
				table.clear(told)
				list:begin()
				renderer:takeMapScreenshot()
				list:finish()
				local files = Vars.screenshotDirectory:list()
				assert.equal(#files, 1, label)
				local happened = {}
				for _, event in want[3] do
					if event[1] == "told" then
						table.insert(happened, event)
					end
				end
				local bytes, hex = files[1]:readBytes(), {}
				for i = 0, buffer.len(bytes) - 1 do
					hex[i + 1] = string.format("%02x", buffer.readu8(bytes, i))
				end
				assert.equal(
					{ told, table.clone(reads), string.gsub(files[1]:name(), "%d", ""), table.concat(hex) } :: { any },
					{ happened, want[4], want[5], want[6] } :: { any },
					label
				)
				files[1]:delete()
			end
		end)
	end,
})
