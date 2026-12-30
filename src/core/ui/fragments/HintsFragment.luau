--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/HintsFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: fields that share a method's name take a Field suffix; the owner of a campaign on a server gets hints too; what the pointer is over is looked at in each frame of the game; a host may have a hint rest (rests).

-- The hints a player gets at the left of the screen, one at a time, as the game comes to what each is about.
--
-- The translation:
-- - A hint's fields that share a method's name are nameField, textField, completeField and finishedField. The rest keep
--   theirs. player.unit and player.team are fields (docs/ENTITY_COMPONENTS.md).
-- - HintsFragment.DefaultHint has upstream's hints by name, and HintsFragment.defaultHints is its values(), in order.
--   Each is an object, as an enum's constant with fields of its own is: what one remembers lasts as long as the process.
-- - HintsFragment.Hint has the interface's constants and its default methods.
--
-- rests is a function of the host's: whether a hint is to wait, since something else says the same or lies where it would. One that is there
-- goes, and comes back once it needn't wait any more.
local Actions = require("../../arc/scene/actions/Actions")
local Align = require("../../arc/util/Align")
local Binding = require("../../input/Binding")
local BlockFlag = require("../../world/meta/BlockFlag")
local Blocks = require("../../content/Blocks") :: any
local CommandAI = require("../../ai/types/CommandAI")
local ConstructBlock = require("../../world/blocks/ConstructBlock") :: any
local Core = require("../../arc/Core")
local EntityProcess = require("../../entities/EntityProcess")
local Env = require("../../world/meta/Env")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType")
local Interp = require("../../arc/math/Interp")
local Items = require("../../content/Items") :: any
local KeyCode = require("../../arc/input/KeyCode")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectSet = require("../../arc/struct/ObjectSet")
local OwnedCampaign = require("../../net/OwnedCampaign")
local PayloadBlock = require("../../world/blocks/payloads/PayloadBlock") :: any
local Planets = require("../../content/Planets") :: any
local Scl = require("../../arc/scene/ui/layout/Scl")
local SectorPresets = require("../../content/SectorPresets") :: any
local Seq = require("../../arc/struct/Seq")
local Structs = require("../../arc/util/Structs")
local Styles = require("../Styles")
local Team = require("../../game/Team") :: any
local Touchable = require("../../arc/scene/event/Touchable")
local UI = require("../../core/UI")
local Vars = require("../../Vars") :: any
local WidgetGroup = require("../../arc/scene/ui/layout/WidgetGroup")

local f32 = Num.f32

local function isTutorial(): boolean
	return Vars.state.rules.sector == SectorPresets.groundZero.sector
end
local foutTime = f32(0.6)

local HintsFragment = {}
HintsFragment.__index = HintsFragment

export type HintsFragment = any

-- Hint interface for defining any sort of message appearing at the left.
--
-- name(): hint name for preference storage. text(): displayed text. complete(): returns true if hint objective is
-- complete. show(): returns whether the hint is ready to be shown. order(): returns order integer, determines priority.
-- valid(): returns whether this hint should be processed, used for platform splits.
local Hint = {
	visibleDesktop = 1,
	visibleMobile = 2,
	visibleAll = bit32.bor(1, 2),
}
HintsFragment.Hint = Hint

-- finishes the hint - it should not be shown again
function Hint.finish(self: any)
	(Core.settings :: any):put(self:name() .. "-hint-done", true)
end

-- Returns whether the hint is finished - if true, it should not be shown again.
function Hint.finished(self: any): boolean
	return (Core.settings :: any):getBool(self:name() .. "-hint-done", false)
end

function HintsFragment.new(): HintsFragment
	local self: any = setmetatable({}, HintsFragment)
	-- All hints to be displayed in the game.
	self.hints = Seq.new():addAll(HintsFragment.defaultHints)

	self.current = nil
	self.group = WidgetGroup.new()
	self.events = ObjectSet.new()
	self.placedBlocks = ObjectSet.new()
	self.last = nil
	self.rests = nil
	return self
end

-- Whether a hint is ready to be shown, and needn't wait.
local function ready(self: any, hint: any): boolean
	return hint:show() and (self.rests == nil or not self.rests(hint))
