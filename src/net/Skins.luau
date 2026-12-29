--!strict
-- Rodustry: original file (GPL-3.0).
-- The skins that a place gives units and turrets (docs/API.md, "Skins"): what one may be, and how the server tells its clients
-- which there are. src/view/Paints paints them.
--
--   local skins = Skins.check({ lava = { colors = { "0b0708", "a58a80" }, pattern = "cracks", paint = { "ff5418" } } })
--                                          or an error that says what is wrong
--   Skins.read(Skins.write(skins))         the same skins, over a text
local Appearance = require("./Appearance")

local Skins = {}

-- colors: from what a sprite has darkest to what it has lightest, each red, green and blue from 0 to 255. pattern: what is
-- painted over it in the colors of paint, or nil. glows: whether that shines by itself.
export type Skin = { colors: { { number } }, pattern: string?, paint: { { number } }, glows: boolean }
export type Skins = { [string]: Skin }

Skins.MOST, Skins.MOST_COLORS, Skins.MOST_PAINT = 100, 6, 3
Skins.PATTERNS = table.freeze({ "camo", "circuit", "cracks", "hive", "shine", "stars", "stripes", "tiger" })

local FIELDS = { colors = true, pattern = true, paint = true, glows = true }

local function fail(why: string)
	error(`Rodustry: {why}`, 0)
end

local function colorOf(hex: string): { number }
	local out = {}
	for i = 1, 3 do
		out[i] = tonumber(string.sub(hex, 2 * i - 1, 2 * i), 16) :: number
	end
	return out
end

local function colorsOf(id: string, what: string, given: any, least: number, most: number): { { number } }
	local count = 0
	if type(given) == "table" then
		for _ in given do
			count += 1
		end
	end
	if type(given) ~= "table" or count ~= #given or count < least or count > most then
		fail(`the skin "{id}" needs {what}, a list of {least} to {most}`)
	end
	local out = {}
	for i, hex in given do
		if type(hex) ~= "string" or string.match(hex, "^%x%x%x%x%x%x$") == nil then
			fail(`a color of the skin "{id}" is a text of six digits as "ffd700", not {tostring(hex)}`)
		end
		out[i] = colorOf(hex)
	end
	return out
end

local function checked(id: string, given: any): Skin
	if type(given) ~= "table" then
		fail(`the skin "{id}" is a table, not a {type(given)}`)
	end
	for field in given do
		if not FIELDS[field] then
			fail(`the skin "{id}" has no "{tostring(field)}": it has colors, pattern, paint and glows`)
		end
	end
	local pattern, glows = given.pattern, given.glows
	if pattern ~= nil and table.find(Skins.PATTERNS, pattern) == nil then
		fail(`the pattern of the skin "{id}" is one of {table.concat(Skins.PATTERNS, ", ")}, not {tostring(pattern)}`)
	elseif glows ~= nil and type(glows) ~= "boolean" then
		fail(`glows of the skin "{id}" is true or false`)
	elseif (pattern == nil) ~= (given.paint == nil) then
		fail(`the skin "{id}" has either a pattern and the colors of its paint, or neither`)
	end
	return {
		colors = colorsOf(id, "colors", given.colors, 2, Skins.MOST_COLORS),
		pattern = pattern,
		paint = if pattern ~= nil then colorsOf(id, "paint", given.paint, 1, Skins.MOST_PAINT) else {},
		glows = glows == true,
	}
end

-- What a place gives, by id, as skins. Errors, saying why, if one can't be.
function Skins.check(given: any): Skins
	if type(given) ~= "table" then
		fail(`the skins are a table by their ids, not a {type(given)}`)
	end
	local ids: { string } = {}
	for id in given do
		if not Appearance.isId(id) then
			fail(`a skin has an id of 1 to 64 letters, digits, "_", "-", ".", ":" and "/", not {tostring(id)}`)
		end
		table.insert(ids, id)
	end
	if #ids > Skins.MOST then
		fail(`there can be {Skins.MOST} skins, not {#ids}`)
	end
	-- The first that is wrong is the same one each time.
	table.sort(ids)
	local out: Skins = {}
	for _, id in ids do
		out[id] = checked(id, given[id])
	end
	return out
end

local function written(colors: { { number } }): string
	local out = {}
	for i, color in colors do
		out[i] = string.format("%02x%02x%02x", color[1], color[2], color[3])
	end
	return if #out > 0 then table.concat(out, ",") else "-"
end

-- A line for each: its id, its pattern or a "-", whether that glows, its colors and its paint or a "-".
function Skins.write(skins: Skins): string
	local lines = {}
	for id, skin in skins do
		table.insert(
			lines,
			`{id} {skin.pattern or "-"} {if skin.glows then 1 else 0} {written(skin.colors)} {written(skin.paint)}`
		)
	end
	table.sort(lines)
	return table.concat(lines, "\n")
end

local function listOf(text: string): { { number } }
	local out = {}
	for hex in string.gmatch(text, "%x%x%x%x%x%x") do
		table.insert(out, colorOf(hex))
	end
	return out
end

function Skins.read(text: string): Skins
	local out: Skins = {}
	for id, pattern, glows, colors, paint in string.gmatch(text, "(%S+) (%S+) ([01]) (%S+) (%S+)") do
		out[id :: string] = {
			colors = listOf(colors :: string),
			pattern = if pattern == "-" then nil else pattern,
			paint = listOf(paint :: string),
			glows = glows == "1",
		}
	end
	return out
end

return table.freeze(Skins)
