--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.scene.ui's widgets that hold no text, and arc.scene.utils.Selection, against Java's results in
-- data/upstream/vectors/widgets.json (tools/extract/VectorsUiWidgets.java, whose header says how it's written): scripts of
-- random calls, touches and frames, which tests/widgets.luau runs. The rest is what the port adds.
local assert = require("../../../assert")
local scenes = require("../../../scenes")
local widgets = require("../../../widgets")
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

return cases
