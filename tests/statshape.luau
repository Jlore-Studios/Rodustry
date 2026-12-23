--!strict
-- Rodustry: original file (GPL-3.0).
-- A Stats' shape as tools/extract/Vectors.java writes it (stats()): each category and stat, in toMap's sorted
-- order, with how many values the stat holds. The consumer display specs share it.
-- And what a value that is plain text shows.

local statshape = {}

function statshape.shape(stats: any): string
	local parts = {}
	for _, entry in stats:toMap():entries() do
		for _, inner in entry.value:entries() do
			table.insert(parts, `{entry.key.name}>{inner.key.name}:{inner.value.size}`)
		end
	end
	return table.concat(parts, ";")
end

-- What a value puts in a table: each text, whether its cell was set to the left, and its tooltip.
function statshape.shown(value: (any) -> ()): { { any } }
	local out: { { any } } = {}
	value({
		add = function(_self: any, text: string): any
			local entry: { any } = { text, false }
			table.insert(out, entry)
			return {
				left = function(cell: any): any
					entry[2] = true
					return cell
				end,
				tooltip = function(cell: any, tip: string): any
					entry[3] = tip
					return cell
				end,
			}
		end,
		row = function() end,
	})
	return out
end

-- The texts a stat's values show, a list to each value, or nil when the stats hold no such stat.
function statshape.texts(stats: any, statName: string): { { string } }?
	for _, entry in stats:toMap():entries() do
		for _, inner in entry.value:entries() do
			if inner.key.name == statName then
				local out = {}
				for _, value in inner.value do
					local texts = {}
					for _, text in statshape.shown(value) do
						table.insert(texts, text[1])
					end
					table.insert(out, texts)
				end
				return out
			end
		end
	end
	return nil
end

return statshape
