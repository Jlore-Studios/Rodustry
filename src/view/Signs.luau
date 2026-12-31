--!strict
-- Rodustry: original file (GPL-3.0).
-- The texts of the objectives' markers, where they can be read. Upstream writes each on one line in the world, over what it
-- is about, and draws the interface over that: on a small window or a phone half of what Ground Zero says to do is under the
-- list of blocks. Here a text is broken into lines, and while its marker is on the screen it stays on what the interface
-- leaves free, as near to its place as there is room. Where none of these markers is on the screen, the nearest one's text stays on it:
-- Frozen Forest's all are 15 tiles beside the core and 12 below it, which a wide screen shows and a small window doesn't.
--
--   MapObjectives.drawText = Signs.draw
--
-- In upstream the dark of a sector without light lies over these texts too, and at a base's edge, where they often are here, nobody
-- could read them: they are drawn over it.
--
-- Only markers of objectives are moved. Those of a map's processors can be anything, a picture made of letters too.
local Align = require("../core/arc/util/Align")
local Button: any = require("../core/arc/scene/ui/Button")
local Core: any = require("../core/arc/Core")
local Fonts: any = require("../core/ui/Fonts")
local GlyphLayout: any = require("../core/arc/graphics/g2d/GlyphLayout")
local Layer = require("../core/graphics/Layer")
local Obj = require("../core/java/Obj")
local Scl = require("../core/arc/scene/ui/layout/Scl")
local Table: any = require("../core/arc/scene/ui/layout/Table")
local Time: any = require("../core/arc/util/Time")
local UI: any = require("../core/core/UI")
local Vars: any = require("../core/Vars")
local Vec2 = require("../core/arc/math/geom/Vec2")
local WorldLabelComp: any = require("../core/entities/comp/WorldLabelComp")

local Signs = {}

-- The longest line, as a part of the screen's width, and the most of the screen's height that a text in large letters has: it
-- gets smaller ones down to the usual size.
local WIDE, TALL = 0.45, 0.4
-- What else a text gets for which the interface leaves no room so: its longest line, and its size.
local OTHERS = { { 0.3, 1 }, { 0.65, 1 }, { 0.45, 0.8 }, { 0.65, 0.8 }, { 0.3, 0.8 }, { 0.9, 0.8 } }
-- A line is at least this many of the letters' heights long, on however small a screen.
local LEAST_LINE = 12
-- What stays free around a text, in pixels.
local GAP = 6
-- Once a marker is off the screen by this part of its width, its text is at its own place again, but for the one that stays (kept).
local AWAY = 0.15
-- After how many frames the interface's boxes are looked for again, and how much of its way a text goes in one tick.
local LOOK, GLIDE = 10, 0.15
-- What covers more of the screen than this is no box to go around.
local COVERS = 0.6

-- Right over the dark.
local LAYER = Layer.light + 1

type Box = { left: number, bottom: number, right: number, top: number }

--#region lines

