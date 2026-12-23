--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.flabel against upstream's: labels that type themselves, chosen calls, every effect with its parameters, and random
-- texts, calls and frames, from tools/extract/VectorsArcFlabel.java, whose header says what a step does.
local assert = require("../../../assert")
local dialogs = require("../../../dialogs")
local keep = require("../../../keep")
local screens = require("../../../screens")
local Color = require("../../../../src/core/arc/graphics/Color")
local Core = require("../../../../src/core/arc/Core")
local FConfig = require("../../../../src/core/arc/flabel/FConfig") :: any
local FEffect = require("../../../../src/core/arc/flabel/FEffect") :: any
local FGlyph = require("../../../../src/core/arc/flabel/FGlyph") :: any
local FLabel = require("../../../../src/core/arc/flabel/FLabel") :: any
local FListener = require("../../../../src/core/arc/flabel/FListener") :: any
local Font = require("../../../../src/core/arc/graphics/g2d/Font")
local Fonts = require("../../../../src/core/ui/Fonts") :: any
local JavaRandom = require("../../../../src/core/java/JavaRandom") :: any
local Label = require("../../../../src/core/arc/scene/ui/Label") :: any
local Mathf = require("../../../../src/core/arc/math/Mathf") :: any
local ObjectMap = require("../../../../src/core/arc/struct/ObjectMap")
local SickEffect = require("../../../../src/core/arc/flabel/effects/SickEffect") :: any
local Styles = require("../../../../src/core/ui/Styles") :: any
local Table = require("../../../../src/core/arc/scene/ui/layout/Table") :: any
local WaveEffect = require("../../../../src/core/arc/flabel/effects/WaveEffect") :: any

local tell = dialogs.tell

local FIELDS = {
	"textSpeed",
	"charCooldown",
	"rawCharIndex",
	"glyphCharIndex",
	"glyphCharCompensation",
	"cachedGlyphCharIndex",
	"lastLayoutX",
	"lastLayoutY",
	"parsed",
	"paused",
	"ended",
	"skipping",
	"ignoringEvents",
	"ignoringEffects",
}
local FLOATS =
	{ textSpeed = true, charCooldown = true, lastLayoutX = true, lastLayoutY = true } :: { [string]: boolean }

local function heard(kind: number): any
	return {
		event = function(_: any, event: string)
			tell("event " .. event)
		end,
		end_ = function()
			tell("end")
		end,
		replaceVariable = function(_: any, variable: string): string?
			tell("variable " .. variable)
			return if kind == 1 then nil else "ab" .. variable
		end,
		onChar = function(_: any, ch: number)
			tell(`char {ch}`)
		end,
	}
end

local function look(label: any)
	local out = { label:getText(), "|", label:getOriginalText(), "|" }
	for _, name in FIELDS do
		table.insert(out, if FLOATS[name] then screens.bits(label[name]) else tostring(label[name]))
		table.insert(out, " ")
	end
	table.insert(out, `{label:hasEnded()} {label:isPaused()} {label.activeEffects.size} {label.tokenEntries.size}`)
	for _, name in { "layoutLineBreaks", "glyphRunCapacities", "offsetCache" } do
		table.insert(out, " " .. label[name]:toString())
	end
	table.insert(out, "|")
	for _, g in label.glyphCache do
		local color = if g.color == nil then "null" else g.color:toString()
		local size = `{g.id} {g.xoffset} {g.yoffset} {g.width} {g.height}`
		table.insert(out, `{size} {g.internalIndex} {color} {g.run ~= nil};`)
	end
	table.insert(out, "|")
	local vertices = label.cache:getVertices()
	for i = 1, label.cache:getVertexCount(0), 12 do
		table.insert(out, screens.bits(vertices[i], vertices[i + 1], vertices[i + 2]))
		table.insert(out, if (i - 1) % 24 == 0 then " " else ";")
	end
	tell(table.concat(out))
end

-- A step, whose error is told.
local function trying(run: () -> ())
	local ok, e = pcall(run)
	if not ok then
		tell("thrown " .. string.gsub(tostring(e), ":", "", 1))
	end
end

