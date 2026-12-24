--!strict
-- Rodustry: original file (GPL-3.0).
-- How a server tells its clients who watches (docs/API.md, "Watching"): as the texts of upstream's packet for what is a
-- server's own, clientPacketReliable. A client that listens for no such type hears nothing.
--
-- To whoever watches, what they see now, one line of fields with tabs between:
--   ME, the entity id of the player they follow (empty for none), the id of the team whose view it is, and what they may:
--   "s" if there is somebody else to step to, "p" if they may play, "e" if they see everything
-- To everyone, all who watch: ALL, and a line for each with the entity id of whom they follow (empty for none), and
-- their name. Each such text takes the place of the last.
local WatchNews = {}

WatchNews.TYPE = "rodustry-watch"

local ME, ALL = "ME", "ALL"
-- A text of a packet can have 65,535 bytes.
local MOST = 30000

export type Me = {
	-- the entity id of the player whom they follow; nil while that is nobody
	follows: number?,
	-- the id of the team whose view they have
	team: number,
	-- whether there is somebody else to step to
	steps: boolean,
	-- whether they may ask to play
	canPlay: boolean,
	-- whether they see everything, and follow nobody
	everything: boolean,
}
export type Watcher = { name: string, follows: number? }

function WatchNews.writeMe(me: Me): string
	local may = (if me.steps then "s" else "")
		.. (if me.canPlay then "p" else "")
		.. (if me.everything then "e" else "")
	return `{ME}\t{me.follows or ""}\t{me.team}\t{may}`
end

-- As many as one packet holds, which is some hundreds.
function WatchNews.writeAll(all: { Watcher }): string
	local lines, size = { ALL }, #ALL
	for _, one in all do
		local line = `{one.follows or ""}\t{(string.gsub(one.name, "%c", " "))}`
		size += #line + 1
		if size > MOST then
			break
		end
		table.insert(lines, line)
	end
	return table.concat(lines, "\n")
end

-- What a text says: one of the two, or neither if it is none of these.
function WatchNews.read(text: string): (Me?, { Watcher }?)
	local follows, team, may = string.match(text, `^{ME}\t(%-?%d*)\t(%d+)\t(%l*)$`)
	if team ~= nil then
		return {
			follows = tonumber(follows),
			team = tonumber(team) :: number,
			steps = string.find(may, "s") ~= nil,
			canPlay = string.find(may, "p") ~= nil,
			everything = string.find(may, "e") ~= nil,
		},
			nil
	elseif string.match(text, "^[^\n]*") ~= ALL then
		return nil, nil
	end
	local all: { Watcher } = {}
	for id, name in string.gmatch(text, "\n(%-?%d*)\t([^\n]*)") do
		table.insert(all, { name = name :: string, follows = tonumber(id) })
	end
	return nil, all
end

return table.freeze(WatchNews)
