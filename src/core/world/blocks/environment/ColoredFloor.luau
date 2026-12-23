--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/ColoredFloor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but the UI.

-- A floor whose color each tile holds (in its extra data), set in the editor.
--
-- The translation: a config that is an Integer in Java is a whole number here.
--
-- Partial (port/status.json): the editor's color picker (showColorEdit) errors "not yet ported (UI)".
local Color = require("../../../arc/graphics/Color")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Floor = require("./Floor")
local Geometry = require("../../../arc/math/geom/Geometry")
local Integer = require("../../../java/Integer")
local Num = require("../../../java/Num")
local TileBitmask = require("../TileBitmask")
local Tmp = require("../../../arc/util/Tmp")
local Vars: any = require("../../../Vars")

local f32 = Num.f32

local ColoredFloor = setmetatable({}, Floor)
ColoredFloor.__index = ColoredFloor

export type ColoredFloor = any

local function notPorted(what: string): never
	error(`ColoredFloor: not yet ported ({what})`, 3)
end

-- 4x (pos2 color uv2)
local verts = table.create(4 * 5, 0)

-- If the alpha value of the color is set to this value, different colors are ignored and no border is drawn.
ColoredFloor.flagIgnoreDifferentColor = 1
-- If the alpha value of the color is set to this value, colors are interpolated across corners. This is essentially
-- linear filtering for the whole "image".
ColoredFloor.flagSmoothBlend = 2

function ColoredFloor.construct(self: ColoredFloor, name: string)
	Floor.construct(self, name)
	self.defaultColor = Color.white
	self.defaultColorRgba = 0

	self.saveData = true
	self.editorConfigurable = true
	self.saveConfig = true
end

function ColoredFloor.new(name: string): ColoredFloor
	local self = setmetatable({}, ColoredFloor)
	ColoredFloor.construct(self, name)
	return self
end

function ColoredFloor.init(self: ColoredFloor)
	Floor.init(self)
	self.defaultColorRgba = self.defaultColor:rgba()
	self.lastConfig = self.defaultColorRgba
end

function ColoredFloor.buildEditorConfig(self: ColoredFloor, t: any)
	ColoredFloor.showColorEdit(t, self)
end

function ColoredFloor.showColorEdit(_t: any, _block: any)
	notPorted("UI")
end

function ColoredFloor.getConfig(_self: ColoredFloor, tile: any): any
	return tile.extraData
end