-- Plays a case, whose labels start with these texts.
local function play(case: string, first: { string }?)
	local vectors = dialogs.vectors("flabel")
	local texts = vectors.texts
	local starts: { string } = first or vectors.starts[case]
	local labels: { any } = {}
	local label: any = nil
	local random = SickEffect.random
	local ok, e = pcall(dialogs.play, case, function()
		Fonts.def:getData().markupEnabled = false
		local all = Table.new()
		all:setFillParent(true)
		for i, text in starts do
			labels[i] = FLabel.new(text)
			all:add(labels[i]):width(150):height(70):row()
		end
		label = labels[1]
		Core.scene:add(all)
	end, {
		of = function(v)
			label = labels[v + 1]
		end,
		look = function()
			look(label)
		end,
		frame = function(v)
			trying(function()
				Core.scene:act(v)
			end)
		end,
		paint = function()
			trying(function()
				Core.scene:draw()
			end)
		end,
		text = function(v)
			label:setText(texts[v + 1])
		end,
		restart = function(v)
			label:restart(texts[v + 1])
		end,
		again = function()
			label:restart()
		end,
		parse = function()
			trying(function()
				label:parseTokens()
			end)
		end,
		skip = function(v)
			if v == 0 then
				label:skipToTheEnd()
			elseif v == 1 then
				label:skipToTheEnd(false)
			else
				label:skipToTheEnd(v == 2, true)
			end
		end,
		cancel = function()
			label:cancelSkipping()
		end,
		pause = function(v)
			if v > 0 then
				label:pause()
			else
				label:resume()
			end
		end,
		default = function(v)
			label:setDefaultToken(if v < 0 then nil else texts[v + 1])
			tell(label:getDefaultToken())
		end,
		variable = function(v)
			label:setVariable("$a", texts[v + 1])
		end,
		variables = function(v)
			label:setVariables(ObjectMap.of("$b", texts[v + 1], "$ßa", "a"))
			local has = label:getVariables()
			tell(`{has:get("$B")} {has:get("$SSA")} {has.size}`)
		end,
		forget = function()
			label:clearVariables()
		end,
		global = function(v)
			if v < 0 then
				FConfig.globalVars:clear()
			else
				FConfig.globalVars:put("$c", texts[v + 1])
			end
		end,
		listener = function(v)
			label:setTypingListener(if v == 0 then nil else heard(v))
			tell(tostring(label:getTypingListener() ~= nil))
		end,
		clear = function()
			label:getClearColor():set(Color.sky)
		end,
		markup = function(v)
			label:setForceMarkupColor(v > 0)
			Fonts.def:getData().markupEnabled = false
		end,
		scale = function(v)
			label:setFontScale(v, v * 0.75)
		end,
		wrap = function(v)
			label:setWrap(v > 0)
		end,
		ellipsis = function(v)
			label:setEllipsisBool(v > 0)
		end,
		align = function(v)
			label:setAlignment(v)
		end,
		padded = function(v)
			local style = Label.LabelStyle.new(label:getStyle())
			style.background = if v > 0 then Styles.black3 else nil
			label:setStyle(style)
		end,
		limit = function(v)
			FConfig.charLimitPerFrame = v
		end,
		remove = function()
			tell(tostring(label:remove()))
		end,
		seed = function(v)
			Mathf.rand:setSeed(v)
			local system = JavaRandom.new(0, v)
			function SickEffect.random(): number
				return system:nextDouble()
			end
		end,
		effect = function(v)
			if v > 0 then
				FConfig.registerEffect("cab", WaveEffect.new)
			else
				FConfig.unregisterEffect("cab")
			end
		end,
		restore = function()
			label:restoreOriginalText()
		end,
		last = function(v)
			for _, effect in label.activeEffects do
				effect.duration = v
			end
		end,
	}, "flabel")
	SickEffect.random = random
	FConfig.charLimitPerFrame = -1
	FConfig.globalVars:clear()
	assert.truthy(ok, tostring(e))
end

local specs: { [string]: () -> () } = {
	["it types, waits, skips, and tells its listener"] = function()
		play("chosen")
	end,
	["a glyph takes everything but the page, and gives it all back"] = function()
		local fields =
			{ "id", "srcX", "srcY", "width", "height", "u", "v", "u2", "v2", "xoffset", "yoffset", "xadvance" }
		local from: any = (Font :: any).Glyph.new()
		for i, name in fields do
			from[name] = i
		end
		from.kerning, from.fixedWidth, from.page = {}, true, 3
		local glyph = FGlyph.new()
		assert.equal(glyph.internalIndex, -1)
		glyph.run, glyph.color, glyph.internalIndex = {}, {}, 5
		glyph:set(from)
		for i, name in fields do
			assert.equal(glyph[name], i, name)
		end
		assert.equal(glyph.kerning, from.kerning)
		assert.equal(glyph.fixedWidth, true)
		assert.equal(glyph.page, 0)
		assert.truthy(glyph.run == nil and glyph.color == nil and glyph.internalIndex == -1)
		glyph.run, glyph.color, glyph.internalIndex = {}, {}, 5
		glyph:reset()
		for _, name in fields do
			assert.equal(glyph[name], 0, name)
		end
		assert.truthy(glyph.kerning == nil and glyph.fixedWidth == false)
		assert.truthy(glyph.run == nil and glyph.color == nil and glyph.internalIndex == -1)
	end,
	["a listener and an effect do nothing of their own"] = function()
		FListener:event("a")
		FListener:end_()
		FListener:onChar(65)
		assert.equal(FListener:replaceVariable("a"), "a")
		FEffect:applyParams({})
		local effect = setmetatable({}, FEffect)
		FEffect.construct(effect)
		assert.equal(effect:calculateFadeout(), 1)
		assert.equal(effect:isFinished(), false)
		effect.totalTime = 0.5
		assert.equal(effect:calculateProgress(2, -1), 0.75, "below 0, it goes up by 2 at a time")
		assert.equal(effect:calculateProgress(2, -1, false), 0.25)
	end,
}
for _, effect in { "ease", "jump", "shake", "sick", "wave", "wind", "rainbow", "gradient", "fade", "blink" } do
	specs[`the effect {effect}`] = function()
		play(effect)
	end
end
for i = 0, 15 do
	specs[`random texts and calls, {i}`] = function()
		play(`random{i}`)
	end
end

return keep({}, specs)
