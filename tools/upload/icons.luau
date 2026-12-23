--!strict
-- Rodustry: original file (GPL-3.0).
-- The images of the icon font's characters. Upstream's font has glyphs of other icon sets, each with a license of its own
-- (LICENSES.md), so none of the font is used. A character shows upstream's own icon of its name in core/assets-raw/icons
-- (GPL-3.0), or the one ALIKE names, or one drawn here. The marks of other companies are a plain icon.
local Iconc = require("../../src/core/gen/Iconc")
local Pixmap = require("../../src/core/arc/graphics/Pixmap")
local PixmapIO = require("../../src/core/arc/graphics/PixmapIO")

local icons = {}

icons.FOLDER = "upstream/mindustry/core/assets-raw/icons"

-- How many times larger they are uploaded: a small image that Roblox stretches is a blur.
icons.SCALE = 4

-- Upstream's icon, or one of DRAWN, by the character it stands for.
local ALIKE: { [string]: string } = {
	android = "link",
	["battery-0"] = "power",
	["battery-1"] = "power",
	["battery-2"] = "power",
	["battery-3"] = "power",
	["battery-4"] = "power",
	["book-open"] = "book",
	["chart-alt"] = "chart-bar",
	["cloud-flash"] = "cloud",
	["cloud-sun"] = "cloud",
	["cloud-wind"] = "cloud",
	discord = "chat",
	["download-cloud"] = "download",
	drizzle = "rain",
	edit = "pencil",
	["file-archive"] = "file",
	["file-audio"] = "file",
	["file-text-fill"] = "file-text",
	["file-video"] = "file",
	filters = "filter",
	["flip-x"] = "flip",
	["flip-y"] = "elevation",
	["folder-empty"] = "folder",
	["folder-open"] = "folder",
	["folder-open-empty"] = "folder",
	github = "link",
	["github-square"] = "link",
	googleplay = "link",
	image = "file-image",
	inbox = "download",
	["info-circle"] = "info",
	layers = "copy",
	list = "changelog",
	move = "cursor",
	ok = "check",
	["plane-outline"] = "units",
	["power-old"] = "power",
	["reddit-alien"] = "link",
	["refresh-1"] = "refresh",
	sitemap = "tree",
	["spray-1"] = "spray",
	steam = "link",
	tags = "tag",
	trello = "link",
	["upload-cloud"] = "upload",
	["volume-down"] = "volume-up",
	["volume-off"] = "volume-up",
	wrench = "tools",
	zoom = "search",
}

-- One of DRAWN, a number of quarter turns clockwise.
local TURNED: { [string]: { any } } = {
	down = { "left", 3 },
	["down-open"] = { "left-open", 3 },
	right = { "left", 2 },
	["right-open"] = { "left-open", 2 },
	["right-open-out"] = { "left-open", 2 },
	up = { "left", 1 },
	["up-open"] = { "left-open", 1 },
}

