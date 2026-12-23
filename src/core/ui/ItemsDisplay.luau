--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/ItemsDisplay.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- Displays a list of items, e.g. launched items.
local Actions = require("../arc/scene/actions/Actions")
local Class = require("../java/Class")
local Collapser = require("../arc/scene/ui/layout/Collapser")
local Color = require("../arc/graphics/Color")
local Icon = require("../gen/Icon")
local Interp = require("../arc/math/Interp")
local ItemSeq = require("../type/ItemSeq")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local Styles = require("./Styles")
local Table = require("../arc/scene/ui/layout/Table")
local Tex = require("../gen/Tex")
local UI = require("../core/UI")
local Vars = require("../Vars")

local ItemsDisplay: any = setmetatable({}, Table)
ItemsDisplay.__index = ItemsDisplay
ItemsDisplay.__newindex = (Table :: any).__newindex

export type ItemsDisplay = any

function ItemsDisplay.construct(self: any)
	Table.construct(self)
	self.collapsed = false
	self:rebuild(ItemSeq.new())
end

function ItemsDisplay.new(): ItemsDisplay
	local self = setmetatable({}, ItemsDisplay)
	ItemsDisplay.construct(self)
	return self
end

-- shine: which items' amounts flash, by the item's id: Java's shine[id] is shine[id + 1].
function ItemsDisplay.rebuild(self: ItemsDisplay, items: any, shine: { boolean }?)
	self:clear()
	self:top():left()
	self:margin(0)

	if items == nil then
		return
	end

	self:table(Tex.button, function(c)
		c:margin(10):marginLeft(12):marginTop(15)
		c:marginRight(12)
		c:left()

		local col = Collapser.new(function(base)
			base:paneCons(function(t)
				t:marginRight(30)
				t:left()
				for _, item in Vars.content:items() do
					if not items:has(item) then
						continue
					end

					local label = t:add(UI.formatAmount(items:get(item))):left():get()
					t:image(item.uiIcon):size(8 * 3):padLeft(4):padRight(4)
					t:add(item.localizedName):color(Color.lightGray):left()
					t:row()

					if shine ~= nil and shine[item.id + 1] then
						label:setColor(Pal.accent)
						label:actions({ Actions.color(Color.white, 0.75, Interp.fade) })
					end
				end
			end):scrollX(false)
		end, false):setDuration(Num.f32(0.3))

		col:setCollapsed(self.collapsed, false)

		c:button("@globalitems", Icon.downOpen, Styles.flatTogglet, function()
			col:toggle()
		end)
			:update(function(t)
				t:setChecked(col:isCollapsed())
				self.collapsed = col:isCollapsed()
				t:getChildren():get(1):setDrawable(if col:isCollapsed() then Icon.upOpen else Icon.downOpen)
			end)
			:padBottom(4)
			:left()
			:fillX()
			:margin(12)
			:minWidth(200)
		c:row()
		c:add(col)
	end)
end

Class.define(ItemsDisplay, {
	name = "mindustry.ui.ItemsDisplay",
	kind = "class",
	super = "arc.scene.ui.layout.Table",
	make = "0",
	opaque = true,
})

return table.freeze(ItemsDisplay) :: any
