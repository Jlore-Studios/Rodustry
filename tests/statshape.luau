--!strict
-- Rodustry: original file (GPL-3.0).
-- A Stats' shape as tools/extract/Vectors.java writes it (stats()): each category and stat, in toMap's sorted
-- order, with how many values the stat holds. The consumer display specs share it.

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

return statshape
