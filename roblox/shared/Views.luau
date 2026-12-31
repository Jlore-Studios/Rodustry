--!strict
-- Rodustry: original file (GPL-3.0).
-- Where the camera of a world behind a menu may be (docs/API.md, "A world behind a menu"), as a text that the server has for its
-- clients (Remotes.Said): "campaign,64,45,74,38;hex,64,137,80,40". The middle of each view is a tile, and its width and height are how
-- many of them are to be seen, at least.
local Views = {}

-- The attribute of a player that says where their client is to look, by a view's name or as a place of its own.
Views.LOOK = "RodustryLook"
-- And the one that says how much of it is seen: "all", which is what none means too, "dimmed", as behind a page that lets a part of it through, or
-- "none", as behind one that covers it.
Views.SEEN = "RodustrySeen"
Views.HOW = { "all", "dimmed", "none" }
-- And the one that says which view is to be made ready ahead, if any.
Views.NEXT = "RodustryNext"
-- What a client tells the server (roblox/server/Game): that all of a view is there. { type = "whole", view = "hex", next = true }, next for one that it
-- made ready, and false for the one that is seen.
Views.WHOLE = "whole"

export type View = { name: string, x: number, y: number, width: number, height: number }

local function viewOf(text: string): View?
	local parts = string.split(text, ",")
	-- Without a name it is a place of its own: "64,45,74,38".
	local name = if #parts == 5 then table.remove(parts, 1) :: string else text
	if #parts ~= 4 then
		return nil
	end
	local numbers = {}
	for i, part in parts do
		local value = tonumber(part)
		if value == nil or value - value ~= 0 or (i > 2 and value <= 0) then
			return nil
		end
		numbers[i] = value
	end
	return { name = name, x = numbers[1], y = numbers[2], width = numbers[3], height = numbers[4] }
end

function Views.write(views: { View }): string
	local out = {}
	for i, view in views do
		out[i] = `{view.name},{view.x},{view.y},{view.width},{view.height}`
	end
	return table.concat(out, ";")
end

function Views.read(text: string): { View }
	local out = {}
	for _, one in string.split(text, ";") do
		local view = viewOf(one)
		if view ~= nil then
			table.insert(out, view)
		end
	end
	return out
end

-- The one that is asked for by its name, or a place as "x,y,width,height". Nil if it is neither.
function Views.find(views: { View }, asked: string): View?
	for _, view in views do
		if view.name == asked then
			return view
		end
	end
	return viewOf(asked)
end

return Views
