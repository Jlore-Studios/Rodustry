--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LUnitControl.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants.

-- What a ucontrol instruction does, each with the names of its parameters. all is upstream's array of them, by ordinal.
local JavaEnum = require("../java/JavaEnum")

export type LUnitControl = JavaEnum.Value & { params: { string } }

local function control(name: string, ordinal: number, params: { string }): LUnitControl
	return table.freeze({ name = name, ordinal = ordinal, params = table.freeze(params) })
end

local LUnitControl: { [string]: any } = {
	idle = control("idle", 0, {}),
	stop = control("stop", 1, {}),
	move = control("move", 2, { "x", "y" }),
	approach = control("approach", 3, { "x", "y", "radius" }),
	pathfind = control("pathfind", 4, { "x", "y" }),
	autoPathfind = control("autoPathfind", 5, {}),
	boost = control("boost", 6, { "enable" }),
	target = control("target", 7, { "x", "y", "shoot" }),
	targetp = control("targetp", 8, { "unit", "shoot" }),
	itemDrop = control("itemDrop", 9, { "to", "amount" }),
	itemTake = control("itemTake", 10, { "from", "item", "amount" }),
	payDrop = control("payDrop", 11, {}),
	payTake = control("payTake", 12, { "takeUnits" }),
	payEnter = control("payEnter", 13, {}),
	mine = control("mine", 14, { "x", "y" }),
	flag = control("flag", 15, { "value" }),
	build = control("build", 16, { "x", "y", "block", "rotation", "config" }),
	deconstruct = control("deconstruct", 17, { "x", "y" }),
	getBlock = control("getBlock", 18, { "x", "y", "type", "building", "floor" }),
	within = control("within", 19, { "x", "y", "radius", "result" }),
	unbind = control("unbind", 20, {}),
}

LUnitControl.all = table.freeze(JavaEnum.values(LUnitControl))

return table.freeze(LUnitControl)
