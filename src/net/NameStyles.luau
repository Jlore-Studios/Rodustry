--!strict
-- Rodustry: original file (GPL-3.0).
-- The name styles that a place gives its players (docs/API.md, "Name styles"): what one may be, how the server tells its clients
-- which there are, and the colors that the letters of a name have in one.
--
--   local styles = NameStyles.check({ wave = { colors = { "ff8800", "ffee00" }, moves = 4 } })     or an error that says what is wrong
--   NameStyles.read(NameStyles.write(styles))                    the same styles, over a text
--   NameStyles.markup("Ana", styles.wave, seconds)               for the game's fonts: "[#ff8800]A[][#ffb600]n[]..."
--   NameStyles.rich("Ana", styles.wave)                          the same for Roblox's rich text
--
-- A name is read over any floor, so each color is as light as the letters' dark outline asks for. Between two colors a letter's is
-- mixed as light is, and so it is never darker than both.
local Appearance = require("./Appearance")
local Pal = require("../core/graphics/Pal")
local Strings = require("../core/arc/util/Strings")
local Team = require("../core/game/Team") :: any

local NameStyles = {}

-- colors: each as red, green and blue, from 0 to 1, as amounts of light. moves: in how many seconds they go once along the
-- name, or nil if they stand still.
export type Style = { colors: { { number } }, moves: number? }
export type Styles = { [string]: Style }

NameStyles.MOST, NameStyles.MOST_COLORS = 100, 8
-- Faster ones flicker.
NameStyles.FASTEST, NameStyles.SLOWEST = 2, 60
-- How often in a second a moving one is another text.
NameStyles.STEPS = 10

-- The luminance from which letters stand out from black as WCAG has it for a text: 4.5 to 1.
local LIGHT = 0.175
-- How far apart two colors are, of 255 for each of the three, that nobody takes for the same.
local APART = 40

local function toLight(value: number): number
	return if value <= 0.04045 then value / 12.92 else ((value + 0.055) / 1.055) ^ 2.4
end

local function fromLight(light: number): number
	return if light <= 0.0031308 then light * 12.92 else 1.055 * light ^ (1 / 2.4) - 0.055
end

local function hexOf(red: number, green: number, blue: number): string
	return string.format(
		"%02x%02x%02x",
		math.round(fromLight(red) * 255),
		math.round(fromLight(green) * 255),
		math.round(fromLight(blue) * 255)
	)
end

local function colorOf(hex: string): { number }
	local out = {}
	for i = 1, 3 do
		out[i] = toLight((tonumber(string.sub(hex, 2 * i - 1, 2 * i), 16) :: number) / 255)
	end
	return out
end

local function luminance(color: { number }): number
	return 0.2126 * color[1] + 0.7152 * color[2] + 0.0722 * color[3]
end

-- The nearest color that is light enough, with more of white in it.
local function lighter(color: { number }): string
	local white = (LIGHT - luminance(color)) / (1 - luminance(color))
	local out = ""
	for i = 1, 3 do
		out ..= string.format("%02x", math.ceil(fromLight(color[i] + white * (1 - color[i])) * 255))
	end
	return out
end

-- Whose color a name could be taken for: a team's, or the one that admins write in.
local function owners(): { { name: string, hex: string } }
	local out = { { name = "admins", hex = string.sub(Pal.adminChat:toString(), 1, 6) } }
	for i, team in Team.baseTeams do
		out[i + 1] = { name = `the team {team.name}`, hex = string.sub(team.color:toString(), 1, 6) }
	end
	return out
end

local function isNear(one: string, other: string): boolean
	local sum = 0
	for i = 1, 5, 2 do
		local by = (tonumber(string.sub(one, i, i + 1), 16) :: number)
			- tonumber(string.sub(other, i, i + 1), 16) :: number
		sum += by * by
	end
	return sum < APART * APART
end

local function fail(why: string)
	error(`Rodustry: {why}`, 0)
end

local FIELDS = { colors = true, moves = true }

local function checked(id: string, given: any): Style
	if type(given) ~= "table" then
		fail(`the name style "{id}" is a table, not a {type(given)}`)
	end
	for field in given do
		if not FIELDS[field] then
			fail(`the name style "{id}" has no "{tostring(field)}": it has colors, and moves`)
		end
	end
	local colors, moves = given.colors, given.moves
	if type(colors) ~= "table" or #colors < 1 or #colors > NameStyles.MOST_COLORS then
		fail(`the name style "{id}" needs colors, a list of 1 to {NameStyles.MOST_COLORS}`)
	end
	local out: { { number } } = {}
	local count = 0
	for _ in colors do
		count += 1
	end
	for i = 1, count do
		local hex = colors[i]
		if type(hex) ~= "string" or string.match(hex, "^%x%x%x%x%x%x$") == nil then
			fail(`a color of the name style "{id}" is a text of six digits as "ffd700", not {tostring(hex)}`)
		end
		local color = colorOf(hex)
		if luminance(color) < LIGHT then
			fail(
				`the color {hex} of the name style "{id}" is too dark to read on every floor: {lighter(color)} is the nearest that isn't`
			)
		end
		out[i] = color
	end
	for _, owner in owners() do
		local all = true
		for i = 1, count do
			all = all and isNear(colors[i], owner.hex)
		end
		if all then
			fail(
				`a name in the style "{id}" would look like one of {owner.name}, whose color is {owner.hex}: take another color, or one more`
			)
		end
	end
	if moves ~= nil then
		if type(moves) ~= "number" or not (moves >= NameStyles.FASTEST and moves <= NameStyles.SLOWEST) then
			fail(
				`moves of the name style "{id}" is in how many seconds its colors go along the name, {NameStyles.FASTEST} to {NameStyles.SLOWEST}, not {tostring(
					moves
				)}`
			)
		elseif count == 1 then
			fail(`the name style "{id}" moves, and has only one color`)
		end
	end
	return { colors = out, moves = moves }
