--!strict
-- Rodustry: original file (GPL-3.0).
-- The title that a place gives a player (docs/API.md, "Titles"): a short word behind their name. What one may be, and how it is
-- written where names are.
local Title = {}

-- In letters.
Title.MOST = 16

-- Its color, of which no team's names are: Color.lightGray.
local COLOR = "bfbfbf"

-- What is wrong with a value as a title, or as another short text that `what` names, or nil.
function Title.wrong(value: any, what: string?): string?
	local name = what or "title"
	local length = if type(value) == "string" then utf8.len(value) else nil
	if length == nil or length < 1 or length > Title.MOST then
		return `{name} is a text of 1 to {Title.MOST} letters`
	end
	if string.match(value, "^%s") ~= nil or string.match(value, "%s$") ~= nil then
		return `{name} has a space before it or behind it`
	end
	for _, code in utf8.codes(value) do
		-- Line breaks and their like, those that turn the direction of the text around or can't be seen, and the game's icons, of which
		-- one is an admin's sign.
		if
			code < 0x20
			or (code >= 0x7f and code < 0xa0)
			or (code >= 0x200b and code <= 0x200f)
			or (code >= 0x2028 and code <= 0x202e)
			or (code >= 0x2060 and code <= 0x206f)
			or (code >= 0xe000 and code <= 0xf8ff)
			or code == 0xfeff
			or code >= 0xe0000
		then
			return string.format("%s has a letter that it can't have: U+%04X", name, code)
		end
	end
	return nil
end

-- In the markup of the game's fonts. A title's own brackets are only brackets.
function Title.markup(title: string): string
	return `[#{COLOR}]{(string.gsub(title, "%[", "[["))}[]`
end

local ESCAPES = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;" }

-- In Roblox's rich text.
function Title.rich(title: string): string
	return `<font color="#{COLOR}">{Title.plain(title)}</font>`
end

-- A text that rich text shows as it is.
function Title.plain(text: string): string
	return (string.gsub(text, "[&<>\"']", ESCAPES))
end

return table.freeze(Title)
