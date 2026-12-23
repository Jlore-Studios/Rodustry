--!strict
-- Rodustry: original file (GPL-3.0).
-- A dialog for the demo place until the game's own menus run there: one of each common element, made as the game makes its
-- own, that shows at a glance whether the interface draws, sorts, cuts and hears as it should. Remove it once UI.init runs.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local ui = core:WaitForChild("ui")
local BaseDialog = require(ui:WaitForChild("dialogs"):WaitForChild("BaseDialog")) :: any
local Icon = require(core:WaitForChild("gen"):WaitForChild("Icon")) :: any
local Styles = require(ui:WaitForChild("Styles")) :: any

local DemoScreen = {}

function DemoScreen.show(): any
	local dialog = BaseDialog.new("Rodustry")
	local cont = dialog.cont
	local count, label = 0, nil :: any
	cont:defaults():pad(4)
	label = cont:add("Press the button"):colspan(2):get()
	cont:row()
	cont:button("A button", Icon.ok, function()
		count += 1
		label:setText(`Pressed [accent]{count}[] times`)
	end):size(210, 64)
	cont:button("Another", Styles.flatt, function()
		label:setText("[scarlet]The flat one")
	end):size(210, 64)
	cont:row()
	cont:check("A check box", true, function(on: boolean)
		label:setText(if on then "On" else "Off")
	end)
	cont:slider(0, 10, 1, 4, function(value: number)
		label:setText(`The slider is at {value}`)
	end):width(200)
	cont:row()
	cont:field("Write here", function(text: string)
		label:setText(text)
	end):width(210)
	local list: any
	cont:paneCons(function(t: any)
		list = t
	end):size(210, 120)
	list:top():left()
	for i = 1, 12 do
		list:add(`Line {i} of a list that scrolls`):left():row()
	end
	dialog:addCloseButton()
	dialog:show()
	return dialog
end

return DemoScreen
