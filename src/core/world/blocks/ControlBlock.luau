--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/ControlBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- Any block that has a proxy unit that can be controlled by a player. The interface's
-- default methods: a building that implements ControlBlock copies the ones it doesn't
-- define (CLAUDE.md, rule 3). unit() has no default: the building defines it, and the
-- buildings come with the entities.
local ControlBlock = {}

export type ControlBlock = {
	unit: (self: any) -> any,
	isControlled: (self: any) -> boolean,
	canControl: (self: any) -> boolean,
	shouldAutoTarget: (self: any) -> boolean,
}

-- Whether this block is being controlled by a player.
function ControlBlock.isControlled(self: any): boolean
	return self:unit():isPlayer()
end

-- Whether this block can be controlled at all.
function ControlBlock.canControl(_self: any): boolean
	return true
end

-- Whether targets should automatically be selected (on mobile).
function ControlBlock.shouldAutoTarget(_self: any): boolean
	return true
end

return table.freeze(ControlBlock)