function ColoredFloor.drawBase(self: ColoredFloor, tile: any)
	-- make sure to mask out the alpha channel - it's generally undesirable, and leads to invisible blocks when the data is not initialized
	Draw.colorInt(Integer.bor(tile.extraData, 0xff))
	if (Integer.band(tile.extraData, 0xff)) == ColoredFloor.flagSmoothBlend and self.autotile then
		-- Only autotiling is supported right now for the sake of simplicity
		local bits = 0
		for i = 0, 7 do
			local other = tile:nearby(Geometry.d8Field[i + 1])
			-- force flagIgnoreDifferentColor by bypassing checkAutotileSame
			if other ~= nil and other:floor().blendGroup == self.blendGroup then
				bits = bit32.bor(bits, bit32.lshift(1, i))
			end
		end
		local region = self.autotileRegions[TileBitmask.values[bits + 1] + 1]
		local s = f32(Vars.tilesize / 2)
		local x = tile:worldx()
		local y = tile:worldy()
		verts[1] = f32(x - s)
		verts[2] = f32(y - s)
		verts[3] =
			ColoredFloor.sample(self, tile.x, tile.y, tile.x - 1, tile.y - 1, tile.x, tile.y - 1, tile.x - 1, tile.y)
		verts[4] = region.u
		verts[5] = region.v2
		verts[6] = f32(x + s)
		verts[7] = f32(y - s)
		verts[8] =
			ColoredFloor.sample(self, tile.x, tile.y, tile.x, tile.y - 1, tile.x + 1, tile.y - 1, tile.x + 1, tile.y)
		verts[9] = region.u2
		verts[10] = region.v2
		verts[11] = f32(x + s)
		verts[12] = f32(y + s)
		verts[13] =
			ColoredFloor.sample(self, tile.x, tile.y, tile.x + 1, tile.y + 1, tile.x, tile.y + 1, tile.x + 1, tile.y)
		verts[14] = region.u2
		verts[15] = region.v
		verts[16] = f32(x - s)
		verts[17] = f32(y + s)
		verts[18] =
			ColoredFloor.sample(self, tile.x, tile.y, tile.x - 1, tile.y + 1, tile.x, tile.y + 1, tile.x - 1, tile.y)
		verts[19] = region.u
		verts[20] = region.v
		Draw.vert(region.texture, verts, 0, #verts)
	else
		Floor.drawBase(self, tile)
	end
	Draw.color()
end

function ColoredFloor.sample(
	target: any,
	tx1: number,
	ty1: number,
	tx2: number,
	ty2: number,
	tx3: number,
	ty3: number,
	tx4: number,
	ty4: number
): number
	local total = 0
	local r, g, b = 0, 0, 0
	local t1 = Vars.world:tile(tx1, ty1)
	local t2 = Vars.world:tile(tx2, ty2)
	local t3 = Vars.world:tile(tx3, ty3)
	local t4 = Vars.world:tile(tx4, ty4)

	-- manually unrolled loops, hooray
	if t1 ~= nil and t1:floor() == target then
		total += 1
		r += Color.ri(t1.extraData)
		g += Color.gi(t1.extraData)
		b += Color.bi(t1.extraData)
	end

	if t2 ~= nil and t2:floor() == target then
		total += 1
		r += Color.ri(t2.extraData)
		g += Color.gi(t2.extraData)
		b += Color.bi(t2.extraData)
	end

	if t3 ~= nil and t3:floor() == target then
		total += 1
		r += Color.ri(t3.extraData)
		g += Color.gi(t3.extraData)
		b += Color.bi(t3.extraData)
	end

	if t4 ~= nil and t4:floor() == target then
		total += 1
		r += Color.ri(t4.extraData)
		g += Color.gi(t4.extraData)
		b += Color.bi(t4.extraData)
	end

	return Color.toFloatBitsInt(
		Num.toInt(Num.f32(r / total)),
		Num.toInt(Num.f32(g / total)),
		Num.toInt(Num.f32(b / total)),
		255
	)
end

function ColoredFloor.drawOverlay(self: ColoredFloor, tile: any)
	-- make sure color doesn't carry over
	Draw.color()
	Floor.drawOverlay(self, tile)
end

function ColoredFloor.floorChanged(self: ColoredFloor, tile: any)
	-- reset to white
	if tile.extraData == 0 then
		tile.extraData = self.defaultColorRgba
	end
end

function ColoredFloor.placeEnded(_self: ColoredFloor, tile: any, _builder: any, _rotation: number, config: any)
	-- config is assumed to be an integer RGBA color
	if type(config) == "number" and config % 1 == 0 then
		tile.extraData = config
	end
end

function ColoredFloor.editorPicked(self: ColoredFloor, tile: any)
	self.lastConfig = tile.extraData
end

function ColoredFloor.drawPlanRegion(self: ColoredFloor, plan: any, list: any)
	if type(plan.config) == "number" then
		local i = plan.config
		Draw.tint(Tmp.c1:setInt(Integer.bor(i, 0xff)))
	end
	self:drawDefaultPlanRegion(plan, list)
end

function ColoredFloor.checkAutotileSame(self: ColoredFloor, tile: any, other: any): boolean
	return other ~= nil
		and (if self == tile:floor() then other:floor() else other:overlay()).blendGroup == self.blendGroup
		and (
			Integer.band(tile.extraData, 0xff) == ColoredFloor.flagIgnoreDifferentColor
			or tile.extraData == other.extraData
		)
end

function ColoredFloor.minimapColor(_self: ColoredFloor, tile: any): number
	return Integer.bor(tile.extraData, 0xff)
end

return ColoredFloor
