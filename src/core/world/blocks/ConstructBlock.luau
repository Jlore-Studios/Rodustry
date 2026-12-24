--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/ConstructBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: the differences listed below.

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
--   - ConstructBuild's construct(unit, core, amount, config) is constructUnit: every building class's construct is its
--     constructor here. Its progress field is progressField, beside progress().
--   - Java's Math.round(float) is the local round.
--   - The building starts with content's air where the Blocks holder isn't wired, as Build does.
--   - shouldPlay and calcPitch read Time.millis, which is simulated time here (Time's header). A server draws its pitches
--     from Mathf.rand too, as upstream's does.
--   - A game whose rules have no fog shows every tile to everyone (FogControl.isVisibleTile's first line), so
--     Vars.fogControl is asked only for one that has.
--
-- What needs a global the host has not made (Vars.player, or Vars.fogControl where there is fog) errors, naming it.
local Block = require("../Block")
local Building: any = require("../../entities/Building")
local Call = require("../../gen/Call")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType")
local Graphics = require("../../arc/Graphics")
local LAccess = require("../../logic/LAccess")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Shaders = require("../../graphics/Shaders")
local Sounds = require("../../gen/Sounds")
local Time = require("../../arc/util/Time")
local Vars = require("../../Vars")

local f32 = Num.f32
local SystemCursor = Graphics.Cursor.SystemCursor

local ConstructBlock = setmetatable({}, Block)
ConstructBlock.__index = ConstructBlock

export type ConstructBlock = any

-- For a global of Vars that the host hasn't made.
local function missing(what: string): never
	error(`ConstructBlock: {what} isn't set`, 3)
end

-- Java's Math.round(float): the closest int, ties rounding up.
local function round(value: number): number
	return Num.toInt(math.floor(value + 0.5))
end

-- FogControl.isVisibleTile (the header).
local function isVisibleTile(team: any, x: number, y: number): boolean
	if Vars.fogControl == nil then
		if (Vars.state.rules :: any).fog then
			return missing("Vars.fogControl")
		end
		return true
	end
	return Vars.fogControl:isVisibleTile(team, x, y)
end
ConstructBlock.isVisibleTile = isVisibleTile

-- When a build sound last played, when a pitch was last asked for, and how far up the scale it is.
ConstructBlock.lastPlayed = 0
ConstructBlock.lastTime = 0
ConstructBlock.pitchSeq = 0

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

-- Plays a block's build sound.
local function play(sound: any, tile: any, changesPitch: boolean, up: boolean)
	if ConstructBlock.shouldPlay() then
		sound:at(tile, if changesPitch then ConstructBlock.calcPitch(up) else 1)
	end
end

-- Upstream's @Remote server call: the deconstructed tile is cleared, with its break effect.
function ConstructBlock.deconstructFinish(tile: any, block: any, builder: any)
	if tile == nil then
		return
	end

	local team = tile:team()
	if not Vars.headless then
		if Vars.player == nil then
			missing("Vars.player")
		end
		if isVisibleTile(Vars.player.team, tile.x, tile.y) then
			block.breakEffect:at(tile:drawx(), tile:drawy(), block.size, block.mapColor)
			play(block:getBreakSound(), tile, block.breakPitchChange, false)
		end
	end
	Events.fire(EventType.BlockBuildEndEvent.new(tile, builder, team, true, nil))
	tile:remove()
end

-- Upstream's @Remote server call: the finished block (or floor) takes the tile over.
function ConstructBlock.constructFinish(tile: any, block: any, builder: any, rotation: number, team: any, config: any)
	if tile == nil then
		return
	end

	local healthf = if tile.build == nil then 1 else tile.build:healthf()
	local prev = if Building.instanceOf(tile.build, ConstructBlock.ConstructBuild) then tile.build.prevBuild else nil

	local OverlayFloor = (require :: any)("./environment/OverlayFloor")
	if OverlayFloor.instanceOf(block) then
		tile:setOverlay(block)
	elseif (require :: any)("./environment/Floor").instanceOf(block) then
		tile:setFloor(block)
		if not OverlayFloor.instanceOf(tile:overlay()) and not block.supportsOverlay then
			tile:setOverlay(Vars.content:block("air"))
		end
	else
		tile:setBlock(block, team, rotation)
	end

	if tile.build ~= nil and tile.build.block == block then
		tile.build.health = f32(block.health * healthf)
		if Vars.indexer ~= nil then
			(Vars.indexer :: any):notifyHurt(tile.build)
		end

		if config ~= nil then
			tile.build:configured(builder, config)
		end

		if prev ~= nil and prev.size > 0 then
			tile.build:overwrote(prev)
		end

		if builder ~= nil and builder:getControllerName() ~= nil then
			tile.build.lastAccessed = builder:getControllerName()
		end

		-- make sure block indexer knows it's damaged
		if Vars.indexer ~= nil then
			Vars.indexer:notifyHealthChanged(tile.build)
		end

		-- last builder was this local client player, call placed()
		if not Vars.headless then
			if Vars.player == nil then
				missing("Vars.player")
			end
			if builder == Vars.player.unit then
				tile.build:playerPlaced(config)
			end
		end
	end

	if isVisibleTile(team, tile.x, tile.y) then
		block.placeEffect:at(tile:drawx(), tile:drawy(), block.size)
		play(block.placeSound, tile, block.placePitchChange, true)
	end

	block:placeEnded(tile, builder, rotation, config)

	Events.fire(EventType.BlockBuildEndEvent.new(tile, builder, team, false, config))
end

-- Whether a build sound may play yet: one every 32 milliseconds.
function ConstructBlock.shouldPlay(): boolean
	if Time.timeSinceMillis(ConstructBlock.lastPlayed) >= 32 then
		ConstructBlock.lastPlayed = Time.millis()
		return true
	end
	return false
end

-- The pitch of the next build sound, walking up (or down) while builds come thick and fast.
function ConstructBlock.calcPitch(up: boolean): number
	if Time.timeSinceMillis(ConstructBlock.lastTime) < 16 * 30 then
		ConstructBlock.lastTime = Time.millis()
		ConstructBlock.pitchSeq += 1
		if ConstructBlock.pitchSeq > 30 then
			ConstructBlock.pitchSeq = 0
		end
		return f32(1 + f32(Mathf.clamp(f32(ConstructBlock.pitchSeq / 30)) * f32(if up then 1.9 else -0.4)))
	end
	ConstructBlock.pitchSeq = 0
	ConstructBlock.lastTime = Time.millis()
	return Mathf.random(f32(0.7), f32(1.3))
end

-- The repair sound at a tile, for whoever can see it.
function ConstructBlock.playRepairSound(team: any, tile: any)
	if not Vars.headless and ConstructBlock.shouldPlay() and isVisibleTile(team, tile.x, tile.y) then
		Sounds.blockRepair:at(tile, ConstructBlock.calcPitch(true))
	end
end

-- A build is finished: the remote places the block, then its building is told it was placed.
function ConstructBlock.constructed(tile: any, block: any, builder: any, rotation: number, team: any, config: any)
	Call.constructFinish(tile, block, builder, rotation, team, config)
	if tile.build ~= nil then
		tile.build:placed()
	end
end

function ConstructBlock.isHidden(_self: ConstructBlock): boolean
	return true
end

-- Java's ConstructBlock.ConstructBuild.
local ConstructBuild = setmetatable({}, Building)
ConstructBuild.__index = ConstructBuild
ConstructBlock.ConstructBuild = ConstructBuild
ConstructBlock.buildClass = ConstructBuild

function ConstructBuild.construct(self: any, block: any)
	Building.construct(self, block)
	local air = Vars.content:block("air")
	-- The recipe of the block that is being (de)constructed. Never null.
	self.current = air
	-- The block that used to be here. Never null.
	self.previous = air
	-- Buildings that previously occupied this location.
	self.prevBuild = nil

	self.progressField = 0
	self.buildCost = 0
	self.lastConfig = nil
	self.lastBuilder = nil
	self.wasConstructing = false
	self.activeDeconstruct = false
	self.constructColor = 0

	-- One of each per requirement of current: items due but not yet moved, items accounted for in all, and items still
	-- to take from the core (or given back to it).
	self.accumulator = nil
	self.totalAccumulator = nil
	self.itemsLeft = nil
end

function ConstructBuild.getDisplayName(self: any): string
	return Core.bundle:format("block.constructing", { self.current.localizedName })
end

function ConstructBuild.getDisplayIcon(self: any): any
	return self.current.fullIcon
end

function ConstructBuild.checkSolid(self: any): boolean
	return self.current.solid or self.previous.solid
end

function ConstructBuild.getCursor(self: any): any
	return if self:interactable(Vars.player.team) then SystemCursor.hand else SystemCursor.arrow
end

function ConstructBuild.tapped(self: any)
	local player = Vars.player
	-- if the target is constructable, begin constructing
	if self.current:isPlaceable() and player:isBuilder() then
		local input = Vars.control.input
		if input.buildWasAutoPaused and not input.isBuilding then
			input.isBuilding = true
		end
		local BuildPlan = (require :: any)("../../entities/units/BuildPlan")
		player.unit:addBuild(
			BuildPlan.new(self.tile.x, self.tile.y, self.rotation, self.current, self.lastConfig),
			false
		)
	end
end

function ConstructBuild.sense(self: any, sensor: any): number
	if sensor == LAccess.progress then
		return Mathf.clamp(self.progressField)
	elseif sensor == LAccess.breaking then
		return if self.activeDeconstruct then 1 else 0
	end
	return Building.sense(self, sensor)
end

function ConstructBuild.senseObject(self: any, sensor: any): any
	if sensor == LAccess.building then
		return self.current
	end
	return Building.senseObject(self, sensor)
end

function ConstructBuild.onDestroyed(self: any)
	local Fx = (require :: any)("../../content/Fx")
	Fx.blockExplosionSmoke:at(self.tile)

	-- Effect.rubble does nothing on a server.
	if not Vars.headless and not self.tile:floor().solid and self.tile:floor():hasSurface() then
		(require :: any)("../../entities/Effect").rubble(self.x, self.y, self.block.size)
	end
end

function ConstructBuild.updateTile(self: any)
	-- auto-remove air blocks
	if self.current == Vars.content:block("air") then
		self:remove()
	end

	self.constructColor = Mathf.lerpDelta(self.constructColor, if self.activeDeconstruct then 1 else 0, f32(0.2))
	self.activeDeconstruct = false
end

function ConstructBuild.draw(self: any)
	local current, previous, air = self.current, self.previous, Vars.content:block("air")
	--do not draw air
	if current == air then
		return
	end

	if previous ~= current and previous ~= air and previous.fullIcon:found() then
		Draw.rect(previous.fullIcon, self.x, self.y, if previous.rotate then self:rotdeg() else 0)
	end

	Draw.draw(Layer.blockBuilding, function()
		Draw.color(Pal.accent, Pal.remove, self.constructColor)
		local noOverrides = current.regionRotated1 == -1 and current.regionRotated2 == -1

		for i, region in current:getGeneratedIcons() do
			local shader = Shaders.blockbuild
			shader.region = region
			shader.time = Time.time
			shader.progress = self.progressField

			local rotated = noOverrides or current.regionRotated2 == i - 1 or current.regionRotated1 == i - 1
			Draw.rect(
				region,
				self.x,
				self.y,
				if current.rotate and rotated then self:rotdeg() + current.visualRotationOffset else 0
			)
			Draw.flush()
		end

		Draw.color()
	end)
end

-- Java's construct(Unit, Building, float, Object): builds by amount, a fraction of the whole, as far as the core can pay.
function ConstructBuild.constructUnit(self: any, builder: any, core: any?, amount: number, config: any)
	if self.accumulator == nil or self.totalAccumulator == nil then
		return
	end

	self.wasConstructing = true
	self.activeDeconstruct = false

	if builder:isPlayer() then
		self.lastBuilder = builder
	end

	self.lastConfig = config

	local requirements = self.current.requirements
	if #requirements ~= #self.accumulator or #self.totalAccumulator ~= #requirements then
		self:setConstruct(self.previous, self.current)
	end

	local rules: any = Vars.state.rules
	local teamInfinite = self.team:rules().infiniteResources
	local infinite = teamInfinite or rules.infiniteResources
	local accumulator, totalAccumulator, itemsLeft = self.accumulator, self.totalAccumulator, self.itemsLeft

	local maxProgress = if core == nil or teamInfinite then amount else self:checkRequired(core.items, amount, false)

	for i, stack in requirements do
		local reqamount = round(f32(rules.buildCostMultiplier * stack.amount))
		local gained = f32(reqamount * maxProgress)
		-- add min amount progressed to the accumulator
		accumulator[i] = f32(accumulator[i] + Num.min(gained, f32(reqamount - totalAccumulator[i])))
		totalAccumulator[i] = Num.min(f32(totalAccumulator[i] + gained), reqamount)
	end

	maxProgress = if core == nil or teamInfinite then maxProgress else self:checkRequired(core.items, maxProgress, true)

	self.progressField = Mathf.clamp(f32(self.progressField + maxProgress))

	if self.progressField >= 1 or rules.infiniteResources then
		local canFinish = not self.current:isOverPlacementLimit(self.team)

		-- look at leftover resources to consume, get them from the core if necessary, delay building if not
		if not infinite then
			for i, left in itemsLeft do
				if left > 0 then
					if core ~= nil and core.items:has(requirements[i].item, left) then
						core.items:remove(requirements[i].item, left)
						itemsLeft[i] = 0
					else
						canFinish = false
						break
					end
				end
			end
		end

		if canFinish then
			if self.lastBuilder == nil then
				self.lastBuilder = builder
			end
			if not Vars.net:client() then
				ConstructBlock.constructed(
					self.tile,
					self.current,
					self.lastBuilder,
					Num.int8(self.rotation),
					builder.team,
					config
				)
			end
		end
	end
end

-- Takes amount of the whole down, and gives the core its refund.
function ConstructBuild.deconstruct(self: any, builder: any, core: any?, amount: number)
	if self.accumulator == nil or self.totalAccumulator == nil then
		return
	end

	-- reset accumulated resources when switching modes
	if self.wasConstructing then
		for i in self.accumulator do
			self.accumulator[i] = 0
		end
		for i in self.totalAccumulator do
			self.totalAccumulator[i] = 0
		end
	end

	self.wasConstructing = false
	self.activeDeconstruct = true
	local rules: any = Vars.state.rules
	local deconstructMultiplier = rules.deconstructRefundMultiplier

	if builder:isPlayer() then
		self.lastBuilder = builder
	end

	local requirements = self.current.requirements
	if #requirements ~= #self.accumulator or #self.totalAccumulator ~= #requirements then
		self:setDeconstruct(self.current)
	end
	local accumulator, totalAccumulator, itemsLeft = self.accumulator, self.totalAccumulator, self.itemsLeft

	-- make sure you take into account that you can't deconstruct more than there is deconstructed
	local clampedAmount = Num.min(amount, self.progressField)

	for i, stack in requirements do
		local reqamount = round(f32(rules.buildCostMultiplier * stack.amount))
		-- add scaled amount progressed to the accumulator
		accumulator[i] = f32(
			accumulator[i]
				+ Num.min(
					f32(f32(clampedAmount * deconstructMultiplier) * reqamount),
					f32(f32(deconstructMultiplier * reqamount) - totalAccumulator[i])
				)
		)
		totalAccumulator[i] =
			Num.min(f32(totalAccumulator[i] + f32(f32(reqamount * clampedAmount) * deconstructMultiplier)), reqamount)

		local accumulated = Num.toInt(accumulator[i]) -- get amount

		if clampedAmount > 0 and accumulated > 0 then -- if it's positive, add it to the core
			if core ~= nil and stack.item:unlockedNowHost() then -- only accept items that are unlocked
				local accepting = math.min(accumulated, core.storageCapacity - core.items:get(stack.item))
				-- transfer items directly, as this is not production.
				if not rules.infiniteResources then
					core.items:add(stack.item, accepting)
				end
				itemsLeft[i] += accepting
				accumulator[i] = f32(accumulator[i] - accepting)
			else
				accumulator[i] = f32(accumulator[i] - accumulated)
			end
		end
	end

	self.progressField = Mathf.clamp(f32(self.progressField - amount))

	if self.progressField <= self.current.deconstructThreshold or rules.infiniteResources then
		-- add any leftover items that weren't obtained due to rounding errors
		if core ~= nil and not rules.infiniteResources then
			for i, stack in requirements do
				local target =
					Mathf.round(f32(f32(stack.amount * rules.buildCostMultiplier) * rules.deconstructRefundMultiplier))
				local remaining = target - itemsLeft[i]

				if stack.item:unlockedNowHost() then
					core.items:add(
						stack.item,
						Mathf.clampInt(remaining, 0, core.storageCapacity - core.items:get(stack.item))
					)
				end
				itemsLeft[i] = target
			end
		end

		if self.lastBuilder == nil then
			self.lastBuilder = builder
		end
		Call.deconstructFinish(self.tile, self.current, self.lastBuilder)
	end
end

-- How much of amount the inventory can pay for, taking the items due if remove is set.
function ConstructBuild.checkRequired(self: any, inventory: any, amount: number, remove: boolean): number
	local maxProgress = amount
	local rules: any = Vars.state.rules
	local infinite = self.team:rules().infiniteResources or rules.infiniteResources
	local accumulator, itemsLeft = self.accumulator, self.itemsLeft

	for i, stack in self.current.requirements do
		-- there is no need to remove items that have already been fully taken out
		if itemsLeft[i] == 0 then
			continue
		end

		local sclamount = round(f32(rules.buildCostMultiplier * stack.amount))
		local required = Num.toInt(accumulator[i]) -- calculate items that are required now

		if inventory:get(stack.item) == 0 and sclamount ~= 0 then
			maxProgress = 0
		elseif required > 0 then -- if this amount is positive...
			-- calculate how many items it can actually use
			local maxUse = math.min(required, inventory:get(stack.item))
			-- get this as a fraction
			local fraction = f32(maxUse / required)

			-- move max progress down if this fraction is less than 1
			maxProgress = Num.min(maxProgress, f32(maxProgress * fraction))

			accumulator[i] = f32(accumulator[i] - maxUse)

			-- remove stuff that is actually used
			if remove and not infinite then
				inventory:remove(stack.item, maxUse)
				itemsLeft[i] -= maxUse
			end
		end
		-- else, no items are required yet, so just keep going
	end

	return maxProgress
end

function ConstructBuild.progress(self: any): number
	return self.progressField
end

function ConstructBuild.setConstruct(self: any, previous: any, block: any)
	if block == nil then
		return
	end

	local multiplier = (Vars.state.rules :: any).buildCostMultiplier
	local count = #block.requirements
	self.constructColor = 0
	self.wasConstructing = true
	self.current = block
	self.previous = previous
	self.buildCost = f32(block.buildTime * multiplier)
	self.itemsLeft = table.create(count, 0)
	self.accumulator = table.create(count, 0)
	self.totalAccumulator = table.create(count, 0)

	for i, stack in block.requirements do
		self.itemsLeft[i] = Mathf.round(f32(stack.amount * multiplier))
	end
	if Vars.pathfinder ~= nil then
		Vars.pathfinder:updateTile(self.tile)
	end
end

function ConstructBuild.setDeconstruct(self: any, previous: any)
	if previous == nil then
		return
	end

	local count = #previous.requirements
	self.constructColor = 1
	self.wasConstructing = false
	self.previous = previous
	self.progressField = 1
	self.current = previous
	self.buildCost = f32(previous.buildTime * (Vars.state.rules :: any).buildCostMultiplier)
	self.itemsLeft = table.create(count, 0)
	self.accumulator = table.create(count, 0)
	self.totalAccumulator = table.create(count, 0)
	if Vars.pathfinder ~= nil then
		Vars.pathfinder:updateTile(self.tile)
	end
end

function ConstructBuild.version(_self: any): number
	return 1
end

function ConstructBuild.write(self: any, write: any)
	Building.write(self, write)
	write:f(self.progressField)
	write:s(self.previous.id)
	write:s(self.current.id)

	if self.accumulator == nil then
		write:b(-1)
	else
		write:b(#self.accumulator)
		for i, due in self.accumulator do
			write:f(due)
			write:f(self.totalAccumulator[i])
			write:i(self.itemsLeft[i])
		end
	end
end

function ConstructBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.progressField = read:f()
	local pid = read:s()
	local rid = read:s()
	local acsize = read:b()

	if acsize ~= -1 then
		if acsize < 0 then
			error(`NegativeArraySizeException: {acsize}`, 0)
		end
		self.accumulator = table.create(acsize, 0)
		self.totalAccumulator = table.create(acsize, 0)
		self.itemsLeft = table.create(acsize, 0)
		for i = 1, acsize do
			self.accumulator[i] = read:f()
			self.totalAccumulator[i] = read:f()
			if revision >= 1 then
				self.itemsLeft[i] = read:i()
			end
		end
	end

	if pid ~= -1 then
		self.previous = Vars.content:block(pid)
	end
	if rid ~= -1 then
		self.current = Vars.content:block(rid)
	end

	local air = Vars.content:block("air")
	if self.previous == nil then
		self.previous = air
	end
	if self.current == nil then
		self.current = air
	end

	self.buildCost = f32(self.current.buildTime * (Vars.state.rules :: any).buildCostMultiplier)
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
