--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.scene.ui's widgets that hold no text, and arc.scene.utils.Selection, against Java's results in
-- data/upstream/vectors/widgets.json (tools/extract/VectorsUiWidgets.java, whose header says how it's written): scripts of
-- random calls, touches and frames, which tests/widgets.luau runs. The rest is what the port adds.
local assert = require("../../../assert")
local scenes = require("../../../scenes")
local widgets = require("../../../widgets")
local BaseDrawable = require("../../../../src/core/arc/scene/style/BaseDrawable")
local Core = require("../../../../src/core/arc/Core")
local ImageButton = require("../../../../src/core/arc/scene/ui/ImageButton")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local TextureAtlas = require("../../../../src/core/arc/graphics/g2d/TextureAtlas")
local Tooltip = require("../../../../src/core/arc/scene/ui/Tooltip")

local Tooltips = (Tooltip :: any).Tooltips

local cases: { [string]: () -> () } = {}

cases["the widgets do what Java's do"] = function()
	widgets.run("data/upstream/vectors/widgets.json", widgets.script)
end

cases["the tooltips start with upstream's times and distances"] = function()
	local t: any
	scenes.hosted(function()
		t = Tooltips.new()
	end)
	assert.equal(t.initialTime, 2)
	assert.equal(t.time, 2)
	assert.equal(t.subsequentTime, 0)
	assert.equal(t.resetTime, 1.5)
	assert.equal(t.offsetX, 15)
	assert.equal(t.offsetY, 19)
	assert.equal(t.edgeDistance, 7)
end

-- The scripts seldom draw a checked button the pointer is over, or touch a tooltip that is shown at once.
cases["a checked image button shows its own image under the pointer"] = function()
	local before = Core.atlas
	scenes.hosted(function()
		Core.atlas = TextureAtlas.new()
		Core.atlas:addRegion("whiteui", widgets.region(32, 32, 1, 1, 9, 11))
		local up, on, over = BaseDrawable.new(), BaseDrawable.new(), BaseDrawable.new()
		local style = (ImageButton :: any).ImageButtonStyle.new()
		style.imageUp, style.imageChecked, style.imageCheckedOver = up, on, over
		local button: any = ImageButton.new(style)
		local hovered = false
		button.isOver = function(): boolean
			return hovered
		end
		local function shown(): any
			button:updateImage()
			return button:getImage():getDrawable()
		end
		assert.equal(shown(), up)
		button:setChecked(true)
		assert.equal(shown(), on)
		hovered = true
		assert.equal(shown(), over)
		style.imageCheckedOver = nil
		assert.equal(shown(), on)
	end)
	Core.atlas = before
end

cases["a touch brings a tooltip that shows at once to the front"] = function()
	scenes.hosted(function()
		local tip = Tooltip.new(function() end)
		local fronted = 0
		tip:getContainer().toFront = function()
			fronted += 1
		end
		tip:setInstant(true)
		assert.equal(tip:touchDown(nil, 0, 0, 0, KeyCode.mouseLeft), true)
		assert.equal(fronted, 1)
	end)
end

return cases
