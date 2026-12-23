--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs that draw text: the fonts of VectorsView.fonts, made of the same font files, as the game's.
local fs = require("@lune/fs")
local json = require("../tools/json")
local ByteArrayInputStream = require("../src/core/java/ByteArrayInputStream")
local Fi = require("../src/core/arc/files/Fi")
local Font = require("../src/core/arc/graphics/g2d/Font")
local Fonts = require("../src/core/ui/Fonts")
local Texture = require("../src/core/arc/graphics/Texture")
local TextureRegion = require("../src/core/arc/graphics/g2d/TextureRegion")

local gamefonts = {}

-- VectorsView.font: a font of a file's text, on a texture of its name.
function gamefonts.font(name: string, text: string): any
	local Memory: any = setmetatable({}, Fi :: any)
	Memory.__index = Memory
	function Memory.read(_self: any): any
		return ByteArrayInputStream.new(buffer.fromstring(text))
	end
	local file = setmetatable(Fi.new(`{name}.fnt`) :: any, Memory)
	return Font.new(Font.FontData.new(file, false), TextureRegion.new(Texture.new(name, 512, 512)), true)
end

-- The fonts of these files, by name, as Fonts' own.
function gamefonts.load(files: { [string]: string })
	for name, text in files do
		(Fonts :: any)[name] = gamefonts.font(name, text)
	end
end

-- The file of the font that the buildings' texts are in: VectorsView.worldFont.
function gamefonts.world(): string
	return json.decode(fs.readFile("data/upstream/vectors/gamefonts.json")).world
end

return gamefonts
