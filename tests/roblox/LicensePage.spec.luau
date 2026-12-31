--!strict
-- Rodustry: original file (GPL-3.0).
-- About's page with the licenses (roblox/client/Notices) opens with what is seen of it, and the rest of the two long texts comes some paragraphs a frame.
-- Place.spec has that all of it is there, word for word.
local assert = require("../assert")
local clients = require("./clients")
local ingame = require("./ingame")
local keep = require("../keep")
local Core = require("../../src/core/arc/Core") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any

-- How many letters come in a frame, and with the last of them the rest of its paragraph.
local FRAME = 700

return keep({ Core, Time, Vars }, {
	["the licenses open with what is seen of them, and no frame has more than some paragraphs of the rest"] = ingame(
		function(shown: clients.Shown)
			local Notices = shown.player.world.load("roblox/client/Notices")
			shown.frame(10)
			Notices.license()
			local dialog = Core.scene:getDialog()
			local pane = dialog.cont:getChildren():first()
			local text = pane.widget
			local children = text:getChildren()
			local counted, letters, longest = 0, 0, 0
			-- How many more letters there are than when it was asked last.
			local function came(): number
				local before = letters
				while counted < children.size do
					local long = #tostring(children:get(counted):getText())
					letters += long
					longest = math.max(longest, long)
					counted += 1
				end
				return letters - before
			end
			local opened, most = came(), 0
			for _ = 1, 2 do
				shown.frame(1)
				most = math.max(most, came())
			end
			-- The first screenful is there, and the bar has its length.
			assert.truthy(text:getHeight() - children:peek().y >= pane:getHeight(), `{opened} letters aren't enough`)
			local first, high = children:first(), text:getHeight()
			local place, frames = first.y, 0
			while frames < 200 do
				shown.frame(1)
				local more = came()
				if more == 0 then
					break
				end
				frames += 1
				most = math.max(most, more)
				-- What is there stays where it is, till the last ones.
				if frames == 20 then
					assert.equal({ text:getHeight(), first.y }, { high, place })
				end
			end
			shown.frame(30)
			local whole = text:getHeight()
			local told =
				`{opened} letters as it opens, {most} in a frame, {longest} in the longest paragraph, {frames} frames, {letters} letters, {high} of {whole} high`
			assert.truthy(opened * 4 < letters, told)
			assert.truthy(most < FRAME + longest, told)
			assert.truthy(frames > 20 and frames < 120, told)
			assert.truthy(math.abs(high / whole - 1) < 0.15, told)
			-- No room is left below it.
			assert.truthy(children:peek().y < 40, `{children:peek().y} below`)

			-- One that is closed gets no more of it.
			dialog:hide()
			shown.frame(60)
			Notices.license()
			local short = Core.scene:getDialog()
			shown.frame(5)
			short:hide()
			local some = short.cont:getChildren():first().widget:getChildren()
			-- It fades away first.
			for _ = 1, 40 do
				if short:isShown() then
					shown.frame(1)
				end
			end
			assert.equal(short:isShown(), false)
			local count = some.size
			shown.frame(60)
			assert.equal(some.size, count)
			assert.truthy(count < children.size, `{count} of {children.size}`)
		end
	),
})
