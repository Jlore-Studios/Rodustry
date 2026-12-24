--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player's interface shows, to compare two of its pictures.
local clients = require("./clients")
local players = require("./players")

local pictures = {}

-- Lune has no value for a property that wasn't set.
local function read(object: any, name: string): any
	local ok, value = pcall(function(): any
		return object[name]
	end)
	return if ok then value else nil
end

-- What is on the screen, one line for each sprite: its kind, its place, its size and what it shows. What is all clear isn't seen.
function pictures.of(player: players.Player): { string }
	local out = {}
	for _, object in clients.interface(player) do
		local text, image = read(object, "Text"), read(object, "Image")
		local clear = if text ~= nil
			then read(object, "TextTransparency")
			elseif image ~= nil then read(object, "ImageTransparency")
			else read(object, "BackgroundTransparency")
		if clear == nil or clear < 0.99 then
			table.insert(out, `{object.ClassName} {object.Position} {object.Size} {text or image or ""}`)
		end
	end
	table.sort(out)
	return out
end

-- What only one of them has.
function pictures.differs(a: { string }, b: { string }): { string }
	local counts: { [string]: number } = {}
	for _, line in a do
		counts[line] = (counts[line] or 0) + 1
	end
	for _, line in b do
		counts[line] = (counts[line] or 0) - 1
	end
	local out = {}
	for line, count in counts do
		if count ~= 0 then
			table.insert(out, `{if count > 0 then "kept" else "whole"}: {line}`)
		end
	end
	table.sort(out)
	return out
end

return pictures
