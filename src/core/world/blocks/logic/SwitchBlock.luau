--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/logic/SwitchBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, the boolean config, accessible, canBreak and SwitchBuild; no drawing or click sound.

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
--   - SwitchBuild's draw. The click sound is nil, as every block's sounds
--     are, so a tap makes none, and the on region stays nil.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Env = require("../../meta/Env")
local Sounds = require("../../../gen/Sounds")
local Vars = require("../../../Vars")

local SwitchBlock = setmetatable({}, Block)
SwitchBlock.__index = SwitchBlock

export type SwitchBlock = any

function SwitchBlock.construct(self: SwitchBlock, name: string)
	Block.construct(self, name)
	self.clickSound = Sounds.click

	self.onRegion = nil

	self.configurable = true
	self.update = true
	self.drawDisabled = false
	self.autoResetEnabled = false
	self.configureSound = Sounds.none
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

-- Java's SwitchBlock.SwitchBuild.
local SwitchBuild: any = setmetatable({}, Building)
SwitchBuild.__index = SwitchBuild
SwitchBlock.SwitchBuild = SwitchBuild
SwitchBlock.buildClass = SwitchBuild

function SwitchBuild.damage(self: any, amount: number)
	if self.block.privileged then
		return
	end
	Building.damage(self, amount)
end

function SwitchBuild.canPickup(self: any): boolean
	return not self.block.privileged
end

function SwitchBuild.collide(self: any, _other: any): boolean
	return not self.block.privileged
end

function SwitchBuild.configTapped(self: any): boolean
	self:configure(not self.enabled);
	(self.block :: any).clickSound:at(self)
	return false
end

function SwitchBuild.draw(_self: any)
	error("SwitchBlock: not yet ported (rendering)", 2)
end

function SwitchBuild.config(self: any): boolean
	return self.enabled
end

function SwitchBuild.version(_self: any): number
	return 1
end

function SwitchBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)

	if revision == 1 then
		self.enabled = read:bool()
	end
end

function SwitchBuild.write(self: any, write: any)
	Building.write(self, write)

	write:bool(self.enabled)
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
