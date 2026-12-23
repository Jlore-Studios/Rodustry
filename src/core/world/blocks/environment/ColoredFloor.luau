--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/ColoredFloor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: none.

-- A floor whose color each tile holds (in its extra data), set in the editor.
--
-- The translation: a config that is an Integer in Java is a whole number here.
--
-- drawBase's blended corners are the floor renderer's vertices, five numbers each with no mix color, so only its
-- batch can take them (Draw.vert), as upstream.
local Color = require("../../../arc/graphics/Color")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Floor = require("./Floor")
local Geometry = require("../../../arc/math/geom/Geometry")
local Integer = require("../../../java/Integer")
local Num = require("../../../java/Num")
local Styles = require("../../../ui/Styles")
local Tex = require("../../../gen/Tex")
local TileBitmask = require("../TileBitmask")
local Tmp = require("../../../arc/util/Tmp")
local Vars: any = require("../../../Vars")

-- 4x (pos2 color uv2)
local verts = table.create(4 * 5, 0)

local ColoredFloor = setmetatable({}, Floor)
ColoredFloor.__index = ColoredFloor

export type ColoredFloor = any

local function isInteger(config: any): boolean
	return type(config) == "number" and config % 1 == 0
end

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

function ColoredFloor.buildEditorConfig(self: ColoredFloor, table_: any)
	ColoredFloor.showColorEdit(table_, self)
end

function ColoredFloor.showColorEdit(t: any, block: any)
	t:buttonCons(
		function(b: any)
			b:margin(4)
			b:left()
			b:table(Tex.pane, function(inner: any)
				inner
					:image(Tex.whiteui)
					:update(function(i: any)
						local col = block.lastConfig
						if isInteger(col) then
							i.color:setInt(Integer.bor(col, 0xff))
						end
					end)
					:grow()
			end)
				:margin(4)
				:size(50)
				:padRight(10)
			b:add("@color")
		end,
		Styles.cleart,
		function()
			local config = block.lastConfig
			Vars.ui.picker:showColor(
				if isInteger(config) then Color.new():setInt(Integer.bor(config, 0xff)) else Color.new(Color.white),
				false,
				function(col: any)
					block.lastConfig = col:rgba8888()
				end
			)
		end
	)
		:left()
		:width(250)
		:pad(3)
		:row()
end

function ColoredFloor.getConfig(_self: ColoredFloor, tile: any): any
	return tile.extraData
end

function ColoredFloor.drawBase(self: ColoredFloor, tile: any)
	-- make sure to mask out the alpha channel - it's generally undesirable, and leads to invisible blocks when the data is
	-- not initialized
	Draw.colorInt(Integer.bor(tile.extraData, 0xff))

	if Integer.band(tile.extraData, 0xff) == ColoredFloor.flagSmoothBlend and self.autotile then
		-- Only autotiling is supported right now for the sake of simplicity
		local bits = 0

		for i = 0, 7 do
			local other = tile:nearby(Geometry.d8(i))
			-- force flagIgnoreDifferentColor by bypassing checkAutotileSame
			if other ~= nil and other:floor().blendGroup == self.blendGroup then
				bits = bit32.bor(bits, bit32.lshift(1, i))
			end
		end

		local region = self.autotileRegions[TileBitmask.values[bits + 1] + 1]

		local s = Vars.tilesize / 2
		local x, y = tile:worldx(), tile:worldy()
		local tx, ty = tile.x, tile.y
		local sample = ColoredFloor.sample

		verts[1] = x - s
		verts[2] = y - s
		verts[3] = sample(self, tx, ty, tx - 1, ty - 1, tx, ty - 1, tx - 1, ty)
		verts[4] = region.u
		verts[5] = region.v2

		verts[6] = x + s
		verts[7] = y - s
		verts[8] = sample(self, tx, ty, tx, ty - 1, tx + 1, ty - 1, tx + 1, ty)
		verts[9] = region.u2
		verts[10] = region.v2

		verts[11] = x + s
		verts[12] = y + s
		verts[13] = sample(self, tx, ty, tx + 1, ty + 1, tx, ty + 1, tx + 1, ty)
		verts[14] = region.u2
		verts[15] = region.v

		verts[16] = x - s
		verts[17] = y + s
		verts[18] = sample(self, tx, ty, tx - 1, ty + 1, tx, ty + 1, tx - 1, ty)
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
	if type(plan.config) == "number" and plan.config % 1 == 0 then
		Draw.tint(Tmp.c1:setInt(Integer.bor(plan.config, 0xff)))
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
