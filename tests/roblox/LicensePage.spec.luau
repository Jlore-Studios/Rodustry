--!strict
-- Rodustry: original file (GPL-3.0).
-- About's page with the licenses (roblox/client/Notices) opens with what is seen of it, and the rest of the two long texts comes some paragraphs a frame.
-- Place.spec has that all of it is there, word for word.
local assert = require("../assert")
local clients = require("./clients")
local ingame = require("./ingame")
local keep = require("../keep")
local Core = require("../../src/core/arc/Core") :: any
local GlyphLayout = require("../../src/core/arc/graphics/g2d/GlyphLayout") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any

-- How many letters are laid out in a frame, all of a paragraph with its first, each some times over; and as it opens, at this size of a screen.
local FRAME, OPENS = 9000, 20000

return keep({ Core, GlyphLayout, Time, Vars }, {
	["the licenses open with what is seen of them, and no frame has more than some paragraphs of the rest"] = ingame(
		function(shown: clients.Shown)
			local Notices = shown.player.world.load("roblox/client/Notices")
			local letters = 0
			local setText = GlyphLayout.setText
			GlyphLayout.setText = function(self: any, font: any, text: any, ...: any): any
				letters += #tostring(text)
				return setText(self, font, text, ...)
			end
			shown.frame(10)
			letters = 0
			Notices.license()
			local dialog = Core.scene:getDialog()
			local pane = dialog.cont:getChildren():first()
			local text = pane.widget
			shown.frame(2)
			local opened = letters
			-- The first screenful is there, and the bar has its length.
			local function made(): number
				local last = text:getChildren():peek()
				return text:getHeight() - last.y
			end
			assert.truthy(made() >= pane:getHeight(), `{made()} of {pane:getHeight()}`)
			local count, high = text:getChildren().size, text:getHeight()
			local most, frames = 0, 0
			while frames < 200 do
				letters = 0
				local before = text:getChildren().size
				shown.frame(1)
				frames += 1
				most = math.max(most, letters)
				if frames > 5 and text:getChildren().size == before then
					break
				end
			end
			shown.frame(30)
			local whole = text:getHeight()
			local told =
				`{opened} letters as it opens, {most} in a frame, {frames} frames, {count} of {text:getChildren().size} paragraphs, {high} of {whole} high`
			assert.truthy(count < text:getChildren().size / 2, told)
			assert.truthy(frames < 120, told)
			assert.truthy(opened <= OPENS and most <= FRAME, told)
			assert.truthy(math.abs(high / whole - 1) < 0.15, told)
			-- No room is left below it.
			assert.near(made(), whole, 20)
			-- One that is closed gets no more of it.
			dialog:hide()
			shown.frame(60)
			Notices.license()
			local short = Core.scene:getDialog()
			shown.frame(5)
			short:hide()
			local some = short.cont:getChildren():first().widget:getChildren().size
			shown.frame(60)
			assert.equal(short.cont:getChildren():first().widget:getChildren().size, some)
		end
	),
})
