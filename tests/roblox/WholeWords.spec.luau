--!strict
-- Rodustry: original file (GPL-3.0).
-- A word that is a little too wide for its button is shown smaller, and none of it stands in a line of its own (ui/TextButton, Scene.wholeWords). The Command
-- button on a phone had the last letter of its Russian word there.
local assert = require("../assert")
local clients = require("./clients")
local ingame = require("./ingame")
local keep = require("../keep")
local Core = require("../../src/core/arc/Core") :: any
local Icon = require("../../src/core/gen/Icon") :: any
local Styles = require("../../src/core/ui/Styles") :: any
local Table = require("../../src/core/arc/scene/ui/layout/Table") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any

return keep({ Core, Time, Vars }, {
	["a word that is too wide for its button gets smaller, and no other text does"] = ingame(
		function(shown: clients.Shown)
			local scene = Core.scene
			local all = Table.new()
			scene:add(all)
			-- The button as MobileInput has it. How many lines it has, and how large its letters are.
			local function button(text: string): (() -> (number, number), any)
				local made = all:button(text, Icon.units, Styles.clearTogglet, function() end)
					:width(155)
					:height(48)
					:margin(12)
					:get()
				all:row()
				return function(): (number, number)
					local label = made:getLabel()
					local high, line =
						label:getGlyphLayout().height, label:getStyle().font:getLineHeight() * label:getFontScaleY()
					return if high > line then 2 else 1, label:getFontScaleX()
				end,
					made
			end
			local function lay()
				all:pack()
				shown.frame(3)
			end

			local word = "Командование"
			local broken, made = button(word)
			lay()
			assert.equal(scene.wholeWords, true)
			local lines, scale = broken()
			assert.equal(lines, 1)
			assert.truthy(scale > 0.6 and scale < 1, `{scale}`)
			-- It stays so, and has its size again with another text.
			shown.frame(10)
			assert.equal({ broken() }, { lines, scale })
			made:setText("Команда")
			lay()
			assert.equal({ broken() }, { 1, 1 })
			made:setText(word)
			lay()
			assert.equal({ broken() }, { lines, scale })

			-- Two words are two lines, as ever. One that would be too small is broken, and so is a text without spaces between its words.
			for _, text in
				{
					"Command units",
					"Donaudampfschifffahrtsgesellschaft",
					"\u{6307}\u{6325}\u{5355}\u{4F4D}\u{6307}\u{6325}\u{5355}\u{4F4D}\u{6307}\u{6325}\u{5355}\u{4F4D}\u{6307}\u{6325}",
				}
			do
				local seen = button(text)
				lay()
				assert.equal({ seen() }, { 2, 1 }, text)
			end

			-- What upstream does.
			scene.wholeWords = false
			local before = Table.new()
			local plain = before
				:button(word, Icon.units, Styles.clearTogglet, function() end)
				:width(155)
				:height(48)
				:margin(12)
				:get()
			before:pack()
			before:validate()
			assert.equal(plain:getLabel():getFontScaleX(), 1)
			assert.truthy(plain:getLabel():getGlyphLayout().height > plain:getLabel():getStyle().font:getLineHeight())
		end
	),
})
