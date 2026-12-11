--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/Colors.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: translated to Luau.

-- A general purpose class containing named colors that can be changed at will. For example, the markup language
-- defined by the BitmapFontCache class uses this class to retrieve colors. Custom colors can be defined here.
-- @author davebaol
--
-- The translation:
-- - The map is an OrderedMap, as Java's is. reset() adds each name's lowercase form, underscores dropped, by walking
--   map.copy(), an ObjectMap, so those come in the ObjectMap's hash order, as Java's do (the spec holds the order to
--   Java's).
-- - The names are ASCII, so Java's toLowerCase(Locale.ROOT) of one is string.lower.
local Color = require("./Color")
local OrderedMap = require("../struct/OrderedMap")

local Colors = {}

local map = OrderedMap.new()

-- Returns the color map.
function Colors.getColors(): OrderedMap.OrderedMap
	return map
end

-- The color mapped to name, or nil.
function Colors.get(name: string): Color.Color?
	return map:get(name)
end

-- Maps name to color, and returns the color it was mapped to before, or nil.
function Colors.put(name: string, color: Color.Color): Color.Color?
	return map:put(name, color)
end

-- Resets the color map to the predefined colors.
function Colors.reset()
	map:clear()
	map:put("CLEAR", Color.clear)
	map:put("BLACK", Color.black)

	map:put("WHITE", Color.white)
	map:put("LIGHT_GRAY", Color.lightGray)
	map:put("GRAY", Color.gray)
	map:put("DARK_GRAY", Color.darkGray)
	map:put("LIGHT_GREY", Color.lightGray)
	map:put("GREY", Color.gray)
	map:put("DARK_GREY", Color.darkGray)

	map:put("BLUE", Color.royal) -- overridden for better visuals
	map:put("NAVY", Color.navy)
	map:put("ROYAL", Color.royal)
	map:put("SLATE", Color.slate)
	map:put("SKY", Color.sky)
	map:put("CYAN", Color.cyan)
	map:put("TEAL", Color.teal)

	map:put("GREEN", Color.valueOf("38d667")) -- overridden for better visuals
	map:put("ACID", Color.acid)
	map:put("LIME", Color.lime)
	map:put("FOREST", Color.forest)
	map:put("OLIVE", Color.olive)

	map:put("YELLOW", Color.yellow)
	map:put("GOLD", Color.gold)
	map:put("GOLDENROD", Color.goldenrod)
	map:put("ORANGE", Color.orange)

	map:put("BROWN", Color.brown)
	map:put("TAN", Color.tan)
	map:put("BRICK", Color.brick)

	map:put("RED", Color.valueOf("e55454")) -- overridden for better visuals
	map:put("SCARLET", Color.scarlet)
	map:put("CRIMSON", Color.crimson)
	map:put("CORAL", Color.coral)
	map:put("SALMON", Color.salmon)
	map:put("PINK", Color.pink)
	map:put("MAGENTA", Color.magenta)

	map:put("PURPLE", Color.purple)
	map:put("VIOLET", Color.violet)
	map:put("MAROON", Color.maroon)

	-- lowercase versions
	map:copy():each(function(key: string, val: Color.Color)
		map:put((string.gsub(string.lower(key), "_", "")), val)
	end)
end

Colors.reset()

return Colors