end

-- What a place gives, by id, as styles. Errors, saying why, if one can't be.
function NameStyles.check(given: any): Styles
	if type(given) ~= "table" then
		fail(`the name styles are a table by their ids, not a {type(given)}`)
	end
	local ids: { string } = {}
	for id in given do
		if not Appearance.isId(id) then
			fail(`a name style has an id of 1 to 64 letters, digits, "_", "-", ".", ":" and "/", not {tostring(id)}`)
		end
		table.insert(ids, id)
	end
	if #ids > NameStyles.MOST then
		fail(`there can be {NameStyles.MOST} name styles, not {#ids}`)
	end
	-- The first that is wrong is the same one each time.
	table.sort(ids)
	local out: Styles = {}
	for _, id in ids do
		out[id] = checked(id, given[id])
	end
	return out
end

-- A line for each: its id, its moves or a "-", and its colors.
function NameStyles.write(styles: Styles): string
	local lines = {}
	for id, style in styles do
		local colors = {}
		for i, color in style.colors do
			colors[i] = hexOf(color[1], color[2], color[3])
		end
		table.insert(lines, `{id} {style.moves or "-"} {table.concat(colors, ",")}`)
	end
	table.sort(lines)
	return table.concat(lines, "\n")
end

function NameStyles.read(text: string): Styles
	local out: Styles = {}
	for id, moves, colors in string.gmatch(text, "(%S+) (%S+) ([%x,]+)") do
		local list = {}
		for hex in string.gmatch(colors :: string, "%x%x%x%x%x%x") do
			table.insert(list, colorOf(hex))
		end
		out[id :: string] = { colors = list, moves = tonumber(moves) }
	end
	return out
end

-- What goes with the letter before it: accents, and the parts that an emoji is joined of.
local function joins(code: number): boolean
	return (code >= 0x300 and code <= 0x36f)
		or (code >= 0x20d0 and code <= 0x20ff)
		or code == 0x200d
		or (code >= 0xfe00 and code <= 0xfe0f)
		or (code >= 0x1f3fb and code <= 0x1f3ff)
end

-- The letters of a name, without the colors that it says itself.
local function lettersOf(name: string): { string }
	local plain = string.gsub(Strings.stripColors(name), "%[%[", "[")
	local out: { string } = {}
	local joined = false
	for _, code in utf8.codes(plain) do
		if #out > 0 and (joined or joins(code)) then
			out[#out] ..= utf8.char(code)
		else
			table.insert(out, utf8.char(code))
		end
		joined = code == 0x200d
	end
	return out
end

-- The color of each of so many letters, at a time in seconds. One that moves stands still without a time.
function NameStyles.colors(style: Style, count: number, seconds: number?): { string }
	local colors, moves = style.colors, style.moves
	local out = {}
	for i = 1, count do
		-- Where it is among the colors, from 0.
		local at: number
		if moves ~= nil then
			-- Round and round: the first color follows the last.
			at = (((i - 1) / count - (seconds or 0) / moves) % 1) * #colors
		else
			at = if count > 1 then (i - 1) / (count - 1) * (#colors - 1) else 0
		end
		local whole = math.floor(at)
		local part = at - whole
		local from, to = colors[whole % #colors + 1], colors[(whole + 1) % #colors + 1]
		out[i] = hexOf(
			from[1] + (to[1] - from[1]) * part,
			from[2] + (to[2] - from[2]) * part,
			from[3] + (to[3] - from[3]) * part
		)
	end
	return out
end

local function written(
	name: string,
	style: Style,
	seconds: number?,
	each: (color: string, letters: string) -> string
): string
	local letters = lettersOf(name)
	local colors = NameStyles.colors(style, #letters, seconds)
	local out: { string } = {}
	local from = 1
	for i in letters do
		if colors[i + 1] ~= colors[from] then
			table.insert(out, each(colors[from], table.concat(letters, "", from, i)))
			from = i + 1
		end
	end
	return table.concat(out)
end

-- The name in the markup of the game's fonts. What follows it has the color that what comes before it has.
function NameStyles.markup(name: string, style: Style, seconds: number?): string
	return written(name, style, seconds, function(color: string, letters: string): string
		return `[#{color}]{(string.gsub(letters, "%[", "[["))}[]`
	end)
end

local ESCAPES = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;" }

-- The name in Roblox's rich text.
function NameStyles.rich(name: string, style: Style, seconds: number?): string
	return written(name, style, seconds, function(color: string, letters: string): string
		return `<font color="#{color}">{(string.gsub(letters, "[&<>\"']", ESCAPES))}</font>`
	end)
end

-- Which moment of a second a moving style shows: as long as it is the same, so is the text.
function NameStyles.moment(seconds: number): number
	return math.floor(seconds * NameStyles.STEPS) / NameStyles.STEPS
end

return table.freeze(NameStyles)
