--!strict
-- Rodustry: original file (GPL-3.0).
-- Tooltip.later: its container is made when it is first asked for, and is then what Tooltip.new makes with the tooltip.
local assert = require("../../../assert")
local scenes = require("../../../scenes")
local Element = require("../../../../src/core/arc/scene/Element") :: any
local InputListener = require("../../../../src/core/arc/scene/event/InputListener") :: any
local Obj = require("../../../../src/core/java/Obj") :: any
local Tooltip = require("../../../../src/core/arc/scene/ui/Tooltip") :: any
local Touchable = require("../../../../src/core/arc/scene/event/Touchable") :: any

local function hosted(run: () -> ()): () -> ()
	return function()
		scenes.hosted(run)
	end
end

return {
	["its contents are made once, when something asks for the container"] = hosted(function()
		local made, element = 0, Element.new()
		-- Upstream's has them at once.
		Tooltip.new(function()
			made += 1
		end)
		assert.equal(made, 1)
		made = 0
		local tip = Tooltip.later(function(t: any)
			made += 1
			t:add(element)
		end)
		assert.equal({ tip.instant, tip.always, tip.allowMobile }, { true, false, false })
		assert.truthy(Obj.instanceOf(tip, Tooltip) and Obj.instanceOf(tip, InputListener))
		assert.truthy(tip:getManager() ~= nil)
		assert.equal(made, 0)
		local container = tip.container
		assert.equal(made, 1)
		assert.truthy(tip:getContainer() == container and tip.container == container)
		assert.equal(made, 1)
		assert.truthy(element.parent == container)
		assert.truthy(container.touchableField == Touchable.disabled)
		assert.truthy(math.abs(container.color.a - 0.2) < 1e-6 and math.abs(container.scaleX - 0.05) < 1e-6)
	end),

	["contents may ask for the container that they fill"] = hosted(function()
		local tip: any
		local same = false
		tip = Tooltip.later(function(t: any)
			same = tip:getContainer() == t
		end)
		assert.truthy(tip.container ~= nil and same)
	end),

	["an element still refuses a field that would hide a method, and has its class once it is made"] = function()
		local Table = require("../../../../src/core/arc/scene/ui/layout/Table") :: any
		for _, class in { Element, Table } do
			local made = class.new()
			assert.truthy(getmetatable(made) == class)
			assert.truthy(not pcall(function()
				made.visible = false
			end))
			assert.equal(made.visibleField, true)
		end
	end,
}
