--!strict
-- Rodustry: original file (GPL-3.0).
-- Has Luau collect what nothing uses. There is no way to ask for that under Lune, so this makes garbage until what only a
-- weak table has is gone, a few times over. Returns the least memory in use meanwhile, in KB.
return function(): number
	local least = math.huge
	for _ = 1, 4 do
		local weak = setmetatable({ {} }, { __mode = "v" }) :: any
		while weak[1] ~= nil do
			for _ = 1, 1000 do
				local _garbage = table.create(16, 0)
			end
			least = math.min(least, collectgarbage("count"))
		end
	end
	return least
end
