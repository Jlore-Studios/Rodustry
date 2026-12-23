--!strict
-- Rodustry: original file (GPL-3.0).
-- UnitType.createIcons: the images each unit type gives the packer, by page, name, size and pixels, against upstream's
-- by units-icons.json (tools/extract/VectorsUnitsDraw.java): each type as it is, then twice with fields of its own, once
-- without the outlines and leg bases that the atlas has already, and as a mod's. The sprites have their real sizes and
-- made-up pixels (tests/images.luau), the same on both sides.
local assert = require("../../assert")
local Core = require("../../../src/core/arc/Core")
local fs = require("@lune/fs")
local images = require("../../images")
local json = require("../../../tools/json")
local keep = require("../../keep")
local MultiPacker = require("../../../src/core/graphics/MultiPacker")
local Pixmap = require("../../../src/core/arc/graphics/Pixmap")
local Settings = require("../../../src/core/arc/Settings")
local Sprites = require("../../../src/view/Sprites")
local unitdraws = require("../../unitdraws")
local Vars = require("../../../src/core/Vars")

-- The Java's packer, which writes down what it is given.
local Recorder = setmetatable({}, MultiPacker)
Recorder.__index = Recorder

local function recorder(): any
	local self: any = setmetatable(MultiPacker.new(false) :: any, Recorder)
	self.packers = {}
	self.names = {}
	self.added = {}
	-- What it was given, which createIcons frees.
	self.images = {}
	return self
end

function Recorder.has(self: any, name: string): boolean
	return self.names[name] == true
end

function Recorder.add(self: any, page: any, name: string, image: any)
	self.names[name] = true
	local pixmap = if Pixmap.instanceOf(image) then image else image:crop()
	table.insert(self.added, `{page.name} {name} {images.result(pixmap)}`)
	table.insert(self.images, image)
end

local function endsWith(text: string, suffix: string): boolean
	return string.sub(text, -#suffix) == suffix
end

-- The game's sprites, whose textures get their pixels when something asks for them. bare() says whether it has none of
-- the outlines and leg bases, as the Java's Sprites.
local function spriteAtlas(bare: () -> boolean): any
	local atlas: any = Sprites.atlas()
	for _, texture in atlas:getTextures() do
		local data = {}
		function data.getPixmap(_self: any): any
			return images.image(texture.width, texture.height, images.seed(texture.name), 1)
		end
		texture.data = data
	end
	local has = atlas.has
	function atlas.has(self: any, name: string): boolean
		return not (bare() and (endsWith(name, "-outline") or endsWith(name, "-leg-base"))) and has(self, name)
	end
	return atlas
end

local function pack(type_: any, case: any): string
	local fields, tops, mod = {}, {}, type_.minfo.mod
	for name in case.fields do
		fields[name] = type_[name]
	end
	unitdraws.put(type_, case.fields)
	for i, top in case.tops do
		local weapon = type_.weapons:get(i - 1)
		tops[i] = weapon.top
		weapon.top = top
	end
	type_.minfo.mod = if case.mod ~= nil then { name = case.mod } else nil
	local packer = recorder()
	local sample = type_.sample
	local ok, why = pcall(type_.createIcons, type_, packer)
	if ok then
		assert.truthy(type_.sample ~= sample, "a sample of its own")
		for _, image in packer.images do
			assert.truthy(image:isDisposed(), "an image is left")
		end
	end
	type_.minfo.mod = mod
	for name in case.fields do
		type_[name] = fields[name]
	end
	for i, top in tops do
		type_.weapons:get(i - 1).top = top
	end
	return if ok then table.concat(packer.added, "\n  ") else tostring(why)
end

return keep({ Core, Vars }, {
	["every unit type packs the icons Java's does"] = function()
		unitdraws.view({}, function()
			local bare = false
			Core.settings = Settings.new()
			Core.atlas = spriteAtlas(function()
				return bare
			end)
			local cases = json.decode(fs.readFile("data/upstream/vectors/units-icons.json"))
			local failures: { string } = {}
			local last: any = nil
			for i, case in cases do
				local type_ = Vars.content:unit(case.type)
				if type_ ~= last then
					type_:loadIcon()
					type_:load()
					last = type_
				end
				bare = case.bare
				local wanted = {}
				for k, icon in case.icons do
					wanted[k] = `{icon[1]} {icon[2]} {icon[3]}, {icon[4]}, {icon[5]}`
				end
				local got, want = pack(type_, case), table.concat(wanted, "\n  ")
				if got ~= want then
					table.insert(failures, `{case.type}, case {i}:\n  {got}\nJava's:\n  {want}`)
				end
				bare = false
			end
			assert.equal(table.concat(failures, "\n", 1, math.min(#failures, 5)), "", `{#failures} differ`)
			assert.equal(#cases, 3 * Vars.content:units().size)
		end)
	end,
})
