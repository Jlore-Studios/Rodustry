--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client shows otherwise than upstream's renderer does and may: each by its name, with why. tools/sight has the plain picture do the
-- same, or the client leave it, so that everything else that differs is seen. With ALL=1 nothing is allowed.
local process = require("@lune/process")

local allowed = {}

allowed.reasons = {
	order = "in one layer a crowd lies by its type's number and its team's, over the units that aren't in one, and not as the group has them: "
		.. "the same from picture to picture (docs/lanes/recipes.md)",
	insects = "four insects of a type or more have the legs of one that walks straight on, by how far each has walked "
		.. "(src/view/Strides, docs/lanes/crowds.md)",
}

function allowed.is(name: string): boolean
	assert((allowed.reasons :: any)[name] ~= nil, name)
	return process.env.ALL == nil
end

-- Has the insects of a view keep their own legs.
function allowed.insects(view: any)
	if view ~= nil and allowed.is("insects") then
		for _, its in view.strides.kinds do
			if its.insect then
				its.able = false
			end
		end
	end
end

-- Remembers which units are drawn as a crowd. Returns who are.
function allowed.watch(pictures: any): { [any]: boolean }
	local joined: { [any]: boolean } = {}
	local join = getmetatable(pictures).join
	function pictures.join(own: any, list: any, unit: any): boolean
		local is = join(own, list, unit)
		joined[unit] = is or nil
		return is
	end
	return joined
end

-- What draws a group (Renderer.drawGroup) as upstream does, but for the order.
function allowed.ordered(joined: { [any]: boolean }): ((group: any, draw: (any) -> ()) -> ())?
	if not allowed.is("order") then
		return nil
	end
	return function(group: any, draw: (any) -> ())
		local crowds, places = {}, {}
		group:draw(function(item: any)
			if joined[item] then
				table.insert(crowds, item)
				places[item] = #crowds
			else
				draw(item)
			end
		end)
		table.sort(crowds, function(a, b)
			if a.type ~= b.type then
				return a.type.id < b.type.id
			elseif a.team ~= b.team then
				return a.team.id < b.team.id
			end
			return places[a] < places[b]
		end)
		for _, unit in crowds do
			draw(unit)
		end
	end
end

return allowed
