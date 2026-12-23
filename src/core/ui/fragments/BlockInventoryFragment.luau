--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/fragments/BlockInventoryFragment.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field build is buildField.

-- The items of a building the player tapped, to take from.
--
-- The translation:
--   - The field build shares its name with a method, so it is buildField (CLAUDE.md, rule 3).
local Actions = require("../../arc/scene/actions/Actions")
local Align = require("../../arc/util/Align")
local Call = require("../../gen/Call")
local ClickListener = require("../../arc/scene/event/ClickListener")
local Core = require("../../arc/Core")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType")
local HandCursorListener = require("../../arc/scene/event/HandCursorListener")
local Image = require("../../arc/scene/ui/Image")
local Interp = require("../../arc/math/Interp")
local IntSet = require("../../arc/struct/IntSet")
local Num = require("../../java/Num")
local Stack = require("../../arc/scene/ui/layout/Stack")
local Table = require("../../arc/scene/ui/layout/Table")
local Tex = require("../../gen/Tex")
local Time = require("../../arc/util/Time")
local Touchable = require("../../arc/scene/event/Touchable")
local UI = require("../../core/UI")
local Vars = require("../../Vars")

local f32 = Num.f32

local holdWithdraw = 20
local holdShrink = 120

local BlockInventoryFragment = {}
BlockInventoryFragment.__index = BlockInventoryFragment

export type BlockInventoryFragment = any

function BlockInventoryFragment.new(): BlockInventoryFragment
	local self: any = setmetatable({}, BlockInventoryFragment)
	self.table = Table.new()
	self.buildField = nil
	self.holdTime = 0
	self.emptyTime = 0
	self.holding, self.held = false, false
	self.shrinkHoldTimes = table.create(Vars.content:items().size, 0)
	self.lastItem = nil

	Events.on(EventType.WorldLoadEvent, function()
		self:hide()
	end)
	return self
end

function BlockInventoryFragment.build(self: BlockInventoryFragment, parent: any)
	self.table.name = "inventory"
	self.table:setTransform(true)
	parent:setTransform(true)
	parent:addChild(self.table)
end

function BlockInventoryFragment.showFor(self: BlockInventoryFragment, t: any)
	if self.buildField == t then
		self:hide()
		return
	end
	self.buildField = t
	Call.requestBlockSnapshot(t:pos())
	local build = self.buildField
	if build == nil or not build.block:isAccessible() or build.items == nil or build.items:total() == 0 then
		return
	end
	self:rebuild(true)
end

function BlockInventoryFragment.hide(self: BlockInventoryFragment)
	local shown = self.table
	if shown == nil then
		return
	end

	shown:actions({
		Actions.scaleTo(0, 1, f32(0.06), Interp.pow3Out),
		Actions.run(function()
			shown:clearChildren()
			shown:clearListeners()
			shown:update(nil)
		end),
		Actions.visible(false),
	})
	shown.touchableField = Touchable.disabled
	self.buildField = nil
end

function BlockInventoryFragment.takeItem(self: BlockInventoryFragment, requested: number)
	local build, player = self.buildField, Vars.player
	if not build:canWithdraw() then
		return
	end

	-- take everything
	local amount = math.min(requested, player.unit:maxAccepted(self.lastItem))

	if amount > 0 then
		Call.requestItem(player, build, self.lastItem, amount)
		self.holding = false
		self.holdTime = 0
		self.held = true

		if Vars.net:client() then
			Events.fire(EventType.WithdrawEvent.new(build, player, self.lastItem, amount))
		end
	end
end

