--!strict
-- Rodustry: original file (GPL-3.0).
-- Every screen of the interface after things changed behind it: what the client shows, which acts and draws each piece when it is due
-- (src/view/Panes), beside the same drawn whole, as upstream does in every frame.
--
--   lune run tools/sight/faces menu window        the lists: menu, full, game, categories, players, blocks, editor,
--                                                 hints, campaign
--   lune run tools/sight/faces game phone         the sizes of tests/roblox/screens.luau
--   PART=2/4 lune run tools/sight/faces blocks phone    the second of four parts of the list
--   EASE=2 LATE=45 ...                            as on a client with much to do, at that step of roblox/client/Ease
local process = require("@lune/process")

local clients = require("../../tests/roblox/clients")
local behind = require("./behind")
local screens = require("../../tests/roblox/screens")

local Panes = require("../../src/view/Panes") :: any
local Vars = require("../../src/core/Vars") :: any

-- After how many frames of a 60th what changed has to be there. A piece waits a fifth of a second at most (Panes.LONG), and some of upstream's
-- grow by one thing in each of their turns, as what the core has does by an item.
local LATE = tonumber(process.env.LATE) or 30
-- How many lines to say of a screen.
local MOST = tonumber(process.env.MOST) or 8

if process.env.EASE ~= nil then
	local entry = clients.entry
	clients.entry = function(player: any): (any, { [string]: boolean })
		local rendered, hidden = entry(player)
		player.world.load("roblox/client/Ease").LEAST = assert(tonumber(process.env.EASE))
		return rendered, hidden
	end
end

local PROPERTIES = {
	"Position",
	"Size",
	"Rotation",
	"Text",
	"TextColor3",
	"TextTransparency",
	"TextSize",
	"Image",
	"ImageColor3",
	"ImageTransparency",
	"ImageRectOffset",
	"ImageRectSize",
	"SliceCenter",
	"SliceScale",
	"BackgroundColor3",
	"BackgroundTransparency",
}

-- Lune has no value for a property that wasn't set.
local function read(object: any, name: string): any
	local ok, value = pcall(function(): any
		return object[name]
	end)
	return if ok then value else nil
end

local function short(value: any): string
	if typeof(value) == "Color3" then
		return string.format("%d,%d,%d", value.R * 255 + 0.5, value.G * 255 + 0.5, value.B * 255 + 0.5)
	elseif type(value) == "number" then
		return tostring(math.round(value * 100) / 100)
	end
	return tostring(value)
end

-- A line for each sprite that is seen.
local function lines(shown: any): { string }
	local out = {}
	for _, object in clients.interface(shown.player) do
		local text, image = read(object, "Text"), read(object, "Image")
		local clear = if text ~= nil
			then read(object, "TextTransparency")
			elseif image ~= nil then read(object, "ImageTransparency")
			else read(object, "BackgroundTransparency")
		if clear ~= nil and clear >= 0.99 then
			continue
		end
		local parts = { object.ClassName }
		for _, name in PROPERTIES do
			local value = read(object, name)
			if value ~= nil then
				table.insert(parts, `{name}={short(value)}`)
			end
		end
		table.insert(out, table.concat(parts, " "))
	end
	return out
end

-- Whether two lines say the same but for numbers that are close: a place by two pixels, a color by a sixteenth.
local function near(a: string, b: string): boolean
	if
		string.gsub(a, "%-?[%d%.]+", "#") ~= string.gsub(b, "%-?[%d%.]+", "#")
		or string.match(a, "Text=(.-) TextColor3") ~= string.match(b, "Text=(.-) TextColor3")
		or string.match(a, "Image=(%S*)") ~= string.match(b, "Image=(%S*)")
	then
		return false
	end
	local nextB = string.gmatch(b, "(%S+)=([^=]*)")
	for name, valueA in string.gmatch(a, "(%S+)=([^=]*)") do
		local _, valueB = nextB()
		local far = if string.find(name, "Color") then 16 elseif string.find(name, "Transparency") then 0.06 else 2
		local each = string.gmatch(valueB or "", "%-?[%d%.]+")
		for one in string.gmatch(valueA, "%-?[%d%.]+") do
			local other = tonumber(each() or "")
			local number = tonumber(one)
			if
				name ~= "Text"
				and name ~= "Image"
				and (number == nil or other == nil or math.abs(number - other) > far)
			then
				return false
			end
		end
	end
	return true
