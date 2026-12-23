--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/input/InputHandler.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: QueryEachable, which the blocks' plans are found by.

-- A player's input: what they place, configure and command.
--
-- The translation: QueryEachable's fallback is varargs in Java, and an array here. Its two finds are one, told apart by
-- whether a size comes before the check.
--
-- Not yet ported: everything but QueryEachable. The handler itself is a client's; its remote methods are the server's.
local Vars = require("../Vars")

local tilesize = Vars.tilesize

local InputHandler = {}

-- In the interest of preserving compatibility, this implementation replaces Eachable with its own methods, and requires
-- blocks to cast it to use it properly. It's a massive hack.
local QueryEachable = {}
QueryEachable.__index = QueryEachable
InputHandler.QueryEachable = QueryEachable

export type QueryEachable = typeof(setmetatable({} :: { tree: any, fallback: { any } }, QueryEachable))

function QueryEachable.new(tree: any, fallback: { any }): QueryEachable
	return setmetatable({ tree = tree, fallback = fallback }, QueryEachable)
end

--you're not supposed to use this method anymore
function QueryEachable.each(_self: QueryEachable, _cons: (any) -> ()) end

function QueryEachable.find(self: QueryEachable, x: number, y: number, a: any, b: any?): any
	local size: number, check: any = a, b
	if check == nil then
		size, check = 1, a
	end
	if self.tree ~= nil then
		local plan = self.tree:find(
			x * tilesize - tilesize / 2 * size,
			y * tilesize - tilesize / 2 * size,
			size * tilesize,
			size * tilesize,
			check
		)
		if plan ~= nil then
			return plan
		end
	end
	for _, fallback in self.fallback do
		local result = fallback:find(check)
		if result ~= nil then
			return result
		end
	end
	return nil
end

function QueryEachable.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == QueryEachable
end

return InputHandler