end

-- How long this save was played, in milliseconds. The owner of a campaign that a server plays has no save here, whose time
-- upstream's host has: for them it is since they came to the sector. A guest has none in upstream either.
local function played(): number
	if OwnedCampaign.ask ~= nil then
		return Vars.state.tick / 60 * 1000
	end
	return Vars.control.saves:getTotalPlaytime()
end

-- Whether the pointer is over a derelict structure, which a hint waits for.
local function moused(self: HintsFragment)
	local input = Core.input :: any
	local build = Vars.world:buildWorld(input:mouseWorldX(), input:mouseWorldY())
	if build ~= nil and build.team == Team.derelict then
		self.events:add("derelictmouse")
	end
end

function HintsFragment.build(self: HintsFragment, parent: any)
	local group = self.group
	group:setFillParent(true)
	group.touchableField = Touchable.childrenOnly
	group.visibility = function(): boolean
		return (Core.settings :: any):getBool("hints", true) and Vars.ui.hudfrag:shown()
	end
	group:update(function()
		if self.current ~= nil then
			--current got completed
			if self.current:complete() then
				self:complete()
			elseif not self.current:show() then --current became hidden
				self:hide()
			elseif self.rests ~= nil and self.rests(self.current) then
				if not self.hints:contains(self.current) then
					self.hints:add(self.current)
				end
				self:hide()
			end
		elseif self.hints.size > 0 then
			--check one hint each frame to see if it should be shown.
			local hint = self.hints:find(function(h: any): boolean
				return ready(self, h)
			end)
			if hint ~= nil and hint:complete() then
				self.hints:remove(hint)
			elseif hint ~= nil and not Vars.renderer:isCutscene() and Vars.state:isGame() and played() > 8000 then
				self:display(hint)
			else
				--moused over a derelict structure
				moused(self)
			end
		end
	end)
	parent:addChild(group)

	-- The port's: the group isn't acted in every frame of the game (src/view/Panes), and the pointer may be over one for a few.
	Events.run(EventType.Trigger.update, function()
		if
			self.current == nil
			and self.hints.size > 0
			and Vars.state:isGame()
			and not self.events:contains("derelictmouse")
			and group.visibility()
		then
			moused(self)
		end
	end)

	self:checkNext()

	Events.on(EventType.BlockBuildEndEvent, function(event: any)
		if not event.breaking and event.unit == Vars.player.unit then
			self.placedBlocks:add(event.tile:block())
		end

		if event.breaking then
			self.events:add("break")
		end
	end)

	Events.run(EventType.Trigger.cannotUpgrade, function()
		self.events:add("cannotupgrade")
	end)
	Events.run(EventType.Trigger.fireCreate, function()
		self.events:add("fire")
	end)

	Events.on(EventType.ResetEvent, function()
		self.placedBlocks:clear()
		self.events:clear()
	end)

	Events.on(EventType.BuildingCommandEvent, function(e: any)
		if Obj.instanceOf(e.building, PayloadBlock.PayloadBlockBuild) then
			self.events:add("factorycontrol")
		end
	end)

	Events.on(EventType.BlockBuildBeginEvent, function(e: any)
		local c = e.tile.build
		if
			e.unit == Vars.player.unit
			and Obj.instanceOf(c, ConstructBlock.ConstructBuild)
			and c.prevBuild ~= nil
			and c.prevBuild:containsBoolf(function(b: any): boolean
				return b.team == Team.derelict
			end)
		then
			self.events:add("derelictbreak")
		end
	end)
end

function HintsFragment.checkNext(self: HintsFragment)
	if self.current ~= nil then
		return
	end

	self.hints:removeAll(function(h: any): boolean
		return not h:valid() or h:finished() or (h:show() and h:complete())
	end)
	self.hints:sortFloatf(function(h: any): number
		return h:order()
	end)

	local first = self.hints:find(function(h: any): boolean
		return ready(self, h)
	end)
	if first ~= nil and not Vars.renderer:isCutscene() and Vars.state:isGame() then
		self.hints:remove(first)
		self:display(first)
	end
end

