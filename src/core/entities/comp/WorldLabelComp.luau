--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/WorldLabelComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the comp as a mixin; all but drawing its text.

-- Component/entity for labels in world space. Useful for servers. Does not save in files - create only on world load.
--
-- hide() and hide(player) are one method, told apart by the player. drawAt is static, as it is on the class
-- (WorldLabel.drawAt). `expired` is a function.
--
-- Partial (port/status.json), erroring "not yet ported": the text (Fonts, GlyphLayout).
local Align = require("../../arc/util/Align")
local Call = require("../../gen/Call")
local DrawComp = require("./DrawComp")
local JavaString = require("../../java/JavaString")
local Layer = require("../../graphics/Layer")
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local SyncComp = require("./SyncComp")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local function notPorted(what: string): never
	error(`WorldLabelComp: not yet ported ({what})`, 3)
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
	_x: number,
	_y: number,
	_layer: number,
	_flags: number,
	_fontSize: number,
	_align: number,
	_lineAlign: number
)
	if text == nil then
		return
	end
	notPorted("Fonts")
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