-- 14 by 14 pixels.
local DRAWN: { [string]: string } = {
	left = [[
..............
.....##.......
....###.......
...###........
..###.........
.############.
#############.
#############.
.############.
..###.........
...###........
....###.......
.....##.......
..............]],
	["left-open"] = [[
..............
........##....
.......###....
......###.....
.....###......
....###.......
...###........
...###........
....###.......
.....###......
......###.....
.......###....
........##....
..............]],
	star = [[
......##......
......##......
.....####.....
.....####.....
##############
.############.
..##########..
...########...
...########...
..##########..
..####..####..
.###......###.
.#..........#.
..............]],
	["chart-bar"] = [[
..............
..........###.
..........###.
......###.###.
......###.###.
......###.###.
..###.###.###.
..###.###.###.
..###.###.###.
..###.###.###.
..###.###.###.
..............
.#############
.#############]],
	filter = [[
..............
.############.
.############.
..##########..
...########...
....######....
.....####.....
.....####.....
.....####.....
.....####.....
.....####.....
.....###......
.....##.......
..............]],
	terminal = [[
..............
##############
#............#
#.##.........#
#..##........#
#...##.......#
#....##......#
#...##.......#
#..##........#
#.##..#####..#
#............#
##############
..............
..............]],
	waves = [[
..............
..##.....##...
.####...####..
##..##.##..##.
.....###....##
..............
..##.....##...
.####...####..
##..##.##..##.
.....###....##
..............
..............
..............
..............]],
	["file-code"] = [[
..########....
..#......##...
..#......###..
..#......####.
..#.........#.
..#..#...#..#.
..#.#.....#.#.
..##.......##.
..#.#.....#.#.
..#..#...#..#.
..#.........#.
..#.........#.
..###########.
..............]],
	logic = [[
...#..#..#....
...#..#..#....
.##########...
.#........#...
##..####..###.
.#..#..#..#...
.#..#..#..#...
##..#..#..###.
.#..####..#...
.#........#...
.##########...
...#..#..#....
...#..#..#....
..............]],
	warning = [[
......##......
.....####.....
.....####.....
....##..##....
....##..##....
...###..###...
...###..###...
..####..####..
..####..####..
.############.
.#####..#####.
######..######
##############
..............]],
	cloud = [[
..............
..............
.....####.....
....######....
...########...
..##########..
.############.
##############
##############
.############.
..............
..............
..............
..............]],
	rain = [[
.....####.....
....######....
..##########..
.############.
##############
.############.
..............
..#...#...#...
..#...#...#...
.#...#...#....
..............
....#...#...#.
....#...#...#.
...#...#...#..]],
	box = [[
..............
.############.
.#....##....#.
.#....##....#.
.#....##....#.
.#..........#.
.#..........#.
.#..........#.
.#..........#.
.#..........#.
.#..........#.
.############.
..............
..............]],
	music = [[
....#########.
....#########.
....##.....##.
....##.....##.
....##.....##.
....##.....##.
....##.....##.
....##.....##.
..####...####.
.#####..#####.
.#####..#####.
..###....###..
..............
..............]],
	["volume-up"] = [[
......#.......
.....##....#..
....###.....#.
...####..#..#.
#######...#..#
#######...#..#
#######...#..#
#######...#..#
#######...#..#
...####..#..#.
....###.....#.
.....##....#..
......#.......
..............]],
	tag = [[
#######.......
########......
##..#####.....
##..######....
###########...
############..
#############.
.############.
..##########..
...########...
....######....
.....####.....
......##......
..............]],
}

local SIZE = 14

-- A drawn icon.
local function draw(name: string, turns: number): Pixmap.Pixmap
	local art = string.gsub(DRAWN[name], "\n", "")
	if #art ~= SIZE * SIZE then
		error(`icons: {name} isn't {SIZE} by {SIZE}`)
	end
	local pixels = buffer.create(SIZE * SIZE * 4)
	for y = 0, SIZE - 1 do
		for x = 0, SIZE - 1 do
			local fromX, fromY = x, y
			for _ = 1, turns do
				fromX, fromY = fromY, SIZE - 1 - fromX
			end
			if string.byte(art, fromY * SIZE + fromX + 1) == 35 then
				buffer.writeu32(pixels, (y * SIZE + x) * 4, 0xFFFFFFFF)
			end
		end
	end
	return Pixmap.newByteBuffer(pixels, SIZE, SIZE)
end

-- What a character shows, by the name its icon's file has.
local function find(name: string, read: (path: string) -> string?): Pixmap.Pixmap
	for _, one in { name, ALIKE[name] } do
		if DRAWN[one] ~= nil then
			return draw(one, 0)
		end
		local png = read(`{icons.FOLDER}/{one}.png`)
		if png ~= nil then
			return PixmapIO.readPNG(buffer.fromstring(png))
		end
	end
	local turned = TURNED[name]
	if turned ~= nil then
		return draw(turned[1], turned[2])
	end
	return error(`icons: nothing for {name}`)
end

local function enlarge(image: Pixmap.Pixmap): Pixmap.Pixmap
	local width, height = image.width * icons.SCALE, image.height * icons.SCALE
	local pixels = buffer.create(width * height * 4)
	for y = 0, height - 1 do
		for x = 0, width - 1 do
			local from = y // icons.SCALE * image.width + x // icons.SCALE
			buffer.writeu32(pixels, (y * width + x) * 4, buffer.readu32(image.pixels, from * 4))
		end
	end
	return Pixmap.newByteBuffer(pixels, width, height)
end

-- Every character's image, by the names Iconc has for them. read gives nil for a file that isn't there.
function icons.all(read: (path: string) -> string?): { { name: string, image: Pixmap.Pixmap } }
	local out = {}
	for name in Iconc.codes :: { [string]: number } do
		local file = string.gsub(
			string.gsub(name, "%u", function(letter: string): string
				return `-{string.lower(letter)}`
			end),
			"(%l)(%d)$",
			"%1-%2"
		)
		table.insert(out, { name = name, image = enlarge(find(file, read)) })
	end
	table.sort(out, function(a, b)
		return a.name < b.name
	end)
	return out
end

return icons