-- A text's smallest parts: its letters, and what is written in brackets for a color, which no line may cut in two.
local function atoms(text: string): { { text: string, code: number } }
	local out = {}
	local i = 1
	while i <= #text do
		local stop: number?
		if string.sub(text, i, i + 1) == "[[" then
			stop = i + 1
		else
			stop = select(2, string.find(text, "^%[[%a%d#_]*%]", i))
		end
		if stop ~= nil then
			table.insert(out, { text = string.sub(text, i, stop), code = 0 })
			i = stop + 1
			continue
		end
		local after = utf8.offset(text, 2, i) or (#text + 1)
		table.insert(out, { text = string.sub(text, i, after - 1), code = utf8.codepoint(text, i) })
		i = after
	end
	return out
end

-- Whether a line may end after a letter that has no space behind it: Chinese and Japanese have none, and Thai neither.
local function whole(code: number): boolean
	return (code >= 0x2e80 and code < 0xa000) or (code >= 0xff00 and code < 0xfff0)
end

-- What no line begins with: the points and brackets that end something, and what is written over or under a letter.
local ENDS =
	"。、，．！？：；）］｝」』】〉》ー々っゃゅょッャュョァィゥェォぁぃぅぇぉ.,!?:;)"
local ending: { [number]: boolean } = {}
for _, code in utf8.codes(ENDS) do
	ending[code] = true
end
local function leads(code: number): boolean
	return not (
		ending[code]
		or code == 0x0e31
		or (code >= 0x0e33 and code <= 0x0e3a)
		or (code >= 0x0e47 and code <= 0x0e4e)
		or (code >= 0x0300 and code < 0x0370)
	)
end

-- Breaks a text into lines of `most` at most, by what `width` says of a piece. What it has of its own stays.
function Signs.wrap(text: string, most: number, width: (piece: string) -> number): string
	local lines = {}
	for _, line in string.split(text, "\n") do
		if width(line) <= most then
			table.insert(lines, line)
			continue
		end
		-- The words, each with the spaces before it.
		local words: { string }, word: string = {}, ""
		local last = 0
		for _, atom in atoms(line) do
			local space = atom.code == 32
			if word ~= "" and ((space and last ~= 32) or (whole(last) and leads(atom.code) and atom.code ~= 0)) then
				table.insert(words, word)
				word = ""
			end
			word ..= atom.text
			last = if atom.code == 0 then last else atom.code
		end
		table.insert(words, word)

		local now: string = ""
		for _, one in words do
			if now ~= "" and width(now .. one) > most then
				table.insert(lines, now)
				now, one = "", (string.gsub(one, "^ +", ""))
			end
			-- One word that is longer than a line.
			local long = #now == 0 and width(one) > most
			if long then
				for _, atom in atoms(one) do
					if now ~= "" and leads(atom.code) and atom.code ~= 0 and width(now .. atom.text) > most then
						table.insert(lines, now)
						now = ""
					end
					now ..= atom.text
				end
			else
				now ..= one
			end
		end
		table.insert(lines, now)
	end
	return table.concat(lines, "\n")
end

--#endregion
--#region places

local function apart(left: number, bottom: number, width: number, height: number, box: Box): boolean
	return left + width <= box.left or left >= box.right or bottom + height <= box.bottom or bottom >= box.top
end

-- Where a text goes whose own place is there: the nearest that is on the screen and beside all boxes, or nil if there is none.
function Signs.place(
	left: number,
	bottom: number,
	width: number,
	height: number,
	screen: Box,
	boxes: { Box }
): (number?, number?)
	local mostLeft, mostBottom = screen.right - width, screen.top - height
	if mostLeft < screen.left or mostBottom < screen.bottom then
		return nil, nil
	end
	local xs = { math.clamp(left, screen.left, mostLeft), screen.left, mostLeft }
	local ys = { math.clamp(bottom, screen.bottom, mostBottom), screen.bottom, mostBottom }
	for _, box in boxes do
		table.insert(xs, box.right)
		table.insert(xs, box.left - width)
		table.insert(ys, box.top)
		table.insert(ys, box.bottom - height)
	end
	local bestX: number?, bestY: number?, best = nil, nil, math.huge
	for _, x in xs do
		if x < screen.left or x > mostLeft or math.abs(x - left) >= best then
			continue
		end
		for _, y in ys do
			local far = math.sqrt((x - left) ^ 2 + (y - bottom) ^ 2)
			if y < screen.bottom or y > mostBottom or far >= best then
				continue
			end
			local free = true
			for _, box in boxes do
				if not apart(x, y, width, height, box) then
					free = false
					break
				end
			end
			if free then
				bestX, bestY, best = x, y, far
			end
		end
	end
	return bestX, bestY
end

--#endregion
--#region the interface

local boxes: { Box } = {}
-- The markers of the objectives that run.
local ours: { [any]: boolean } = {}
-- The one whose text stays on the screen though it isn't there itself: none while another is.
local kept: any = nil
local looked = -math.huge
-- Where the boxes are, which changes little by little as something of them moves.
local layoutKey = ""
local corner = Vec2.new()

-- The boxes of what is seen: a table with a background, or a button, and all that is in it.
local function gather(group: any, screen: Box)
	for _, child: any in group:getChildren() do
		if not child.visibleField then
			continue
		end
		if (Obj.instanceOf(child, Table) and child.backgroundField ~= nil) or Obj.instanceOf(child, Button) then
			corner:set(0, 0)
			child:localToStageCoordinates(corner)
			local left, bottom = math.max(corner.x, screen.left), math.max(corner.y, screen.bottom)
			local right = math.min(corner.x + child:getWidth(), screen.right)
			local top = math.min(corner.y + child:getHeight(), screen.top)
			local wide, tall = right - left, top - bottom
			local covers = wide * tall / ((screen.right - screen.left) * (screen.top - screen.bottom))
			if wide > 0 and tall > 0 and covers <= COVERS then
				table.insert(boxes, { left = left - GAP, bottom = bottom - GAP, right = right + GAP, top = top + GAP })
			end
		elseif child.getChildren ~= nil then
			gather(child, screen)
		end
	end
end

local function look(screen: Box)
	table.clear(boxes)
	table.clear(ours)
	kept = nil
	gather(Vars.ui.hudGroup, screen)
	local camera = Core.camera
	local least, shown = math.huge, false
	Vars.state.rules.objectives:eachRunning(function(objective: any)
		for _, marker in objective.markers do
			ours[marker] = true
			if marker.text ~= nil and marker.pos ~= nil and marker.world >= 0 then
				local x, y = math.abs(marker.pos.x - camera.position.x), math.abs(marker.pos.y - camera.position.y)
				shown = shown or (x <= camera.width / 2 and y <= camera.height / 2)
				local far = math.sqrt(x * x + y * y)
				if far < least then
					kept, least = marker, far
				end
			end
		end
	end)
	if shown then
		kept = nil
	end
	local out = {}
	for _, box in boxes do
		for _, side in { box.left, box.bottom, box.right, box.top } do
			table.insert(out, math.round(side / 8))
		end
	end
	layoutKey = table.concat(out, " ")
end

--#endregion
--#region texts

-- A text broken into lines of one length and size.
type Broken = { text: string, width: number, height: number }
-- How a marker's text is shown: what of it was asked for, between which boxes, its lines, its size in the font's own, and how far it is from its place.
-- broken: what was tried for it, by the line and the size. The boxes only say which of those it is, so nothing is broken anew for a box that comes or
-- goes, as what the pointer is over has one for a few frames.
type Sign = {
	key: string,
	layout: string,
	broken: { [string]: Broken },
	text: string,
	size: number,
	width: number,
	height: number,
	x: number,
	y: number,
	at: number,
}
local signs: { [any]: Sign } = setmetatable({} :: any, { __mode = "k" })

-- The tech tree has a button of its own at a computer. On a phone it is in the menu, which upstream's texts don't say, but a
-- hint of upstream's that no game shows does, in every language.
local TREE = { ["@gz.research"] = true, ["@onset.research"] = true }

local function said(marker: any, text: string): string
	if not Vars.mobile or not TREE[marker.text] or not Core.bundle:has("hint.research.mobile") then
		return text
	end
	local hint = UI.formatIcons(Core.bundle:get("hint.research.mobile"))
	local first, rest = string.match(text, "^([^\n]*)\n(.*)$")
	-- "Open the tech tree." is a line of its own. Where it isn't, all of the text stays.
	if first == nil or #first > #hint then
		return `{hint}\n{text}`
	end
	return `{hint}\n{rest}`
end

-- Where this frame's texts are, and which frame that is.
local others: { Box } = {}
local shownAt = -1

local layout: any = nil

-- A piece's width in the font's own size, and the height of all of it.
local function measure(font: any, piece: string): (number, number)
	layout = layout or GlyphLayout.new()
	layout:setText(font, piece)
	return layout.width, layout.height
end

-- In the way of WorldLabelComp.drawAt, for a marker's text.
function Signs.draw(
	marker: any,
	text: string,
	x: number,
	y: number,
	layer: number,
	flags: number,
	fontSize: number,
	align: number,
	lineAlign: number
)
	local ui, scene = Vars.ui, Core.scene
	if
		ui == nil
		or ui.hudGroup == nil
		or scene == nil
		or text == ""
		or bit32.btest(flags, WorldLabelComp.flagAutoscale)
	then
		WorldLabelComp.drawAt(text, x, y, layer, flags, fontSize, align, lineAlign)
		return
	end
	local screen: Box = {
		left = scene.marginLeft + GAP,
		bottom = scene.marginBottom + GAP,
		right = scene:getWidth() - scene.marginRight - GAP,
		top = scene:getHeight() - scene.marginTop - GAP,
	}
	local now = Core.graphics:getFrameId()
	if now - looked >= LOOK or now < looked then
		looked = now
		look(screen)
	end
	if not ours[marker] then
		WorldLabelComp.drawAt(text, x, y, layer, flags, fontSize, align, lineAlign)
		return
	end

	layer = math.max(layer, LAYER)

	local stays = kept == marker
	if stays then
		-- Large letters are for who looks at the place.
		fontSize = math.min(fontSize, 1)
	end

	-- Pixels to a unit of the world, and of those to one of the font's.
	local camera = Core.camera
	local pixels = scene:getWidth() / camera.width
	local unit = 0.25 / Scl.scl(1) * pixels
	local font = if bit32.btest(flags, WorldLabelComp.flagOutline) then Fonts.outline else Fonts.def
	local wide, tall = screen.right - screen.left, screen.top - screen.bottom

	local sign = signs[marker]
	-- In steps, so that a zoom doesn't break the lines anew in each of its frames.
	local key = `{math.floor(math.log(unit * fontSize) * 12)} {math.floor(wide)} {math.floor(tall)} {text}`
	if sign == nil or sign.key ~= key or sign.layout ~= layoutKey then
		local all = said(marker, text)
		local data = font:getData()
		local before = data.scaleX
		local ints = font:usesIntegerPositions()
		font:setUseIntegerPositions(false)
		data:setScale(1)
		local new: Sign = {
			key = key,
			layout = layoutKey,
			broken = if sign ~= nil and sign.key == key then sign.broken else {},
			text = all,
			size = fontSize,
			width = 0,
			height = 0,
			x = if sign ~= nil then sign.x else 0,
			y = if sign ~= nil then sign.y else 0,
			at = if sign ~= nil then sign.at else -math.huge,
		}
		-- Breaks it, and says whether there is room for it anywhere.
		local function try(part: number, size: number): boolean
			local each = unit * size
			local tried = `{part} {size}`
			local broken = new.broken[tried]
			if broken == nil then
				local most = math.min(wide, math.max(wide * part, data.lineHeight * LEAST_LINE * each)) / each
				local lines = Signs.wrap(all, most, function(piece: string): number
					return (measure(font, piece))
				end)
				local wideAs, highAs = measure(font, lines)
				broken = { text = lines, width = wideAs, height = highAs }
				new.broken[tried] = broken
			end
			new.size, new.text, new.width, new.height = size, broken.text, broken.width, broken.height
			local width, height = new.width * each + 2 * pixels, new.height * each + 3 * pixels
			return (size <= 1 or height <= tall * TALL)
				and Signs.place(screen.left, screen.bottom, width, height, screen, boxes) ~= nil
		end
		local size = fontSize
		local fits = try(WIDE, size)
		while not fits and size > 1 do
			size = math.max(1, size * 0.8)
			fits = try(WIDE, size)
		end
		for _, other in OTHERS do
			if fits then
				break
			end
			fits = try(other[1], size * other[2])
		end
		if not fits then
			try(WIDE, size)
		end
		data:setScale(before)
		font:setUseIntegerPositions(ints)
		sign = new
		signs[marker] = sign
	end

	-- Its middle and its size on the screen, as drawAt has them with a background.
	local each = unit * sign.size
	local width, height = sign.width * each + 2 * pixels, sign.height * each + 3 * pixels
	local middleX, middleY = x, y
	if Align.isLeft(align) then
		middleX += width / 2 / pixels
	elseif Align.isRight(align) then
		middleX -= width / 2 / pixels
	end
	if Align.isBottom(align) then
		middleY += height / 2 / pixels
	elseif Align.isTop(align) then
		middleY -= height / 2 / pixels
	elseif sign.text ~= text and marker.radius ~= nil then
		-- More lines go up from where the one was, and not down over the shape.
		middleY += math.max(0, sign.height * each / 2 / pixels - marker.textHeight + 1)
	end
	local function onScreen(worldX: number, worldY: number): (number, number)
		return (worldX - camera.position.x) * pixels + scene:getWidth() / 2,
			(worldY - camera.position.y) * pixels + scene:getHeight() / 2
	end
	local markX, markY = onScreen(marker.pos.x, marker.pos.y)
	local off = math.max(-markX, markX - scene:getWidth(), -markY, markY - scene:getHeight(), 0)
	local near = if stays then 1 else 1 - off / (wide * AWAY)
	if now ~= shownAt then
		table.clear(others)
		shownAt = now
	end
	local toX, toY = 0, 0
	if near > 0 then
		local textX, textY = onScreen(middleX, middleY)
		local left, bottom = textX - width / 2, textY - height / 2
		-- Beside the marker's shape and the texts that this frame has already, if there is room for that too.
		local most = #boxes
		if marker.radius ~= nil then
			local radius = (marker.radius + 2) * pixels
			table.insert(
				boxes,
				{ left = markX - radius, bottom = markY - radius, right = markX + radius, top = markY + radius }
			)
		end
		local shaped = #boxes
		for _, other in others do
			table.insert(boxes, other)
		end
		local atX, atY = Signs.place(left, bottom, width, height, screen, boxes)
		for _, count in { shaped, most } do
			local fewer = #boxes > count
			for i = #boxes, count + 1, -1 do
				boxes[i] = nil
			end
			if atX == nil and fewer then
				atX, atY = Signs.place(left, bottom, width, height, screen, boxes)
			end
		end
		if atX == nil or atY == nil then
			-- No room that is free: at least all of it is on the screen.
			atX = math.max(screen.left, math.min(left, screen.right - width))
			atY = math.max(screen.bottom, math.min(bottom, screen.top - height))
		end
		toX, toY = (atX - left) / pixels * near, (atY - bottom) / pixels * near
	end
	if now - sign.at > 1 then
		sign.x, sign.y = toX, toY
	else
		local part = 1 - (1 - GLIDE) ^ Time.delta
		sign.x += (toX - sign.x) * part
		sign.y += (toY - sign.y) * part
	end
	sign.at = now
	if near > 0 then
		local textX, textY = onScreen(middleX + sign.x, middleY + sign.y)
		table.insert(others, {
			left = textX - width / 2,
			bottom = textY - height / 2,
			right = textX + width / 2,
			top = textY + height / 2,
		})
	end

	WorldLabelComp.drawAt(
		sign.text,
		middleX + sign.x,
		middleY + sign.y,
		layer,
		flags,
		sign.size,
		Align.center,
		lineAlign
	)
end

--#endregion

return Signs
