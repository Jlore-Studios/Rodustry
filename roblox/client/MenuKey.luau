--!strict
-- Rodustry: original file (GPL-3.0).
-- A way into the menu that a player at a computer can see: a button at the top left, where a phone has one, with the key
-- beside it. Upstream has none there, since everyone tries Escape. That key is Roblox's own, and what opens the menu here
-- is Backspace (host/Keys).
--
--   MenuKey.add()      once Vars.ui has its hud
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc = core:WaitForChild("arc")
local Align = require(arc:WaitForChild("util"):WaitForChild("Align")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Icon = require(core:WaitForChild("gen"):WaitForChild("Icon")) :: any
local Pal = require(core:WaitForChild("graphics"):WaitForChild("Pal")) :: any
local Styles = require(core:WaitForChild("ui"):WaitForChild("Styles")) :: any
local Table = require(arc:WaitForChild("scene"):WaitForChild("ui"):WaitForChild("layout"):WaitForChild("Table")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local MenuKey = {}

MenuKey.KEY = "Backspace"
-- The button's height, and its picture's size. It is as wide as the box with the waves under it.
MenuKey.HEIGHT, MenuKey.ICON = 40, 24

local WIDTH = 65 * 5 + 4

function MenuKey.add()
	if Vars.mobile then
		return
	end
	-- The box with the waves, or the editor's. A row goes over it, in its place.
	local corner = Core.scene:find("overlaymarker")
	local box = corner:find("waves/editor")
	local cell = corner:getCell(box)
	local both = Table.new()
	cell:setElement(both)
	both:top():left()
	local function shown(): boolean
		return Vars.ui.hudfrag:shown()
	end
	local row = both:table(Styles.black6):size(WIDTH, MenuKey.HEIGHT):left():visibleBoolp(shown):get()
	both:row()
	both:image():height(4):width(WIDTH):left():color(Pal.gray):visibleBoolp(shown)
	both:row()
	both:add(box):top():left()

	local text = `{Core.bundle:get("menu")}  [lightgray]{MenuKey.KEY}[]`
	local button = row:button(text, Icon.menu, Styles.cleart, MenuKey.ICON, function()
		Vars.ui.paused:show()
	end)
		:grow()
		:name("menu")
		:get()
	button:marginLeft(12)
	button:getLabel():setAlignment(Align.left)
	button:getLabelCell():padLeft(12)
end

return MenuKey