function HintsFragment.display(self: HintsFragment, hint: any)
	if self.current ~= nil then
		return
	end

	self.group:fill(function(t: any)
		self.last = t
		t:left()
		t:table(Styles.black5, function(cont: any)
			cont:actions({ Actions.alpha(0), Actions.alpha(1, 1, Interp.smooth) })
			cont:margin(6):add(hint:text()):width(if Vars.mobile then 270 else 400):left():labelAlign(Align.left):wrap()
		end)
		t:row()
		t:button("@hint.skip", Styles.nonet, function()
			if self.current ~= nil then
				self:complete()
			end
		end)
			:size(112, 40)
			:left()
	end)

	self.current = hint
end

-- Completes and hides the current hint.
function HintsFragment.complete(self: HintsFragment)
	if self.current == nil then
		return
	end

	self.current:finish()
	self.hints:remove(self.current)

	self:hide()
end

-- Hides the current hint, but does not complete it.
function HintsFragment.hide(self: HintsFragment)
	--hide previous child if found
	if self.last ~= nil then
		self.last:actions({
			Actions.parallel(
				Actions.alpha(0, foutTime, Interp.smooth),
				Actions.translateBy(0, Scl.scl(-200), foutTime, Interp.smooth)
			),
			Actions.remove(),
		})
	end
	--check for next hint to display immediately
	self.current = nil
	self.last = nil
	self:checkNext()
end

function HintsFragment.shown(self: HintsFragment): boolean
	return self.current ~= nil
end

function HintsFragment.isSerpulo(): boolean
	return not Vars.state.rules:hasEnv(Env.scorching)
end

local DefaultHint = {}
DefaultHint.__index = DefaultHint
HintsFragment.defaultHints = {} :: { any }

local visibleDesktop, visibleMobile, visibleAll = Hint.visibleDesktop, Hint.visibleMobile, Hint.visibleAll

local function always(): boolean
	return true
end

-- visibility: Hint's. shown: always, unless given. Upstream's enum has a constructor for each way to leave them out.
local function hint(name: string, visibility: number, shown: () -> boolean, complete: () -> boolean)
	local made = setmetatable({
		nameField = name,
		ordinal = #HintsFragment.defaultHints,
		textField = nil,
		visibility = visibility,
		dependencies = {},
		finishedField = false,
		cached = false,
		completeField = complete,
		shown = shown,
	}, DefaultHint)
	table.insert(HintsFragment.defaultHints, made);
	(DefaultHint :: any)[name] = made
end

local function defaultData(): any
	return Vars.state.rules.defaultTeam:data()
end

local function isPayload(unit: any): boolean
	return EntityProcess.is(unit, "PayloadComp")
end

local function sectorPreset(): any
	return Vars.state:getSector().preset
end

hint("desktopMove", visibleDesktop, always, function(): boolean
	return Core.input:axis(Binding.moveX) ~= 0 or Core.input:axis(Binding.moveY) ~= 0
end)
hint("zoom", visibleDesktop, always, function(): boolean
	return Core.input:axis(KeyCode.scroll) ~= 0
end)
hint("breaking", visibleAll, function(): boolean
	return isTutorial() and defaultData():getCount(Blocks.conveyor) > 5
end, function(): boolean
	return Vars.ui.hints.events:contains("break")
end)
hint("desktopShoot", visibleDesktop, function(): boolean
	return HintsFragment.isSerpulo() and Vars.state.enemies > 0
end, function(): boolean
	return Vars.player.shooting
end)
hint("depositItems", visibleAll, function(): boolean
	return not Vars.player:dead() and Vars.player.unit:hasItem()
end, function(): boolean
	return not Vars.player:dead() and not Vars.player.unit:hasItem()
end)
hint("desktopPause", visibleDesktop, function(): boolean
	return isTutorial() and not Vars.net:active() and Vars.state.wave >= 2
end, function(): boolean
	return Core.input:keyTap(Binding.pause)
end)
hint("unitControl", visibleAll, function(): boolean
	return HintsFragment.isSerpulo()
		and defaultData().units.size > 2
		and not Vars.net:active()
		and not Vars.player:dead()
end, function(): boolean
	return not Vars.player:dead() and not Vars.player.unit.spawnedByCore
end)
--if the player is on fungal pass or has *ever* played fungal pass, don't show this hint, it's redundant.
--in general, this should only be necessary if the player is doing a custom game or sequence-broke somehow
hint("unitSelectControl", visibleAll, function(): boolean
	return HintsFragment.isSerpulo()
		and defaultData().units.size > 3
		and not Vars.net:active()
		and not Vars.player:dead()
		and Vars.state:getSector() ~= SectorPresets.fungalPass.sector
		and SectorPresets.fungalPass.sector.save == nil
end, function(): boolean
	local input = Vars.control.input
	if not input.commandMode or input.selectedUnits.size == 0 then
		return false
	end
	local ai = input.selectedUnits:first().controller
	return Obj.instanceOf(ai, CommandAI) and ai.targetPos ~= nil
end)
hint("respawn", visibleMobile, function(): boolean
	return not Vars.player:dead() and not Vars.player.unit.spawnedByCore
end, function(): boolean
	return not Vars.player:dead() and Vars.player.unit.spawnedByCore
end)
hint("launch", visibleAll, function(): boolean
	return (isTutorial() or Vars.state.rules.sector == SectorPresets.onset.sector)
		and Vars.state.rules.sector:isCaptured()
end, function(): boolean
	return Vars.ui.planet:isShown()
end)
hint("schematicSelect", visibleDesktop, function(): boolean
	return Vars.ui.hints.placedBlocks:contains(Blocks.router) or Vars.ui.hints.placedBlocks:contains(Blocks.ductRouter)
end, function(): boolean
	return Core.input:keyRelease(Binding.schematicSelect) or Core.input:keyTap(Binding.pick)
end)
hint("conveyorPathfind", visibleAll, function(): boolean
	return Vars.control.input.block == Blocks.titaniumConveyor
end, function(): boolean
	return Core.input:keyRelease(Binding.diagonalPlacement)
		or (Vars.mobile and (Core.settings :: any):getBool("swapdiagonal"))
end)
hint("boost", visibleDesktop, function(): boolean
	return not Vars.player:dead() and Vars.player.unit.type.canBoost
end, function(): boolean
	return Core.input:keyDown(Binding.boost)
end)
hint("blockInfo", visibleAll, function(): boolean
	return Vars.control.input.block == Blocks.graphitePress
end, function(): boolean
	return Vars.ui.content:isShown()
end)
hint("derelict", visibleAll, function(): boolean
	return Vars.ui.hints.events:contains("derelictmouse") and not isTutorial()
end, function(): boolean
	return Vars.ui.hints.events:contains("derelictbreak")
end)
hint("payloadPickup", visibleAll, function(): boolean
	return HintsFragment.isSerpulo()
		and not Vars.player:dead()
		and isPayload(Vars.player.unit)
		and Vars.player.unit.payloads:isEmpty()
end, function(): boolean
	return isPayload(Vars.player.unit) and Vars.player.unit.payloads:any()
end)
hint("payloadDrop", visibleAll, function(): boolean
	return not Vars.player:dead() and isPayload(Vars.player.unit) and Vars.player.unit.payloads:any()
end, function(): boolean
	return isPayload(Vars.player.unit) and Vars.player.unit.payloads:isEmpty()
end)
hint("waveFire", visibleAll, function(): boolean
	return Vars.ui.hints.events:contains("fire") and Blocks.wave:unlockedNow()
end, function(): boolean
	return Vars.indexer:getFlagged(Vars.state.rules.defaultTeam, BlockFlag.extinguisher).size > 0
end)
hint("rebuildSelect", visibleAll, function(): boolean
	return defaultData().plans.size >= 10
end, function(): boolean
	return Vars.control.input:isRebuildSelecting()
end)
hint("guardian", visibleAll, function(): boolean
	local boss = Vars.state:boss()
	return boss ~= nil
		and HintsFragment.isSerpulo()
		and boss.armor >= 4
		and Blocks.salvo:isUnlocked()
		and not boss:isFlying()
end, function(): boolean
	return Vars.state:boss() == nil
end)
hint("cannotUpgrade", visibleAll, function(): boolean
	return Vars.ui.hints.events:contains("cannotupgrade")
end, function(): boolean
	return false
end)
hint("factoryControl", visibleAll, function(): boolean
	return not (Vars.state:isCampaign() and Vars.state.rules.sector.preset == SectorPresets.onset)
		and defaultData():getBuildings(Blocks.tankFabricator).size
				+ defaultData():getBuildings(Blocks.groundFactory).size
			> 0
end, function(): boolean
	return Vars.ui.hints.events:contains("factorycontrol")
end)
hint("coreUpgrade", visibleAll, function(): boolean
	if
		not (
			Vars.state:isCampaign()
			and Vars.state.rules.sector.planet == Planets.serpulo
			and Blocks.coreFoundation:isUnlocked()
		)
	then
		return false
	end
	local core = Vars.state.rules.defaultTeam:core()
	return core ~= nil and core.block == Blocks.coreShard and core.items:has(Blocks.coreFoundation.requirements)
end, function(): boolean
	return Vars.ui.hints.placedBlocks:contains(Blocks.coreFoundation)
end)
hint("serpuloCoreZone", visibleAll, function(): boolean
	local state = Vars.state
	return state:isCampaign()
		and state:getPlanet() == Planets.serpulo
		and Vars.indexer:isBlockPresent(Blocks.coreZone)
		and (
			not state.rules.attackMode
			or state.stats:getDestroyed(Blocks.coreShard)
					+ state.stats:getDestroyed(Blocks.coreFoundation)
					+ state.stats:getDestroyed(Blocks.coreNucleus)
				> 0
		)
end, function(): boolean
	return Vars.state.rules.defaultTeam:cores().size > 1
end)
hint("presetLaunch", visibleAll, function(): boolean
	return Vars.state:isCampaign() and sectorPreset() == nil
end, function(): boolean
	return Vars.state:isCampaign() and sectorPreset() == SectorPresets.frozenForest
end)
--appear only when the player hasn't progressed much in the game yet
hint("presetDifficulty", visibleAll, function(): boolean
	return Vars.state:isCampaign()
		and sectorPreset() == nil
		and Vars.state:getSector().threat >= 0.5
		and not SectorPresets.tarFields.sector:isCaptured()
end, function(): boolean
	return Vars.state:isCampaign() and sectorPreset() ~= nil
end)
hint("coreIncinerate", visibleAll, function(): boolean
	if not Vars.state:isCampaign() then
		return false
	end
	local core = Vars.state.rules.defaultTeam:core()
	return core ~= nil and core.items:get(Items.copper) >= core.storageCapacity - 10
end, function(): boolean
	return false
end)

function DefaultHint.toString(self: any): string
	return self.nameField
end

function DefaultHint.name(self: any): string
	return self.nameField
end

function DefaultHint.finished(self: any): boolean
	if not self.cached then
		self.cached = true
		self.finishedField = (Core.settings :: any):getBool(self:name() .. "-hint-done", false)
	end
	return self.finishedField
end

function DefaultHint.finish(self: any)
	self.finishedField = true
	(Core.settings :: any):put(self:name() .. "-hint-done", true)
end

function DefaultHint.text(self: any): string
	if self.textField == nil then
		local bundle, key = Core.bundle :: any, "hint." .. self:name()
		local text: string = if Vars.mobile and bundle:has(key .. ".mobile")
			then bundle:get(key .. ".mobile")
			else bundle:get(key)
		if not Vars.mobile then
			text = string.gsub(string.gsub(text, "tap", "click"), "Tap", "Click")
		end
		self.textField = text
	end
	return UI.formatIcons(self.textField)
end

function DefaultHint.complete(self: any): boolean
	return self.completeField()
end

function DefaultHint.show(self: any): boolean
	return self.shown()
		and (
			#self.dependencies == 0
			or not Structs.containsBoolf(self.dependencies, function(d: any): boolean
				return not d:finished()
			end)
		)
end

function DefaultHint.order(self: any): number
	return self.ordinal
end

function DefaultHint.valid(self: any): boolean
	return (Vars.mobile and bit32.band(self.visibility, visibleMobile) ~= 0)
		or (not Vars.mobile and bit32.band(self.visibility, visibleDesktop) ~= 0)
end

HintsFragment.DefaultHint = DefaultHint

return HintsFragment
