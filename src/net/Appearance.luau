--!strict
-- Rodustry: original file (GPL-3.0).
-- How a server tells its clients the appearances of the public API (docs/API.md, "Appearance"): as the texts of upstream's
-- packet for what is a server's own, clientPacketReliable. A client that listens for no such type hears nothing.
--
-- A text is a line for each: what it is of, the skin and the name style, with tabs between, and a player's title behind a third
-- if they have one. An empty one is none, and a line with none of them takes the appearance away.
--   U <unit's id>, B <tile's x> <y>, P <player's entity id>
local Appearance = {}

Appearance.TYPE = "rodustry-appearance"
-- A text of a packet can have 65,535 bytes.
local MOST = 30000

-- What something looks like, by ids that only a renderer knows more of. title: a player's, as it is shown (Title).
export type Look = { skin: string?, nameStyle: string?, title: string? }
-- of: "U 5", "B 3 4" or "P 2"
export type Told = { of: string, look: Look }

local LONGEST = 64

-- Whether a value can be an id: a sprite's name ends with a skin's (Rodustry's own renderer), after an "@".
function Appearance.isId(id: any): boolean
	return type(id) == "string" and #id <= LONGEST and string.match(id, "^[%w_%-%.:/]+$") ~= nil
end

function Appearance.write(all: { Told }): { string }
	local texts: { string } = {}
	local lines: { string } = {}
	local size = 0
	for _, told in all do
		local line = `{told.of}\t{told.look.skin or ""}\t{told.look.nameStyle or ""}`
		if told.look.title ~= nil then
			line ..= `\t{told.look.title}`
		end
		if size + #line + 1 > MOST then
			table.insert(texts, table.concat(lines, "\n"))
			lines, size = {}, 0
		end
		table.insert(lines, line)
		size += #line + 1
	end
	if #lines > 0 then
		table.insert(texts, table.concat(lines, "\n"))
	end
	return texts
end

-- Puts what a text says into looks, by what it is of.
function Appearance.read(text: string, looks: { [string]: Look })
	for line in string.gmatch(text, "[^\n]+") do
		local of, skin, nameStyle, title = string.match(line, "^([UBP] [%-%d ]+)\t([^\t]*)\t([^\t]*)\t?([^\t]*)$")
		if of == nil then
			continue
		end
		local look: Look = {
			skin = if skin == "" then nil else skin,
			nameStyle = if nameStyle == "" then nil else nameStyle,
			title = if title == "" then nil else title,
		}
		looks[of] = if next(look) == nil then nil :: any else table.freeze(look)
	end
end

return table.freeze(Appearance)
