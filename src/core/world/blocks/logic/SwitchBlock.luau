--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/SwitchBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, the boolean config, accessible and canBreak; no building or drawing.

-- A switch logic can read and a player can flip: its building's enabled
-- state is the switch, its config sets that state, and tapping it flips
-- it with a click. A privileged switch (a world switch) can only be
-- edited where the rules allow world processors.
--
-- The translation: Boolean.class, the config key, is Block.BOOLEAN
-- (Block's header), and the handler is upstream's assignment to the
-- building's enabled, live on anything holding that field, as Door's is.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: SwitchBuild, upstream's inner class, comes with the
--     buildings, and with it the tap handling and its saved boolean.
--   - The click sound is nil, as every block's sounds are, and the on
--     region stays nil.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local Vars = require("../../../Vars")

local SwitchBlock = setmetatable({}, Block)
SwitchBlock.__index = SwitchBlock

export type SwitchBlock = any

function SwitchBlock.construct(self: SwitchBlock, name: string)
	Block.construct(self, name)
	self.clickSound = nil -- Sounds.click (sounds aren't ported)

	self.onRegion = nil

	self.configurable = true
	self.update = true
	self.drawDisabled = false
	self.autoResetEnabled = false
	self.configureSound = nil -- Sounds.none (sounds aren't ported)
	self.group = BlockGroup.logic
	self.envEnabled = Env.any

	self:config(Block.BOOLEAN, function(entity: any, b: boolean)
		entity.enabled = b
	end)
end

function SwitchBlock.new(name: string): SwitchBlock
	local self = setmetatable({}, SwitchBlock)
	SwitchBlock.construct(self, name)
	return self
end

function SwitchBlock.accessible(self: SwitchBlock): boolean
	return not self.privileged or Vars.state.rules.editor or Vars.state.rules.allowEditWorldProcessors
end

function SwitchBlock.canBreak(self: SwitchBlock, _tile: any): boolean
	return self:accessible()
end

-- Whether x is a SwitchBlock: its class, or a superclass of its class, is SwitchBlock.
function SwitchBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == SwitchBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return SwitchBlock
