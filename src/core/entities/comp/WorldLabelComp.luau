--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/WorldLabelComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- Component/entity for labels in world space. Useful for servers. Does not save in files - create only on world load.
--
-- hide() and hide(player) are one method, told apart by the player. drawAt is static, as it is on the class
-- (WorldLabel.drawAt). `expired` is a function.
local Align = require("../../arc/util/Align")
local Call: any = require("../../gen/Call")
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawComp = require("./DrawComp")
local Drawf = require("../../graphics/Drawf")
local Fill = require("../../arc/graphics/g2d/Fill")
local Fonts = require("../../ui/Fonts")
local GlyphLayout = require("../../arc/graphics/g2d/GlyphLayout")
local JavaString = require("../../java/JavaString")
local Layer = require("../../graphics/Layer")
local Num = require("../../java/Num")
local Pools = require("../../arc/util/pooling/Pools")
local PosComp = require("./PosComp")
local Scl = require("../../arc/scene/ui/layout/Scl")
local SyncComp = require("./SyncComp")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

-- Vars is required on first use (CLAUDE.md, rule 3).
local function renderer(): any
	return (require :: any)("../../Vars").renderer
end

local WorldLabelComp = {}

WorldLabelComp.flagBackground = 1
WorldLabelComp.flagOutline = 2
WorldLabelComp.flagAlignLeft = 4
WorldLabelComp.flagAlignRight = 8
WorldLabelComp.flagAutoscale = 16

export type Fields = {
	text: string,
	fontSize: number,
	z: number,
	flags: number,
	duration: number,
}

WorldLabelComp.fields = {
	text = "sample text",
	fontSize = 1,
	z = Layer.playerName + 1,
	-- Flags are packed into a byte for sync efficiency; see the flag static values.
	flags = bit32.bor(WorldLabelComp.flagBackground, WorldLabelComp.flagOutline),
	-- Duration in seconds. Ignored if negative
	duration = -1,
} :: Fields

WorldLabelComp.component = {
	name = "WorldLabelComp",
	depends = { PosComp, DrawComp, SyncComp } :: { any },
	base = true,
	-- parent: if not null, this label gets set to the parent position with x, y used as offsets.
	nulls = { "parent", "expired" },
	replace = { clipSize = true },
}

-- Float.MAX_VALUE
local FLOAT_MAX = 3.4028234663852886e38

function WorldLabelComp.clipSize(entity: any): number
	if entity.parent ~= nil then
		return FLOAT_MAX
	end
	return if entity.text == nil then 0 else f32(f32(JavaString.length(entity.text) * 10) * entity.fontSize)
end

function WorldLabelComp.update(entity: any)
	if entity.duration >= 0 then
		entity.duration = f32(entity.duration - f32(Time.delta / 60))
		if entity.duration <= 0 then
			entity:hide()
			if entity.expired ~= nil then
				entity.expired()
			end
		end
	end
end

function WorldLabelComp.draw(entity: any)
	local x, y = entity.x, entity.y
	local parent = entity.parent
	if parent ~= nil then
		x = f32(x + parent.x)
		y = f32(y + parent.y)
	end
	local flags = entity.flags
	WorldLabelComp.drawAt(
		entity.text,
		x,
		y,
		entity.z,
		flags,
		entity.fontSize,
		Align.center,
		if bit32.btest(flags, WorldLabelComp.flagAlignLeft)
			then Align.left
			elseif bit32.btest(flags, WorldLabelComp.flagAlignRight) then Align.right
			else Align.center
	)
end

function WorldLabelComp.drawAt(
	text: string?,
	x: number,
	y: number,
	layer: number,
	flags: number,
	fontSize: number,
	align: number,
	lineAlign: number
)
	if text == nil then
		return
	end
	Draw.z(layer)
	local z = Drawf.text()

	local font = if bit32.btest(flags, WorldLabelComp.flagOutline) then Fonts.outline else Fonts.def
	local layout = Pools.obtain(GlyphLayout, GlyphLayout.new :: any)

	local ints = font:usesIntegerPositions()
	font:setUseIntegerPositions(false)
	-- Numbers below are obtained by the method of guessing and comparing results to regular labels.
	font:getData():setScale(
		f32(
			f32(f32(0.25 * fontSize) / Scl.scl(1))
				/ (
					if bit32.btest(flags, WorldLabelComp.flagAutoscale)
						then f32(f32(f32(0.2) * renderer().camerascale) + f32(0.05))
						else 1
				)
		)
	)
	layout:setText(font, text)

	local border = if bit32.btest(flags, WorldLabelComp.flagBackground) then 1 else 0

	if Align.isBottom(align) then
		y = f32(y + f32(layout.height + border * 1.5))
	elseif Align.isTop(align) then
		y = f32(y - border * 1.5)
	else
		y = f32(y + f32(layout.height / 2))
	end

	if Align.isLeft(align) then
		x = f32(x + f32(f32(layout.width / 2) + border))
	elseif Align.isRight(align) then
		x = f32(x - f32(f32(layout.width / 2) + border))
	end

	if bit32.btest(flags, WorldLabelComp.flagBackground) then
		Draw.color(0, 0, 0, f32(0.3))
		Fill.rect(x, f32(y - f32(layout.height / 2)), f32(layout.width + 2), f32(layout.height + 3))
		Draw.color()
	end

	local tx = if Align.isLeft(lineAlign)
		then f32(-layout.width * 0.5)
		elseif Align.isRight(lineAlign) then f32(layout.width * 0.5)
		else 0

	font:setColor(Color.white)
	font:draw(text, f32(x + tx), y, 0, lineAlign, false)

	Draw.reset()
	Pools.free(layout)
	font:getData():setScale(1)
	font:setColor(Color.white)
	font:setUseIntegerPositions(ints)

	Draw.z(z)
end

-- Makes this label visible only to the specific player. This must be called instead of add().
function WorldLabelComp.show(entity: any, player: any)
	if entity.added or player.con == nil then
		return
	end
	player.con.localEntities:add(entity)
	entity.added = true
end

-- hide(player) hides this player-specific label. If you used show(player) previously, you must call it instead of
-- hide(). hide() MUST be called instead of remove()!
function WorldLabelComp.hide(entity: any, player: any?)
	if player ~= nil then
		if not entity.added or player.con == nil then
			return
		end
		player.con.localEntities:remove(entity)
		Call.removeWorldLabel(player.con, entity.id)
		entity.added = false
		return
	end
	entity:remove()
	Call.removeWorldLabel(entity.id)
end

return WorldLabelComp
