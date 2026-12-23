--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/LoadoutDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show with stacks is showStacks.

-- Asks how much of each item to have.
--
-- Java's show(int, Seq, Boolf, Runnable, Runnable, Runnable), and the one with an ItemSeq after the int, are
-- showStacks(capacity, [total,] stacks, validator, reseter, updater, hider), since Dialog's show takes a Scene.
local BaseDialog = require("./BaseDialog")
local Class = require("../../java/Class")
local Core = require("../../arc/Core") :: any
local Icon = require("../../gen/Icon")
local ItemStack = require("../../type/ItemStack")
local KeyCode = require("../../arc/input/KeyCode")
local Num = require("../../java/Num")
local Seq = require("../../arc/struct/Seq")
local Strings = require("../../arc/util/Strings")
local Structs = require("../../arc/util/Structs")
local Styles = require("../Styles")
local Tex = require("../../gen/Tex")
local Vars = require("../../Vars") :: any

local int32 = Num.int32

local LoadoutDialog: any = setmetatable({}, BaseDialog)
LoadoutDialog.__index = LoadoutDialog
LoadoutDialog.__newindex = (BaseDialog :: any).__newindex

export type LoadoutDialog = any

local function step(amount: number): number
	if amount < 1000 then
		return 100
	elseif amount < 2000 then
		return 200
	elseif amount < 5000 then
		return 500
	else
		return 1000
	end
end

-- Copies the stacks it's given, and adds one of none for each item that has none.
local function reseed(self: any)
	self.stacks = self.originalStacks:map(function(stack: any): any
		return stack:copy()
	end)
	self.stacks:addAll(Vars.content
		:items()
		:select(function(i: any): boolean
			return self.validator(i)
				and not i:isHidden()
				and not self.stacks:containsBoolf(function(stack: any): boolean
					return stack.item == i
				end)
		end)
		:map(function(i: any): any
			return ItemStack.new(i, 0)
		end))
	self.stacks:sort(Structs.comparingInt(function(s: any): number
		return s.item.id
	end))
end

function LoadoutDialog.construct(self: any)
	BaseDialog.construct(self, "@configure")
	self.hider = nil
	self.resetter = nil
	self.updater = nil
	self.stacks = Seq.new()
	self.originalStacks = Seq.new()
	self.validator = function(_i: any): boolean
		return true
	end
	self.items = nil
	self.capacity = 0
	self.total = nil

	self:setFillParent(true)

	local function hide()
		self:hide()
	end

	self:keyDown(function(key: any)
		if key == KeyCode.escape or key == KeyCode.back then
			Core.app:post(hide)
		end
	end)

	self.cont
		:paneCons(function(t: any)
			self.items = t:margin(10)
		end)
		:left()

	self:shown(function()
		self:setup()
	end)
	self:hidden(function()
		self.originalStacks:selectFrom(self.stacks, function(s: any): boolean
			return s.amount > 0
		end)
		self.updater()
		if self.hider ~= nil then
			self.hider()
		end
	end)

	self.buttons:button("@back", Icon.left, hide):size(210, 64)

	self.buttons
		:button("@max", Icon.export, function()
			self:maxItems()
		end)
		:size(210, 64)

	self.buttons
		:button("@settings.reset", Icon.refresh, function()
			self.resetter()
			reseed(self)
			self.updater()
			self:setup()
		end)
		:size(210, 64)
end

function LoadoutDialog.new(): LoadoutDialog
	local self = setmetatable({}, LoadoutDialog)
	LoadoutDialog.construct(self)
	return self
end

function LoadoutDialog.maxItems(self: LoadoutDialog)
	for _, stack in self.stacks do
		stack.amount = if self.total == nil
			then self.capacity
			else math.max(math.min(self.capacity, self.total:get(stack.item)), 0)
	end
end

function LoadoutDialog.showStacks(self: LoadoutDialog, capacity: number, ...: any)
	local total, stacks, validator, reseter, updater, hider = nil :: any, ...
	if select("#", ...) == 6 then
		total, stacks, validator, reseter, updater, hider = ...
	end
	self.originalStacks = stacks
	self.validator = validator
	self.resetter = reseter
	self.updater = updater
	self.capacity = capacity
	self.total = total
	self.hider = hider
	reseed(self)
	self:show()
end

function LoadoutDialog.setup(self: LoadoutDialog)
	local items = self.items
	items:clearChildren()
	items:left()
	local bsize = 40

	local i = 0

	for _, stack in self.stacks do
		items
			:table(Tex.pane, function(t: any)
				t:margin(4):marginRight(8):left()
				t:button("-", Styles.flatt, function()
					stack.amount = math.max(stack.amount - step(stack.amount), 0)
					self.updater()
				end):size(bsize)

				t:button("+", Styles.flatt, function()
					stack.amount = math.min(int32(stack.amount + step(stack.amount)), self.capacity)
					self.updater()
				end):size(bsize)

				t:button(Icon.pencil, Styles.flati, function()
					Vars.ui:showTextInput(
						"@configure",
						stack.item.localizedName,
						10,
						tostring(stack.amount),
						true,
						function(str: string)
							if Strings.canParsePositiveInt(str) then
								local amount = Strings.parseInt(str)
								if amount >= 0 and amount <= self.capacity then
									stack.amount = amount
									self.updater()
									return
								end
							end
							Vars.ui:showInfo(Core.bundle:format("configure.invalid", { self.capacity }))
						end
					)
				end):size(bsize)

				t:image(stack.item.uiIcon):size(8 * 3):padRight(4):padLeft(4)
				t:label(function(): string
					return tostring(stack.amount)
				end)
					:left()
					:width(90)
			end)
			:pad(2)
			:left()
			:fillX()

		i += 1
		if i % 2 == 0 or (Vars.mobile and Core.graphics:isPortrait()) then
			items:row()
		end
	end
end

Class.define(LoadoutDialog, {
	name = "mindustry.ui.dialogs.LoadoutDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(LoadoutDialog) :: any
