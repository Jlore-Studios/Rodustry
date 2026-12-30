--!strict
-- Rodustry: original file (GPL-3.0).
-- The counts of tools/states: what each is, by how much it may grow, the file they are kept in, and what of a new run got worse.
local Counts = {}

-- `share` is how much more a count may be before the check fails, and `least` what is no difference at all, in a frame. Every run of the same code
-- has nearly the same: what is left is work that is spread over frames and the order of tables.
type Column = { name: string, share: number, least: number, stands: boolean? }
Counts.COLUMNS = {
	{ name = "calls", share = 0.05, least = 50 },
	{ name = "calls, most", share = 0.15, least = 500 },
	{ name = "sprites", share = 0.03, least = 3, stands = true },
	{ name = "interface", share = 0.03, least = 3, stands = true },
	{ name = "created", share = 0.1, least = 1 },
	{ name = "destroyed", share = 0.1, least = 1 },
	{ name = "moved", share = 0.05, least = 3 },
	{ name = "resized", share = 0.05, least = 3 },
	{ name = "recolored", share = 0.05, least = 3 },
	{ name = "re-imaged", share = 0.05, least = 3 },
	{ name = "shown", share = 0.1, least = 2 },
	{ name = "guis laid out", share = 0.1, least = 0.2 },
	{ name = "objects laid out", share = 0.1, least = 20 },
	{ name = "images written", share = 0.1, least = 0.5 },
	{ name = "tiles lit", share = 0.05, least = 10 },
	{ name = "bytes", share = 0.1, least = 40 },
} :: { Column }

export type State = { state: string, frames: number, counts: { [string]: number }, functions: { { any } }? }
export type Change = { state: string, count: string, before: number, now: number, worse: boolean }

local PROPERTIES: { [string]: string } = {
	CFrame = "moved",
	Position = "moved",
	Size = "resized",
	Color = "recolored",
	Transparency = "recolored",
	Texture = "re-imaged",
	Image = "re-imaged",
	ColorMapContent = "re-imaged",
	Visible = "shown",
	Enabled = "shown",
}

-- Which count something that Roblox was told goes into, "Decal.Color3" or "new Part": nil for none.
function Counts.kindOf(key: string): string?
	if key == "parts moved" then
		return "moved"
	elseif string.sub(key, 1, 4) == "new " then
		return "created"
	elseif string.sub(key, 1, 14) == "EditableImage:" then
		return if string.find(key, ":Read", 1, true) ~= nil then nil else "images written"
	elseif key == "EditableMesh:SetColor" then
		return "tiles lit"
	elseif string.sub(key, -8) == ":Destroy" then
		return "destroyed"
	end
	local name = string.match(key, "%.(%w+)$")
	if name == nil then
		return nil
	elseif PROPERTIES[name] ~= nil then
		return PROPERTIES[name]
	elseif string.find(name, "Color3$") ~= nil or string.find(name, "Transparency$") ~= nil then
		return "recolored"
	elseif
		string.find(name, "^ImageRect") ~= nil
		or string.find(name, "^UV") ~= nil
		or string.find(name, "Content$") ~= nil
	then
		return "re-imaged"
	end
	return nil
end

-- What differs in the states that both have, by more than a count may, in the order of the table.
function Counts.compare(kept: { State }, now: { State }): ({ Change }, { string })
	local changes: { Change }, missing: { string } = {}, {}
	local before: { [string]: State } = {}
	for _, one in kept do
		before[one.state] = one
	end
	for _, one in now do
		local old = before[one.state]
		if old == nil then
			table.insert(missing, one.state)
			continue
		end
		for _, column in Counts.COLUMNS do
			local a, b = old.counts[column.name] or 0, one.counts[column.name] or 0
			-- What a state that is counted whole may differ by is as much as one frame's.
			if math.abs(b - a) > math.max(column.least, a * column.share) then
				table.insert(changes, { state = one.state, count = column.name, before = a, now = b, worse = b > a })
			end
		end
	end
	return changes, missing
end

-- The states to keep: the new ones in their places among the kept, or alone if all were counted.
function Counts.merge(kept: { State }, now: { State }, all: boolean): { State }
	if all then
		return now
	end
	local out, by = {}, {} :: { [string]: State }
	for _, one in now do
		by[one.state] = one
	end
	for i, one in kept do
		out[i] = by[one.state] or one
		by[one.state] = nil :: any
	end
	for _, one in now do
		if by[one.state] ~= nil then
			table.insert(out, one)
		end
	end
	return out
end

local function number(value: number): string
	return if value >= 100 or value % 1 == 0 then string.format("%.0f", value) else string.format("%.1f", value)
end

function Counts.text(states: { State }): string
	local head, line = { "state" }, { "---" }
	for i, column in Counts.COLUMNS do
		head[i + 1], line[i + 1] = column.name, "---"
	end
	local out = { `| {table.concat(head, " | ")} |`, `|{table.concat(line, "|")}|` }
	for _, one in states do
		local cells = { one.state }
		for i, column in Counts.COLUMNS do
			cells[i + 1] = number(one.counts[column.name] or 0)
		end
		table.insert(out, `| {table.concat(cells, " | ")} |`)
	end
	return table.concat(out, "\n")
end

-- The kept file: a state a line, so that a change of one is a line of the diff.
function Counts.write(states: { State }): string
	local out = {}
	for i, one in states do
		local counts = {}
		for n, column in Counts.COLUMNS do
			counts[n] = `"{column.name}":{one.counts[column.name] or 0}`
		end
		out[i] = `\{"state":"{one.state}","frames":{one.frames},"counts":\{{table.concat(counts, ",")}}}`
	end
	return `[\n{table.concat(out, ",\n")}\n]\n`
end

return Counts