function BlockInventoryFragment.rebuild(self: BlockInventoryFragment, actions: boolean)
	local shown, content = self.table, Vars.content
	local container = IntSet.new()

	for i = 1, #self.shrinkHoldTimes do
		self.shrinkHoldTimes[i] = 0
	end
	self.emptyTime = 0
	self.holdTime = 0

	shown:clearChildren()
	shown:clearActions()
	shown:background(Tex.inventory)
	shown.touchableField = Touchable.enabled
	shown:update(function()
		local build = self.buildField
		if
			Vars.state:isMenu()
			or build == nil
			or not build:isValid()
			or not build.block:isAccessible()
			or self.emptyTime >= holdShrink
		then
			self:hide()
		else
			if build.items:total() == 0 then
				self.emptyTime = f32(self.emptyTime + Time.delta)
			else
				self.emptyTime = 0
			end

			if self.holding and self.lastItem ~= nil then
				self.holdTime = f32(self.holdTime + Time.delta)
				if self.holdTime >= holdWithdraw then
					self.holdTime = 0

					-- take one when held
					self:takeItem(1)
				end
			end

			self:updateTablePosition()
			if build.block.hasItems then
				local dirty = false
				local count = content:items().size
				if #self.shrinkHoldTimes ~= count then
					self.shrinkHoldTimes = table.create(count, 0)
				end

				for i = 0, count - 1 do
					local has = build.items:has(content:item(i))
					local had = container:contains(i)
					if has then
						self.shrinkHoldTimes[i + 1] = 0
						dirty = dirty or not had
					elseif had then
						self.shrinkHoldTimes[i + 1] = f32(self.shrinkHoldTimes[i + 1] + Time.delta)
						dirty = dirty or self.shrinkHoldTimes[i + 1] >= holdShrink
					end
				end
				if dirty then
					self:rebuild(false)
				end
			end

			if shown:getChildren():isEmpty() then
				self:hide()
			end
		end
	end)

	local cols = 3
	local row = 0

	shown:margin(4)
	shown:defaults():size(8 * 5):pad(4)

	if self.buildField.block.hasItems then
		for i = 0, content:items().size - 1 do
			local item = content:item(i)
			if not self.buildField.items:has(item) then
				continue
			end

			container:add(i)

			local function canPick(): boolean
				local player = Vars.player
				return not player:dead()
					and player.unit:acceptsItem(item)
					and not Vars.state:isPaused()
					and player:within(self.buildField, Vars.itemTransferRange)
			end

			local l = HandCursorListener.new()
			l.enabled = canPick

			local image = self:itemImage(item.uiIcon, function(): string
				local build = self.buildField
				if build == nil or not build:isValid() then
					return ""
				end
				return self:round(build.items:get(item))
			end)
			image:addListener(l)

			local function validClick(): boolean
				local build = self.buildField
				return not (
					not canPick()
					or build == nil
					or not build:isValid()
					or build.items == nil
					or not build.items:has(item)
				)
			end

			local click = ClickListener.new()
			function click.touchDown(this: any, event: any, x: number, y: number, pointer: number, button: any): boolean
				self.held = false
				if validClick() then
					self.lastItem = item
					self.holding = true
				end

				return ClickListener.touchDown(this, event, x, y, pointer, button)
			end
			function click.clicked(_this: any, _event: any, _x: number, _y: number)
				if not validClick() or self.held then
					return
				end

				-- take all
				self.lastItem = item
				self:takeItem(self.buildField.items:get(item))
			end
			function click.touchUp(this: any, event: any, x: number, y: number, pointer: number, button: any)
				ClickListener.touchUp(this, event, x, y, pointer, button)

				self.holding = false
				self.lastItem = nil
			end
			image:addListener(click)
			shown:add(image)

			if row % cols == cols - 1 then
				shown:row()
			end
			row += 1
		end
	end

	if row == 0 then
		shown:setSize(0, 0)
	end

	self:updateTablePosition()

	shown.visibleField = true

	if actions then
		shown:setScale(0, 1)
		shown:actions({ Actions.scaleTo(1, 1, f32(0.07), Interp.pow3Out) })
	else
		shown:setScale(1, 1)
	end
end

function BlockInventoryFragment.round(_self: BlockInventoryFragment, f: number): string
	f = f32(Num.toInt(f))
	if f >= 1000000 then
		return `{Num.toInt(f32(f / 1000000))}[gray]{UI.millions or "null"}`
	elseif f >= 1000 then
		return `{Num.toInt(f32(f / 1000))}{UI.thousands or "null"}`
	else
		return tostring(Num.toInt(f))
	end
end

function BlockInventoryFragment.updateTablePosition(self: BlockInventoryFragment)
	local build, shown = self.buildField, self.table
	local half = f32(build.block.size * Vars.tilesize / 2)
	local v = Core.input:mouseScreen(f32(build.x + half), f32(build.y + half))
	shown:pack()
	shown:setPosition(
		f32(v.x - Core.scene.marginLeft),
		f32(v.y - Core.scene.marginBottom),
		if build.block.diagonalConfigInventory then Align.bottomLeft else Align.topLeft
	)
end

function BlockInventoryFragment.itemImage(_self: BlockInventoryFragment, region: any, text: () -> string): any
	local stack = Stack.new()

	local t = Table.new():left():bottom()
	t:label(text)

	stack:add(Image.new(region))
	stack:add(t)
	return stack
end

return BlockInventoryFragment
