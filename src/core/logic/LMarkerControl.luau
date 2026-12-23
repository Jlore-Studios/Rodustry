--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LMarkerControl.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants.

-- What a setmarker instruction changes, each with the names of its parameters. all is upstream's array of them, by ordinal.
local JavaEnum = require("../java/JavaEnum")

export type LMarkerControl = JavaEnum.Value & { params: { string } }

local function control(name: string, ordinal: number, params: { string }): LMarkerControl
	return table.freeze({ name = name, ordinal = ordinal, params = table.freeze(params) })
end

local LMarkerControl: { [string]: any } = {
	remove = control("remove", 0, {}),
	world = control("world", 1, { "truefalse" }),
	minimap = control("minimap", 2, { "truefalse" }),
	light = control("light", 3, { "truefalse" }),
	autoscale = control("autoscale", 4, { "truefalse" }),
	pos = control("pos", 5, { "x", "y" }),
	endPos = control("endPos", 6, { "x", "y" }),
	drawLayer = control("drawLayer", 7, { "layer" }),
	color = control("color", 8, { "color" }),
	radius = control("radius", 9, { "radius" }),
	stroke = control("stroke", 10, { "stroke" }),
	outline = control("outline", 11, { "outline" }),
	rotation = control("rotation", 12, { "rotation" }),
	shape = control("shape", 13, { "sides", "fill", "outline" }),
	arc = control("arc", 14, { "start", "end" }),
	flushText = control("flushText", 15, { "fetch" }),
	fontSize = control("fontSize", 16, { "size" }),
	textHeight = control("textHeight", 17, { "height" }),
	textAlign = control("textAlign", 18, { "align" }),
	lineAlign = control("lineAlign", 19, { "align" }),
	labelFlags = control("labelFlags", 20, { "background", "outline" }),
	texture = control("texture", 21, { "printFlush", "name" }),
	textureSize = control("textureSize", 22, { "width", "height" }),
	posi = control("posi", 23, { "index", "x", "y" }),
	uvi = control("uvi", 24, { "index", "x", "y" }),
	colori = control("colori", 25, { "index", "color" }),
}

LMarkerControl.all = table.freeze(JavaEnum.values(LMarkerControl))

return table.freeze(LMarkerControl)