end

local function differs(kept: { string }, whole: { string }): { string }
	local counts: { [string]: number }, order = {}, {}
	for _, line in kept do
		if counts[line] == nil then
			table.insert(order, line)
		end
		counts[line] = (counts[line] or 0) + 1
	end
	for _, line in whole do
		if counts[line] == nil then
			table.insert(order, line)
		end
		counts[line] = (counts[line] or 0) - 1
	end
	local more, less = {}, {}
	for _, line in order do
		for _ = 1, math.abs(counts[line]) do
			table.insert(if counts[line] > 0 then more else less, line)
		end
	end
	-- One that is a pixel or two off, or a shade, is something that beats, as the ring around what is attacked on the small map does.
	local out = {}
	for _, line in more do
		local found: number? = nil
		for i, other in less do
			if near(line, other) then
				found = i
				break
			end
		end
		if found ~= nil then
			table.remove(less, found)
		else
			table.insert(out, `kept  {line}`)
		end
	end
	for _, line in less do
		table.insert(out, `whole {line}`)
	end
	return out
end

local which, size = process.args[1] or "game", process.args[2] or "window"
local part, of = string.match(process.env.PART or "1/1", "(%d+)/(%d+)")
local looks, faults = 0, 0

local function check(it: any, name: string)
	local shown = it.shown
	-- The world stands from here on, so that nothing in it is late by its own way.
	local logic = Vars.logic
	logic.update = function() end
	shown.frame(LATE)
	local kept = lines(shown)
	Panes.KEEPS = false
	-- The same instant: these take no time, so the interface has to be told that it is due (roblox/client/Screen). What is laid out anew has
	-- its place in the second.
	local moves, draw, drawn = Panes.moves, Panes.draw, 0
	Panes.moves = function()
		return true
	end
	Panes.draw = function(...: any)
		drawn += 1
		draw(...)
	end
	shown.frame(2, 0)
	Panes.moves, Panes.draw, Panes.KEEPS = moves, draw, true
	assert(drawn == 2, `drawn {drawn} times, not twice`)
	local off = differs(kept, lines(shown))
	logic.update = nil
	looks += 1
	if #off > 0 then
		faults += 1
		print(`{which} {size}, {name}: {#off} lines differ of {#kept}`)
		for i = 1, math.min(MOST, #off) do
			print(`  {string.sub(off[i], 1, 330)}`)
		end
	end
end

local clock = os.clock()
screens.playing(size, function(it)
	local list = behind.LISTS[which](it)
	if Vars.state:isGame() then
		-- What moves by itself is in another place in each frame.
		Vars.state.rules.waveTimer = false
	else
		Vars.ui.menufrag.renderer.flyers = 0
	end
	for i, screen in list do
		if i % tonumber(of) :: number ~= (tonumber(part) :: number) % tonumber(of) :: number then
			continue
		end
		local ok, thrown = xpcall(function()
			screen.open(it)
			it.settle()
			check(it, screen.name)
			for round = 1, 2 do
				behind.stir(i * 2 + round)
				check(it, `{screen.name}, changed {round}`)
			end
			-- The game counts the enemies itself again, which moves what is below their line, and not under a finger.
			it.settle()
			behind.leave(it, screen)
			check(it, `after {screen.name}`)
		end, debug.traceback)
		if not ok then
			print(`{which} {size}, {screen.name}: ERROR {string.sub(tostring(thrown), 1, 700)}`)
			pcall(behind.leave, it, screen)
		end
	end
end)()
print(`{which} {size}: {looks} looks, {faults} with something that differs, {math.round(os.clock() - clock)} s`)
