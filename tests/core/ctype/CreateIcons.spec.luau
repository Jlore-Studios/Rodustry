--!strict
-- Rodustry: original file (GPL-3.0).
-- createIcons of every item, liquid, status effect, sector, block and unit: the images each gives the packer, by page, name,
-- size and pixels, and the map color and team regions a block has after it, against upstream's by icons.json
-- (tools/extract/VectorsView.java). The sprites have their real sizes and made-up pixels, the same on both sides.
local assert = require("../../assert")
local Color = require("../../../src/core/arc/graphics/Color")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core")
local images = require("../../images")
local Item = require("../../../src/core/type/Item")
local json = require("../../../tools/json")
local keep = require("../../keep")
local MultiPacker = require("../../../src/core/graphics/MultiPacker")
local Pixmap = require("../../../src/core/arc/graphics/Pixmap")
local Settings = require("../../../src/core/arc/Settings")
local Sprites = require("../../../src/view/Sprites")
local Texture = require("../../../src/core/arc/graphics/Texture")
local TextureAtlas = require("../../../src/core/arc/graphics/g2d/TextureAtlas")
local UnlockableContent = require("../../../src/core/ctype/UnlockableContent")
local Vars = require("../../../src/core/Vars")

local PageType = MultiPacker.PageType

-- VectorsView.contentIcons's packer, which writes down what it is given.
local Recorder = setmetatable({}, MultiPacker)
Recorder.__index = Recorder

local function recorder(): any
	local self: any = setmetatable(MultiPacker.new(false) :: any, Recorder)
	self.packers = {}
	self.names = {}
	self.added = {}
	return self
end

function Recorder.has(self: any, name: string): boolean
	return self.names[name] == true
end

function Recorder.add(self: any, page: any, name: string, image: any)
	self.names[name] = true
	table.insert(
		self.added,
		{ page.name, name, images.result(if Pixmap.instanceOf(image) then image else image:crop()) }
	)
end

-- An atlas of the game's sprites whose textures get their pixels when something asks for them.
local function spriteAtlas(): any
	local atlas = Sprites.atlas()
	for _, texture in atlas:getTextures() do
		local data = {}
		function data.getPixmap(_self: any): any
			return images.image(texture.width, texture.height, images.seed(texture.name), 1)
		end
		texture.data = data
	end
	return atlas
end

return keep({ Core, Vars }, {
	["all content makes the icons Java's does"] = function()
		Vars.init()
		Core.settings = Settings.new()
		Vars.content:createBaseContent()
		Vars.content:init()
		Core.atlas = spriteAtlas()
		local kinds = {
			item = Vars.content:items(),
			liquid = Vars.content:liquids(),
			status = Vars.content:statusEffects(),
			sector = Vars.content:getBy(ContentType.sector),
			block = Vars.content:blocks(),
			unit = Vars.content:units(),
		}
		-- An item with frames, which find an ore's three sprites.
		local animated = Item.new("ore-copper")
		animated.frames = 3
		animated.transitionFrames = 2
		for _, list in { kinds.item, kinds.liquid, kinds.status, kinds.block, kinds.unit } do
			for _, content in list do
				content:loadIcon()
				-- MassDriver's load ends with its bullet's, whose sprites another lane draws. Its own regions are there.
				local ok, why: any = pcall(content.load, content)
				if not ok and not string.find(tostring(why), "BasicBulletType: not yet ported", 1, true) then
					error(`{content.name}: {why}`, 0)
				end
			end
		end

		local failures: { string } = {}
		local seen: { [string]: number } = {}
		for _, want in json.decode(require("@lune/fs").readFile("data/upstream/vectors/icons.json")) do
			local kind, name = want[1], want[2]
			local content = kinds[kind]:find(function(c: any): boolean
				return c.name == name
			end)
			seen[kind] = (seen[kind] or 0) + 1
			local packer = recorder()
			local ok, why: any = pcall(content.createIcons, content, packer)
			local got, wanted = {}, {}
			for i, a in packer.added do
				got[i] = `{a[1]} {a[2]} {a[3]}`
			end
			for i, a in want[3] do
				wanted[i] = `{a[1]} {a[2]} {a[3]}, {a[4]}, {a[5]}`
			end
			if not ok and string.find(tostring(why), "BuildTurret: not yet ported", 1, true) then
				-- Its icons are the defense lane's to port.
				continue
			elseif not ok then
				table.insert(got, tostring(why))
			end
			if want[4] ~= nil then
				table.insert(got, `map color {content.mapColor:rgba()}`)
				table.insert(wanted, `map color {want[4]}`)
			end
			if want[5] ~= nil then
				for i, region in want[5] do
					table.insert(got, content.teamRegions[i].name)
					table.insert(wanted, region)
				end
				assert.equal(#content.teamRegions, 256)
			end
			local gotText, wantText = table.concat(got, "\n  "), table.concat(wanted, "\n  ")
			if gotText ~= wantText then
				table.insert(failures, `{kind} {name}:\n  {gotText}\nJava's:\n  {wantText}`)
			end
		end
		assert.equal(table.concat(failures, "\n", 1, math.min(#failures, 12)), "", `{#failures} differ`)
		assert.equal(seen.block, Vars.content:blocks().size)
		assert.equal(seen.unit, Vars.content:units().size)
		assert.equal(seen.item, Vars.content:items().size)
		assert.equal(seen.status, Vars.content:statusEffects().size)
	end,

	["makeOutline outlines a region once, in its place or beside it"] = function()
		Vars.init()
		Core.settings = Settings.new()
		local atlas = TextureAtlas.new()
		local image = images.image(12, 9, 4, 1)
		atlas:addRegion("a", Texture.new(image), 0, 0, 12, 9)
		atlas:addRegion("error", Texture.new(image), 0, 0, 12, 9)
		atlas:setErrorRegion("error")
		Core.atlas = atlas
		local content = setmetatable({}, UnlockableContent) :: any
		local a = atlas:find("a")

		local packer = recorder()
		content:makeOutline(PageType.ui, packer, a, true, Color.red, 2)
		content:makeOutline(PageType.ui, packer, a, true, Color.red, 2)
		assert.equal(#packer.added, 1)
		assert.equal({ packer.added[1][1], packer.added[1][2] }, { "ui", "a-outline" })

		content:makeOutline(PageType.main, packer, a, false, Color.red, 2, 3)
		assert.equal(packer.added[2][2], "a")
		assert.equal(string.match(packer.added[2][3], "^%d+, %d+"), "18, 15", "padded")

		content:makeOutline(packer, a, "b", Color.red, 2)
		content:makeOutline(packer, a, "b", Color.red, 2)
		content:makeOutline(packer, a, "c", Color.red)
		assert.equal({ packer.added[3][1], packer.added[3][2] }, { "main", "b" })
		assert.equal(packer.added[4][2], "c")
		assert.truthy(packer.added[3][3] ~= packer.added[4][3], "a radius of 4 without one")

		-- What the atlas doesn't have is left alone.
		content:makeOutline(PageType.main, packer, atlas:find("missing"), false, Color.red, 2)
		content:makeOutline(packer, atlas:find("missing"), "d", Color.red, 2)
		content:makeOutline(PageType.main, packer, nil, false, Color.red, 2)
		assert.equal(#packer.added, 4)
	end,
})
