--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/Elems.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the three checks are one.

local Button = require("../arc/scene/ui/Button")
local Image = require("../arc/scene/ui/Image")
local Styles = require("./Styles")
local Tex = require("../gen/Tex")

local Elems = {}

-- Fancy check box with a background. Not a real check box.
-- check(text, checked, listener), where checked is a boolean, or a function that gives one at every update, and
-- check(text, currentChecked, checked, listener), where checked is that function, or nil.
function Elems.check(text: string, a: any, b: any, c: ((boolean) -> ())?): any
	local currentChecked, checked, listener = a, b, c :: any
	if c == nil then
		listener = b
		if type(a) == "boolean" then
			checked = nil
		else
			checked = a
			currentChecked = a ~= nil and a()
		end
	end

	local box = Button.new(Styles.grayt)
	box:background(Styles.grayPanel)
	box:margin(10)

	box:add(Image.new())
		:update(function(i)
			i:setDrawable(
				if box:isOver()
					then (if box:isChecked() then Tex.checkOnOver else Tex.checkOver)
					elseif box:isChecked() then Tex.checkOn
					else Tex.checkOff
			)
		end)
		:size(32)
		:padRight(8)
		:padLeft(-4)

	box:add(text)
	box:setChecked(currentChecked)

	if checked ~= nil then
		box:update(function()
			box:setChecked(checked())
		end)
	end

	box:clicked(function()
		listener(box:isChecked())
	end)

	box:left()

	return box
end

return table.freeze(Elems)
