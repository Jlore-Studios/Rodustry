--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/ConstructBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: partial: the data, get and isHidden; no building, world remotes, sounds or pitch.

-- A block in the process of construction: one per size ("build1" to "build16"), standing in a
-- tile while its real block is built up or torn down. Its building holds the block being
-- (de)constructed, the progress and the per-requirement accounts, and takes the tile over with
-- the finished block (or clears it) at the ends.
--
-- The translation:
--   - The constructor takes a size, not a name. ContentData makes content by name, and the dump
--     also names this class as a value (every construct block's subclass), so the module in
--     ContentData's registry must be the class itself: new tells its argument apart as it runs,
--     a number being upstream's size and a string the dump's name, whose size it reads out of
--     "build<size>". (ItemUnitStance could use a ByName adapter instead: nothing names it as a
--     class.)
--   - consBlocks, upstream's private registry by size, is a local: Java's consBlocks[size - 1] is
--     consBlocks[size] here. Making a construct block registers it, as upstream's constructor
--     does, so the last one made of a size is the one get returns.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ConstructBuild, upstream's inner class, comes with the buildings, and with it
--     the (de)construction accounts, the senses and the saved form.
--   - The world remotes: constructFinish and deconstructFinish work a real tile (Tiles, fog and
--     the indexer), and constructed goes through Call; the nil-tile guards are live, as
--     AutoDoor's remote is.
--   - The sound pitch: shouldPlay and calcPitch (and with them playRepairSound past its headless
--     check) read Time.millis, a wall clock the pure core never reads (Time's header). Their
--     statics (lastTime, pitchSeq, lastPlayed) come with them.
local Block = require("../Block")
local Vars = require("../../Vars")

local ConstructBlock = setmetatable({}, Block)
ConstructBlock.__index = ConstructBlock

export type ConstructBlock = any

local function notPorted(what: string): never
	error(`ConstructBlock: not yet ported ({what})`, 3)
end

-- The construct block of each size: Java's consBlocks[size - 1] is consBlocks[size] here.
local consBlocks: { [number]: ConstructBlock } = {}

function ConstructBlock.construct(self: ConstructBlock, size: number)
	Block.construct(self, "build" .. size)
	self.size = size
	self.update = true
	self.health = 10
	self.consumesTap = true
	self.solidifes = true
	self.generateIcons = false
	self.inEditor = false
	if size < 1 or size > Vars.maxBlockSize then
		error(`Index {size - 1} out of bounds for length {Vars.maxBlockSize}`, 2)
	end
	consBlocks[size] = self
	self.sync = true
end

-- Upstream's new(size); a string is the dump's name for ContentData (the header says why).
function ConstructBlock.new(size: number | string): ConstructBlock
	if type(size) == "string" then
		local digits = string.match(size, "^build(%d+)$")
		if digits == nil then
			error(`ConstructBlock: no size in the block name '{size}'`, 2)
		end
		size = tonumber(digits) :: number
	end
	local self = setmetatable({}, ConstructBlock)
	ConstructBlock.construct(self, size :: number)
	return self
end

-- Returns a ConstructBlock by size.
function ConstructBlock.get(size: number): ConstructBlock
	if size > Vars.maxBlockSize then
		error(`IllegalArgumentException: No. Don't place ConstructBlocks of size greater than {Vars.maxBlockSize}`, 2)
	end
	if size < 1 then
		error(`Index {size - 1} out of bounds for length {Vars.maxBlockSize}`, 2)
	end
	return consBlocks[size]
end

-- Upstream's @Remote server call: the deconstructed tile is cleared, with its break effect.
function ConstructBlock.deconstructFinish(tile: any, _block: any, _builder: any)
	if tile == nil then
		return
	end
	notPorted("tiles, fog and effects")
end

-- Upstream's @Remote server call: the finished block (or floor) takes the tile over.
function ConstructBlock.constructFinish(
	tile: any,
	_block: any,
	_builder: any,
	_rotation: number,
	_team: any,
	_config: any
)
	if tile == nil then
		return
	end
	notPorted("tiles, fog and effects")
end

-- Whether a build sound may play yet: upstream spaces them by the wall clock (the header).
function ConstructBlock.shouldPlay(): boolean
	return notPorted("Time.millis")
end

-- The pitch of the next build sound, walking up (or down) while builds come thick and fast.
function ConstructBlock.calcPitch(_up: boolean): number
	return notPorted("Time.millis")
end

-- The repair sound at a tile, for whoever can see it.
function ConstructBlock.playRepairSound(_team: any, _tile: any)
	if Vars.headless then
		return
	end
	ConstructBlock.shouldPlay()
	notPorted("fog and sounds")
end

-- A build is finished: the remote places the block, then its building is told it was placed.
function ConstructBlock.constructed(_tile: any, _block: any, _builder: any, _rotation: number, _team: any, _config: any)
	notPorted("Call")
end

function ConstructBlock.isHidden(_self: ConstructBlock): boolean
	return true
end

-- Whether x is a ConstructBlock: its class, or a superclass of its class, is ConstructBlock.
function ConstructBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConstructBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConstructBlock
