--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/PlacementFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field hover is hoverField.

-- The blocks to build and their categories, at the bottom right, with what the one picked or hovered over is above them.
-- In command mode, the units commanded are in their place.
local Align = require("../../arc/util/Align")
local Binding = require("../../input/Binding") :: any
local Bits = require("../../arc/struct/Bits")
local Blocks = require("../../content/Blocks") :: any
local ButtonGroup = require("../../arc/scene/ui/ButtonGroup")
local Category = require("../../type/Category") :: any
local ClickListener = require("../../arc/scene/event/ClickListener")
local Color = require("../../arc/graphics/Color")
local CommandAI = require("../../ai/types/CommandAI")
local ConstructBlock = require("../../world/blocks/ConstructBlock") :: any
local Core = require("../../arc/Core") :: any
local EntityProcess = require("../../entities/EntityProcess")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType")
local Fonts = require("../Fonts")
local HandCursorListener = require("../../arc/scene/event/HandCursorListener")
local Icon = require("../../gen/Icon") :: any
local Image = require("../../arc/scene/ui/Image")
local InputHandler = require("../../input/InputHandler") :: any
local KeyCode = require("../../arc/input/KeyCode")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectFloatMap = require("../../arc/struct/ObjectFloatMap")
local ObjectMap = require("../../arc/struct/ObjectMap")
local Pal = require("../../graphics/Pal")
local Scaling = require("../../arc/util/Scaling")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Stack = require("../../arc/scene/ui/layout/Stack")
local StatValues = require("../../world/meta/StatValues") :: any
local Styles = require("../Styles") :: any
local Table = require("../../arc/scene/ui/layout/Table")
local Tex = require("../../gen/Tex") :: any
local TextureRegionDrawable = require("../../arc/scene/style/TextureRegionDrawable")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Tooltips = (require("../../arc/scene/ui/Tooltip") :: any).Tooltips
local Touchable = require("../../arc/scene/event/Touchable")
local UI = require("../../core/UI")
local Units = require("../../entities/Units")
local Vars = require("../../Vars") :: any

local f32 = Num.f32

local rowWidth = 4

local PlacementFragment = {}
PlacementFragment.__index = PlacementFragment

export type PlacementFragment = any

-- Java's Boolean.compare.
local function compareBool(a: boolean, b: boolean): number
	return if a == b then 0 elseif a then 1 else -1
end

function PlacementFragment.new(): PlacementFragment
	local self: any = setmetatable({}, PlacementFragment)
	self.currentCategory = Category.distribution

	self.returnArray, self.returnArray2 = Seq.new(), Seq.new()
	self.returnCatArray = Seq.new()
	-- By the category's ordinal, from 1.
	self.categoryEmpty = table.create(#Category.all, false)
	self.selectedBlocks = ObjectMap.new()
	self.scrollPositions = ObjectFloatMap.new()
	self.menuHoverBlock = nil
	self.hoverField = nil
	self.lastFlowBuild, self.nextFlowBuild = nil, nil
	self.lastDisplayState = nil
	self.lastTeam = nil
	self.wasHovered = false
	self.blockTable, self.toggler, self.topTable, self.blockCatTable, self.commandTable = nil, nil, nil, nil, nil
	self.mainStack = nil
	self.blockPane = nil
	self.rebuildCommand = nil
	self.blockSelectEnd, self.wasCommandMode = false, false
	self.blockSelectSeq = 0
	self.blockSelectSeqMillis = 0
	self.blockSelect = {
		Binding.blockSelect01,
		Binding.blockSelect02,
		Binding.blockSelect03,
		Binding.blockSelect04,
		Binding.blockSelect05,
		Binding.blockSelect06,
		Binding.blockSelect07,
		Binding.blockSelect08,
		Binding.blockSelect09,
		Binding.blockSelect10,
		Binding.blockSelectLeft,
		Binding.blockSelectRight,
		Binding.blockSelectUp,
		Binding.blockSelectDown,
	}

	Events.on(EventType.WorldLoadEvent, function()
		Core.app:post(function()
			self.currentCategory = Category.distribution
			Vars.control.input.block = nil
			self:rebuild()
		end)
	end)

	Events.run(EventType.Trigger.unitCommandChange, function()
		if self.rebuildCommand ~= nil then
			self.rebuildCommand()
		end
	end)

	Events.on(EventType.UnlockEvent, function(event: any)
		if Obj.instanceOf(event.content, require("../../world/Block")) then
			self:rebuild()
		end
	end)

	Events.on(EventType.ResetEvent, function()
		self.selectedBlocks:clear()
	end)

	Events.run(EventType.Trigger.update, function()
		local last, next_ = self.lastFlowBuild, self.nextFlowBuild
		--disable flow updating on previous building so it doesn't waste CPU
		if last ~= nil and last ~= next_ then
			if last:flowItems() ~= nil then
				last:flowItems():stopFlow()
			end
			if last.liquids ~= nil then
				last.liquids:stopFlow()
			end
		end

		self.lastFlowBuild = next_

		if next_ ~= nil then
			if next_:flowItems() ~= nil then
				next_:flowItems():updateFlow()
			end
			if next_.liquids ~= nil then
				next_.liquids:updateFlow()
			end
		end
	end)
	return self
end

function PlacementFragment.hover(self: PlacementFragment): any
	return self.hoverField
end

function PlacementFragment.rebuild(self: PlacementFragment)
	--category does not change on rebuild anymore, only on new world load
	local group = self.toggler.parent
	local index = self.toggler:getZIndex()
	self.toggler:remove()
	self:build(group)
	self.toggler:setZIndex(index)
	self.lastDisplayState = nil
end

function PlacementFragment.updatePick(self: PlacementFragment, input: any): boolean
	local world, player, state = Vars.world, Vars.player, Vars.state
	local tile = world:tileWorld(Core.input:mouseWorldX(), Core.input:mouseWorldY())
	if tile ~= nil and Core.input:keyTap(Binding.pick) and player:isBuilder() and not Core.scene:hasDialog() then --mouse eyedropper select
		local build = tile.build

		--can't middle click buildings in fog
		if build ~= nil and build:inFogTo(player.team) then
			build = nil
		end

		local tryBlock: any = if build == nil
			then nil
			elseif Obj.instanceOf(build, ConstructBlock.ConstructBuild) then build.current
			else build.block
		local tryConfig: any = if build == nil or not build.block.copyConfig then nil else build:config()

		for _, req in player.unit.plans do
			if not req.breaking and req.block:bounds(req.x, req.y, Tmp.r1):contains(Core.input:mouseWorld()) then
				tryBlock = req.block
				tryConfig = req.config
				break
			end
		end

		if tryBlock == nil and state.rules.editor then
			tryBlock = if tile:block() ~= Blocks.air
				then tile:block()
				elseif tile:overlay() ~= Blocks.air then tile:overlay()
				elseif tile:floor() ~= Blocks.air then tile:floor()
				else nil
		end

		if tryBlock ~= nil and build == nil and tryConfig == nil then
			tryConfig = tryBlock:getConfig(tile)
		end

		if tryBlock ~= nil and ((tryBlock:isVisible() and self:unlocked(tryBlock)) or state.rules.editor) then
			input.block = tryBlock
			tryBlock.lastConfig = tryConfig
			if tryBlock:isVisible() then
				self.currentCategory = input.block.category
			end
			tryBlock:onPicked(tile)
			return true
		end
	end
	return false
end

-- Where a directional key takes the selection from the block at j, of size: ten, left; eleven, right; twelve, up;
-- thirteen, down.
local function step(i: number, j: number, size: number): number
	if i == 10 then
		return (j - 1 + size) % size
	elseif i == 11 then
		return (j + 1) % size
	elseif i == 12 then
		j = if j > 3 then j - 4 else size - size % 4 + j
		return j - (if j < size then 0 else 4)
	elseif i == 13 then
		return if j < size - 4 then j + 4 else j % 4
	end
	return j
end

function PlacementFragment.gridUpdate(self: PlacementFragment, input: any): boolean
	self.scrollPositions:put(self.currentCategory, self.blockPane:getScrollY())

	if self:updatePick(input) then
		return true
	end

	if Vars.ui.chatfrag:shown() or Vars.ui.consolefrag:shown() or Core.scene:hasKeyboard() then
		return false
	end

	for at, key in self.blockSelect do
		if Core.input:keyTap(key) then
			-- Java's index, which the last number of a combo moves
			local i = at - 1
			if i > 9 then --select block directionally
				local blocks = self:getUnlockedByCategory(self.currentCategory)
				local currentBlock = self:getSelectedBlock(self.currentCategory)
				for j = 0, blocks.size - 1 do
					if blocks:get(j) == currentBlock then
						input.block = blocks:get(step(i, j, blocks.size))
						self.selectedBlocks:put(self.currentCategory, input.block)
						break
					end
				end
			elseif self.blockSelectEnd or Time.timeSinceMillis(self.blockSelectSeqMillis) > 400 then --1st number of combo, select category
				--select only visible categories
				local category = Category.all[i + 1]
				if not self:getUnlockedByCategory(category):isEmpty() then
					self.currentCategory = category
					if input.block ~= nil then
						input.block = self:getSelectedBlock(self.currentCategory)
					end
					self.blockSelectEnd = false
					self.blockSelectSeq = 0
					self.blockSelectSeqMillis = Time.millis()
				end
			else --select block
				if self.blockSelectSeq == 0 then --2nd number of combo
					self.blockSelectSeq = i + 1
				else --3rd number of combo
					--entering "X,1,0" selects the same block as "X,0"
					i += (self.blockSelectSeq - (if i ~= 9 then 0 else 1)) * 10
					self.blockSelectEnd = true
				end
				local blocks = self:getByCategory(self.currentCategory)
				if i >= blocks.size or not self:unlocked(blocks:get(i)) then
					return true
				end
				input.block = blocks:get(i)
				self.selectedBlocks:put(self.currentCategory, input.block)
				self.blockSelectSeqMillis = Time.millis()
			end
			return true
		end
	end

	if Core.input:keyTap(Binding.categoryPrev) then
		local i = 0
		repeat
			self.currentCategory = self.currentCategory:prev()
			i += 1
		until not (self.categoryEmpty[self.currentCategory.ordinal + 1] and i < #self.categoryEmpty)
		input.block = self:getSelectedBlock(self.currentCategory)
		return true
	end

	if Core.input:keyTap(Binding.categoryNext) then
		local i = 0
		repeat
			self.currentCategory = self.currentCategory:next()
			i += 1
		until not (self.categoryEmpty[self.currentCategory.ordinal + 1] and i < #self.categoryEmpty)
		input.block = self:getSelectedBlock(self.currentCategory)
		return true
	end

	if Core.input:keyTap(Binding.blockInfo) then
		local unit = self:hovered()
		if EntityProcess.is(unit, "UnitComp") and unit.type:unlockedNow() then
			Vars.ui.content:show(unit.type)
		else
			local build = Vars.world:buildWorld(Core.input:mouseWorld().x, Core.input:mouseWorld().y)
			local hovering = if build == nil
				then nil
				elseif Obj.instanceOf(build, ConstructBlock.ConstructBuild) then build.current
				else build.block
			local displayBlock = self.menuHoverBlock or input.block or hovering
			if displayBlock ~= nil and displayBlock:unlockedNow() then
				Vars.ui.content:show(displayBlock)
				Events.fire(EventType.BlockInfoEvent.new())
			end
		end
	end

	return false
end

-- The table with the hovered or picked thing, whenever that changes.
local function updateTop(self: PlacementFragment, topTable: any)
	local player, state = Vars.player, Vars.state

	--find current hovered thing
	local hovered = self.hoverField
	local displayBlock = self.menuHoverBlock or Vars.control.input.block
	local displayState = displayBlock or hovered
	local isHovered = displayBlock == nil --use hovered thing if displayblock is null

	--don't refresh unnecessarily
	--refresh only when the hover state changes, or the displayed block changes
	if self.wasHovered == isHovered and self.lastDisplayState == displayState and self.lastTeam == player.team then
		return
	end

	topTable:clear()
	topTable:top():left():margin(5)

	self.lastDisplayState = displayState
	self.wasHovered = isHovered
	self.lastTeam = player.team

	--show details of selected block, with costs
	if displayBlock ~= nil then
		topTable
			:tableCons(function(header: any)
				local keyCombo = ""
				if not Vars.mobile then
					local blocks = self:getByCategory(self.currentCategory)
					for i = 0, blocks.size - 1 do
						local tens = (i + 1) // 10
						if blocks:get(i) == displayBlock and tens - 1 < #self.blockSelect then
							local function key(n: number): string
								return self.blockSelect[n + 1].value.key:toString()
							end
							keyCombo = Core.bundle:format(
								"placement.blockselectkeys",
								{ key(self.currentCategory.ordinal) }
							) .. (if i < 10 then "" else key(tens - 1) .. ",") .. key(i % 10) .. "]"
							break
						end
					end
				end
				header:left()
				header:add(Image.new(displayBlock.uiIcon)):scaling(Scaling.fit):size(8 * 4)
				header
					:labelWrap(function(): string
						return if not self:unlocked(displayBlock)
							then Core.bundle:get("block.unknown")
							else displayBlock.localizedName .. keyCombo
					end)
					:left()
					:width(190)
					:padLeft(5)
				header:add():growX()
				if self:unlocked(displayBlock) then
					header
						:button("?", Styles.flatBordert, function()
							Vars.ui.content:show(displayBlock)
							Events.fire(EventType.BlockInfoEvent.new())
						end)
						:size(8 * 5)
						:padTop(-5)
						:padRight(-5)
						:right()
						:grow()
						:name("blockinfo")
				end
			end)
			:growX()
			:left()
		topTable:row()
		--add requirement table
		topTable
			:tableCons(function(req: any)
				req:top():left()

				for _, stack in displayBlock.requirements do
					req
						:tableCons(function(line: any)
							line:left()
							line:image(stack.item.uiIcon):size(8 * 2)
							line:add(stack.item.localizedName)
								:maxWidth(140)
								:fillX()
								:color(Color.lightGray)
								:padLeft(2)
								:left()
								:get()
								:setEllipsisBool(true)
							line
								:label(function(): string
									local core = player:core()
									local stackamount =
										Num.roundLong(f32(stack.amount * state.rules.buildCostMultiplier))
									if core == nil or state.rules:isInfiniteResources(player.team) then
										return `*/{stackamount}`
									end

									local amount = core.items:get(stack.item)
									local color = if amount < stackamount / 2
										then "[scarlet]"
										elseif amount < stackamount then "[accent]"
										else "[white]"

									return `{color}{UI.formatAmount(amount)}[white]/{stackamount}`
								end)
								:padLeft(5)
								:wrap(true) --TODO: in practice wrapping does nothing and items will go offscreen, is this fine?
						end)
						:left()
					req:row()
				end
			end)
			:growX()
			:left()
			:margin(3)

		topTable:row()
		topTable
			:collapserCons(function(b: any)
				b:left()
				b:marginTop(2)
				b:image(Icon.cancel):padRight(2):color(Color.scarlet)
				b:label(function(): string
					return self:getUnplaceableReason(displayBlock) or ""
				end)
					:width(190)
					:wrap()
			end, function(): boolean
				return self:getUnplaceableReason(displayBlock) ~= nil
			end)
			:left()
	elseif hovered ~= nil then
		--show hovered item, whatever that may be
		hovered:display(topTable)
	end
end

-- commandTable's units, commands and stances.
local function buildCommands(self: PlacementFragment, u: any)
	local content = Vars.content
	local activeCommands = Bits.new(content:unitCommands().size)
	local activeStances = Bits.new(content:unitStances().size)

	local availableCommands = Bits.new(content:unitCommands().size)
	local availableStances = Bits.new(content:unitStances().size)
	local activeTypes, prevActiveTypes = Bits.new(content:units().size), Bits.new(content:units().size)

	u:left()
	local usedCommands = Bits.new(content:unitCommands().size)
	local commands = Seq.new()

	local usedStances = Bits.new(content:unitStances().size)
	local stances = Seq.new()
	local stancesOut = Seq.new()

	-- By the type's id, from 1.
	local counts: { number } = {}

	local function setCommand(units: any, command: any)
		InputHandler.setUnitCommandChunked(
			units:mapInt(function(un: any): number
				return un.id
			end, function(un: any): boolean
				return un.type:allowCommand(un, command)
			end),
			command
		)
	end
	local function setStance(units: any, stance: any)
		InputHandler.setUnitStanceChunked(
			units:mapInt(function(un: any): number
				return un.id
			end, function(un: any): boolean
				return un.type:allowStance(un, stance)
			end),
			stance,
			not activeStances:get(stance.id)
		)
	end

	local function clearCounts()
		for i = 1, content:units().size do
			counts[i] = 0
		end
	end

	self.rebuildCommand = function()
		u:clearChildren()
		local units = Vars.control.input.selectedUnits
		if units.size > 0 then
			usedCommands:clear()
			usedStances:clear()
			commands:clear()
			stances:clear()
			clearCounts()

			for _, unit in units do
				counts[unit.type.id + 1] += 1

				stancesOut:clear()
				unit.type:getUnitStances(unit, stancesOut)

				for _, stance in stancesOut do
					if not usedStances:get(stance.id) then
						stances:add(stance)
						usedStances:set(stance.id)
					end
				end
			end

			local unitlist = u:table():growX():left():get()
			unitlist:left()

			local col = 0
			for i = 1, #counts do
				if counts[i] > 0 then
					local type_ = content:unit(i - 1)
					unitlist:add(StatValues.stack(type_, counts[i])):pad(4):with(function(b: any)
						b:clearListeners()
						b:addListener(Tooltips.getInstance():create(type_.localizedName, false))

						local amountLabel = b:find("stack amount")
						if amountLabel ~= nil then
							amountLabel:setTextProv(function(): string
								return tostring(counts[i])
							end)
						end

						local listener = ClickListener.new()

						--left click -> select
						b:clicked(KeyCode.mouseLeft, function()
							Vars.control.input.selectedUnits:removeAll(function(unit: any): boolean
								return unit.type ~= type_
							end)
							Events.fire(EventType.Trigger.unitCommandChange)
						end)
						--right click -> remove
						b:clicked(KeyCode.mouseRight, function()
							Vars.control.input.selectedUnits:removeAll(function(unit: any): boolean
								return unit.type == type_
							end)
							Events.fire(EventType.Trigger.unitCommandChange)
						end)

						b:addListener(listener)
						b:addListener(HandCursorListener.new())
						--gray on hover
						b:update(function()
							b:getChildren()
								:first()
								:getChildren()
								:first()
								:setColor(if listener:isOver() then Color.lightGray else Color.white)
						end)
					end)

					col += 1
					if col % 7 == 0 then
						unitlist:row()
					end

					for _, command in type_.commands do
						if not usedCommands:get(command.id) then
							commands:add(command)
							usedCommands:set(command.id)
						end
					end
				end
			end

			--list commands
			if commands.size > 1 then
				u:row()

				u:tableCons(function(coms: any)
					coms:left()
					local scol = 0
					for _, command in commands do
						coms:button(Icon.icons:get(command.icon, Icon.cancel), Styles.clearNoneTogglei, function()
							setCommand(units, command)
						end)
							:checkedBoolf(function(): boolean
								return activeCommands:get(command.id)
							end)
							:size(50)
							:tooltip(command:localized(), true)

						scol += 1
						if scol % 6 == 0 then
							coms:row()
						end
					end
				end)
					:fillX()
					:padTop(4)
					:left()
			end

			--list stances
			if stances.size > 1 then
				u:row()

				if commands.size > 1 then
					u:add(Image.new(Tex.whiteui)):height(3):color(Pal.gray):pad(7):growX():row()
				end

				u:tableCons(function(coms: any)
					coms:left()
					local scol = 0
					for _, stance in stances do
						coms:button(stance:getIcon(), Styles.clearNoneTogglei, function()
							setStance(units, stance)
						end)
							:checkedBoolf(function(): boolean
								return activeStances:get(stance.id)
							end)
							:size(50)
							:tooltip(stance:localized(), true)

						scol += 1
						if scol % 6 == 0 then
							coms:row()
						end
					end
				end)
					:fillX()
					:padTop(4)
					:left()
			end
		else
			u:add(Core.bundle:get("commandmode.nounits"))
				:color(Color.lightGray)
				:growX()
				:center()
				:labelAlign(Align.center)
				:pad(6)
		end
	end

	u:update(function()
		activeCommands:clear()
		activeStances:clear()
		availableCommands:clear()
		availableStances:clear()
		activeTypes:clear()

		clearCounts()

		--find the command that all units have, or null if they do not share one
		for _, unit in Vars.control.input.selectedUnits do
			local cmd = unit.controller
			if Obj.instanceOf(cmd, CommandAI) then
				activeCommands:set(cmd.commandField.id)
				activeStances:setBits(cmd.stances)
			end

			counts[unit.type.id + 1] += 1

			activeTypes:set(unit.type.id)

			stancesOut:clear()
			unit.type:getUnitStances(unit, stancesOut)

			for _, stance in stancesOut do
				availableStances:set(stance.id)
			end

			for _, command in unit.type.commands do
				availableCommands:set(command.id)
			end
		end

		if
			not usedCommands:equals(availableCommands)
			or not usedStances:equals(availableStances)
			or not prevActiveTypes:equals(activeTypes)
		then
			self.rebuildCommand()
			prevActiveTypes:setBits(activeTypes)
		end

		--not a huge fan of running input logic here, but it's convenient as the stance arrays are all here...
		for _, stance in stances do
			--first stance must always be the stop stance
			if stance.keybind ~= nil and Core.input:keyTap(stance.keybind) then
				setStance(Vars.control.input.selectedUnits, stance)
			end
		end

		for _, command in commands do
			--first stance must always be the stop stance
			if command.keybind ~= nil and Core.input:keyTap(command.keybind) then
				setCommand(Vars.control.input.selectedUnits, command)
			end
		end
	end)
	self.rebuildCommand()
end

function PlacementFragment.build(self: PlacementFragment, parent: any)
	parent:fill(function(full: any)
		self.toggler = full
		full:bottom():right():visible(function(): boolean
			return Vars.ui.hudfrag:shown()
		end)

		full:tableCons(function(frame: any)
			--rebuilds the category table with the correct recipes
			local function rebuildCategory()
				local blockTable = self.blockTable
				blockTable:clear()
				blockTable:top():margin(5)

				local index = 0

				local group = ButtonGroup.new()
				group:setMinCheckCount(0)

				for _, block in self:getUnlockedByCategory(self.currentCategory) do
					if not self:unlocked(block) then
						continue
					end
					if index % rowWidth == 0 then
						blockTable:row()
					end
					index += 1

					local button = blockTable
						:button(TextureRegionDrawable.new(block.uiIcon), Styles.selecti, function()
							if self:unlocked(block) then
								if
									(Core.input:keyDown(KeyCode.shiftLeft) or Core.input:keyDown(KeyCode.controlLeft))
									and Fonts.getUnicode(block.name) ~= 0
								then
									Core.app:setClipboardText(utf8.char(Fonts.getUnicode(block.name)))
									Vars.ui:showInfoFade("@copied")
								else
									local input = Vars.control.input
									input.block = if input.block == block then nil else block
									self.selectedBlocks:put(self.currentCategory, input.block)
								end
							end
						end)
						:size(46)
						:group(group)
						:name("block-" .. block.name)
						:get()
					button:resizeImage(Vars.iconMed)

					button:update(function() --color unplacable things gray
						local player, rules = Vars.player, Vars.state.rules
						local core = player:core()
						local color = if (
								rules:isInfiniteResources(player.team)
								or (
									core ~= nil
									and (
										core.items:has(block.requirements, rules.buildCostMultiplier)
										or rules.infiniteResources
									)
								)
							) and player:isBuilder()
							then Color.white
							else Color.gray
						button:forEach(function(elem: any)
							elem:setColor(color)
						end)
						button:setChecked(Vars.control.input.block == block)

						if not block:isPlaceable() then
							button:forEach(function(elem: any)
								elem:setColor(Color.darkGray)
							end)
						end
					end)

					button:hovered(function()
						self.menuHoverBlock = block
					end)
					button:exited(function()
						if self.menuHoverBlock == block then
							self.menuHoverBlock = nil
						end
					end)
				end
				--add missing elements to even out table size
				if index < 4 then
					for _ = 1, 4 - index do
						blockTable:add():size(46)
					end
				end
				blockTable:act(0)
				self.blockPane:setScrollYForce(self.scrollPositions:get(self.currentCategory, 0))
				Core.app:post(function()
					self.blockPane:setScrollYForce(self.scrollPositions:get(self.currentCategory, 0))
					self.blockPane:act(0)
					self.blockPane:layout()
				end)
			end

			--top table with hover info
			frame
				:table(Tex.buttonEdge2, function(top: any)
					self.topTable = top
					top:add(Table.new()):growX():update(function(topTable: any)
						updateTop(self, topTable)
					end)
				end)
				:colspan(3)
				:fillX()
				:visibleBoolp(function(): boolean
					return self:hasInfoBox()
				end)
				:touchable(Touchable.enabled)
				:row()

			frame:image():color(Pal.gray):colspan(3):height(4):growX():row()

			self.blockCatTable = Table.new()
			self.commandTable = Table.new(Tex.pane2)
			self.mainStack = Stack.new()
			local blockCatTable, commandTable, mainStack = self.blockCatTable, self.commandTable, self.mainStack

			mainStack:update(function()
				local commandMode = Vars.control.input.commandMode
				if commandMode ~= self.wasCommandMode then
					mainStack:clearChildren()
					mainStack:addChild(if commandMode then commandTable else blockCatTable)

					--hacky, but forces command table to be same width as blocks
					if commandMode then
						commandTable:getCells():peek():width(f32(blockCatTable:getWidth() / Scl.scl(1)))
					end

					self.wasCommandMode = commandMode
				end
			end)

			frame:add(mainStack):colspan(3):fill()

			frame:row()

			--for better inset visuals at the bottom
			frame
				:rect(function(x: number, y: number, w: number, _h: number)
					if Core.scene.marginBottom > 0 then
						Tex.paneLeft:draw(x, 0, w, y)
					end
				end)
				:colspan(3)
				:fillX()
				:row()

			--commandTable: commanded units
			commandTable.touchableField = Touchable.enabled
			commandTable:add(Core.bundle:get("commandmode.name")):fill():center():labelAlign(Align.center):row()
			commandTable:image():color(Pal.accent):growX():pad(20):padTop(0):padBottom(4):row()
			commandTable
				:tableCons(function(u: any)
					buildCommands(self, u)
				end)
				:grow()

			--blockCatTable: all blocks | all categories
			blockCatTable
				:table(Tex.pane2, function(blocksSelect: any)
					blocksSelect:margin(4):marginTop(0)
					self.blockPane = blocksSelect
						:paneCons(function(blocks: any)
							self.blockTable = blocks
						end)
						:height(194)
						:update(function(pane: any)
							if pane:hasScroll() then
								local result = Core.scene:getHoverElement()
								if result == nil or not result:isDescendantOf(pane) then
									Core.scene:setScrollFocus(nil)
								end
							end
						end)
						:grow()
						:get()
					self.blockPane:setStyle(Styles.smallPane)
					blocksSelect:row()
					blocksSelect
						:tableCons(function(t: any)
							t:image():color(Pal.gray):height(4):colspan(4):growX()
							t:row()
							Vars.control.input:buildPlacementUI(t)
						end)
						:name("inputTable")
						:growX()
				end)
				:growX()
				:fillY()
				:bottom()
				:touchable(Touchable.enabled)
			blockCatTable
				:tableCons(function(categories: any)
					categories:bottom()
					local shade: any = Image.new(Styles.black6)
					function shade.draw(e: any)
						if e.height <= Scl.scl(3) then
							return
						end
						e:getDrawable():draw(e.x, e.y, e.width, f32(e.height - Scl.scl(3)))
					end
					categories:add(shade):colspan(2):growX():growY():padTop(-3):row()
					categories:defaults():size(50)

					local group = ButtonGroup.new()

					--update category empty values
					for _, cat in Category.all do
						self.categoryEmpty[cat.ordinal + 1] = self:getUnlockedByCategory(cat):isEmpty()
					end

					local needsAssign = self.categoryEmpty[self.currentCategory.ordinal + 1]

					local f = 0
					for _, cat in self:getCategories() do
						if f % 2 == 0 then
							categories:row()
						end
						f += 1

						if self.categoryEmpty[cat.ordinal + 1] then
							categories:image(Styles.black6)
							continue
						end

						if needsAssign then
							self.currentCategory = cat
							needsAssign = false
						end

						categories
							:button(Vars.ui:getIcon(cat.name), Styles.clearTogglei, function()
								self.currentCategory = cat
								if Vars.control.input.block ~= nil then
									Vars.control.input.block = self:getSelectedBlock(self.currentCategory)
								end
								rebuildCategory()
							end)
							:group(group)
							:update(function(i: any)
								i:setChecked(self.currentCategory == cat)
							end)
							:name("category-" .. cat.name)
					end
				end)
				:fillY()
				:bottom()
				:touchable(Touchable.enabled)

			mainStack:add(blockCatTable)

			rebuildCategory()
			frame:update(function()
				local input = Vars.control.input
				if not input.commandMode and self:gridUpdate(input) then
					rebuildCategory()
				end
			end)
		end)
	end)
end

function PlacementFragment.getUnplaceableReason(_self: PlacementFragment, block: any): string?
	local player, state = Vars.player, Vars.state
	if block == nil then
		return nil
	end
	if not player:isBuilder() then
		return "@unit.nobuild"
	end
	if state:isEditor() then --always placeable in editor as long as there's a builder
		return nil
	end
	if not block:supportsEnv(state.rules.env) then
		return "@unsupported.environment"
	end
	if block:isBanned() then
		return "@banned"
	end
	if block:isOverPlacementLimit(player.team) then
		return Core.bundle:format("block.limit", { state.rules.blockLimits:get(block) })
	end
	return nil
end

function PlacementFragment.getCategories(self: PlacementFragment): any
	return self.returnCatArray:clear():addAll(Category.all):sort(function(c1: any, c2: any): number
		return compareBool(self.categoryEmpty[c1.ordinal + 1], self.categoryEmpty[c2.ordinal + 1])
	end)
end

function PlacementFragment.getByCategory(self: PlacementFragment, cat: any): any
	return self.returnArray:selectFrom(Vars.content:blocks(), function(block: any): boolean
		return block.category == cat and block:isVisible() and block:environmentBuildable()
	end)
end

function PlacementFragment.getUnlockedByCategory(self: PlacementFragment, cat: any): any
	return self.returnArray2
		:selectFrom(Vars.content:blocks(), function(block: any): boolean
			return block.category == cat and block:isVisible() and self:unlocked(block)
		end)
		:sort(function(b1: any, b2: any): number
			return compareBool(not b1:isPlaceable(), not b2:isPlaceable())
		end)
end

function PlacementFragment.getSelectedBlock(self: PlacementFragment, cat: any): any
	return self.selectedBlocks:getProv(cat, function(): any
		return self:getByCategory(cat):find(function(block: any): boolean
			return self:unlocked(block)
		end)
	end)
end

function PlacementFragment.unlocked(_self: PlacementFragment, block: any): boolean
	return block:unlockedNowHost()
		and block.placeablePlayer
		and block:environmentBuildable()
		and block:supportsEnv(Vars.state.rules.env)
end

function PlacementFragment.hasInfoBox(self: PlacementFragment): boolean
	self.hoverField = self:hovered()
	return Vars.control.input.block ~= nil or self.menuHoverBlock ~= nil or self.hoverField ~= nil
end

-- Returns the thing being hovered over.
function PlacementFragment.hovered(self: PlacementFragment): any
	local input, player = Core.input, Vars.player
	local v = self.topTable:stageToLocalCoordinates(input:mouse())

	--if the mouse intersects the table or the UI has the mouse, no hovering can occur
	if Core.scene:hasMouse(input:mouseX(), input:mouseY()) or self.topTable:hit(v.x, v.y, false) ~= nil then
		return nil
	end

	--check for a unit
	local unit = Units.closestOverlap(
		player.team,
		input:mouseWorldX(),
		input:mouseWorldY(),
		5,
		function(u: any): boolean
			return not u:isLocal() and u:displayable()
		end
	)
	--if cursor has a unit, display it
	if unit ~= nil then
		return unit
	end

	--check tile being hovered over
	local hoverTile = Vars.world:tileWorld(input:mouseWorld().x, input:mouseWorld().y)
	if hoverTile ~= nil and hoverTile:inMapArea() then
		--if the tile has a building, display it
		local build = hoverTile.build
		if build ~= nil and build:displayable() and not build:inFogTo(player.team) and build:inMapArea() then
			self.nextFlowBuild = build
			return build
		end

		--if the tile has a drop, display the drop
		if hoverTile:displayable() then
			return hoverTile
		end
	end

	return nil
end

return PlacementFragment
