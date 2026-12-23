--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/utils/Elem.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads dispatch on their arguments.
local CheckBox = require("../ui/CheckBox")
local ImageButton = require("../ui/ImageButton")
local Obj = require("../../../java/Obj")
local TextButton = require("../ui/TextButton")
local TextField = require("../ui/TextField")

local Elem = {}

-- Every listener may be nil.

function Elem.newCheck(text: string, listener: ((boolean) -> ())?): any
	local button = CheckBox.new(text)
	if listener ~= nil then
		button:changed(function()
			listener(button:isChecked())
		end)
	end
	return button
end

-- newButton(text, listener), and newButton(text, style, listener).
function Elem.newButton(text: string, a: any, b: (() -> ())?): any
	local styled = a ~= nil and type(a) ~= "function"
	local button = if styled then TextButton.new(text, a) else TextButton.new(text)
	local listener = if styled then b else a
	if listener ~= nil then
		button:changed(listener)
	end
	return button
end

-- newImageButton(icon, listener), newImageButton(icon, size, listener), newImageButton(icon, size, color, listener), and
-- newImageButton(style, icon, size, listener), where icon is a Drawable.
function Elem.newImageButton(a: any, b: any, c: any, d: any): any
	local button
	local size, listener = nil, nil
	if a ~= nil and Obj.instanceOf(a, ImageButton.ImageButtonStyle) then
		button = ImageButton.new(b, a)
		size, listener = c, d
	else
		button = ImageButton.new(a)
		if type(b) == "number" then
			size = b
			listener = if c ~= nil and type(c) ~= "function" then d else c
		else
			listener = b
		end
	end
	if size ~= nil then
		button:resizeImage(size)
	end
	if c ~= nil and type(c) == "table" then
		button:getImage():setColor(c)
	end
	if listener ~= nil then
		button:changed(listener)
	end
	return button
end

function Elem.newField(text: string, listener: ((string) -> ())?): any
	local field = TextField.new(text)
	if listener ~= nil then
		field:changed(function()
			if field:isValid() then
				listener(field:getText())
			end
		end)
	end

	return field
end

return table.freeze(Elem)
